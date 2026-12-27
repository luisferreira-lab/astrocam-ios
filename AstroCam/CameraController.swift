import AVFoundation
import Photos
import UIKit

struct LensInfo: Identifiable, Hashable {
    let id: String
    let name: String
}

/// Ajustes manuais desejados, copiados da UI (thread principal) para a fila da sessão.
struct ManualSettings {
    var autoExposure = true
    var iso: Double = 400
    var exposure: Double = 1.0 / 30
    var autoFocus = true
    var lensPosition: Float = 1
    var autoWB = true
    var temperature: Float = 5000
    var tint: Float = 0
}

final class CameraController: NSObject, ObservableObject {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "astrocam.session")
    private let videoQueue = DispatchQueue(label: "astrocam.video")
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var input: AVCaptureDeviceInput?
    private var device: AVCaptureDevice?
    private var configured = false
    private var lastMetric = 0.0
    private var pendingShots = 0
    private var shotInterval = 0.0

    // Lentes e faixas reais do formato ativo
    @Published var lenses: [LensInfo] = []
    @Published var lensID = ""
    @Published var status = "Iniciando…"
    @Published var isoRange: ClosedRange<Double> = 50...3200
    @Published var expRange: ClosedRange<Double> = (1.0 / 8000)...(1.0 / 3)
    @Published var focusLockSupported = false
    @Published var wbLockSupported = false
    @Published var photoSize = ""
    /// Campo de visão do lado longo do formato ativo (vertical na tela em retrato) e lado curto / longo.
    @Published var fieldOfView = 0.0
    @Published var sensorAspect = 0.75

    // Ajustes (a UI escreve aqui e chama apply())
    @Published var settings = ManualSettings()
    @Published var longExposureFormat = UserDefaults.standard.bool(forKey: "longExposureFormat")

    // Medidores ao vivo
    @Published var histogram = [Int](repeating: 0, count: 256)
    @Published var sharpness = 0.0
    @Published var bestSharpness = 0.0
    @Published var saturated = 0.0
    @Published var actualISO = 0.0
    @Published var actualExposure = 0.0
    @Published var actualLens: Float = 0
    @Published var loupe: CGImage?

    // Captura
    @Published var shotsDone = 0
    @Published var shotsTotal = 0
    @Published var message: String?
    @Published var diagnostics = "—"

    private static let lensTypes: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera]
    private lazy var discovery = AVCaptureDevice.DiscoverySession(deviceTypes: Self.lensTypes, mediaType: .video, position: .back)

    // MARK: - Ciclo de vida

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                if ok { self.configure() } else { self.publish { $0.status = "Sem acesso à câmera. Ative em Ajustes → AstroCam." } }
            }
        default: status = "Sem acesso à câmera. Ative em Ajustes → AstroCam."
        }
        observeInterruptions()
    }

    func resume() {
        queue.async { if self.configured && !self.session.isRunning { self.session.startRunning() } }
    }

    private func configure() {
        queue.async {
            guard !self.configured else { return }
            let devices = self.discovery.devices
            let infos = devices.map { LensInfo(id: $0.uniqueID, name: Self.lensName($0)) }
            let saved = UserDefaults.standard.string(forKey: "lens")
            guard let dev = devices.first(where: { $0.uniqueID == saved })
                    ?? devices.first(where: { $0.deviceType == .builtInWideAngleCamera }) ?? devices.first else {
                self.publish { $0.status = "Nenhuma câmera traseira encontrada." }
                return
            }
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo
            if self.session.canAddOutput(self.photoOutput) { self.session.addOutput(self.photoOutput) }
            self.videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
            self.videoOutput.alwaysDiscardsLateVideoFrames = true
            self.videoOutput.setSampleBufferDelegate(self, queue: self.videoQueue)
            if self.session.canAddOutput(self.videoOutput) { self.session.addOutput(self.videoOutput) }
            self.attach(dev)
            self.session.commitConfiguration()
            self.configured = true
            self.session.startRunning()
            self.publish { $0.lenses = infos; $0.status = "" }
            self.publishFieldOfView()
            self.refreshDiagnostics()
        }
    }

    private static func lensName(_ d: AVCaptureDevice) -> String {
        switch d.deviceType {
        case .builtInWideAngleCamera: return "Principal 1×"
        case .builtInUltraWideCamera: return "Ultra-angular 0,5×"
        case .builtInTelephotoCamera: return "Teleobjetiva"
        default: return d.localizedName
        }
    }

    // MARK: - Lente e formato (sempre na fila da sessão, dentro de begin/commitConfiguration)

    func selectLens(_ id: String) {
        queue.async {
            guard let dev = self.discovery.devices.first(where: { $0.uniqueID == id }), dev != self.device else { return }
            self.session.beginConfiguration()
            self.attach(dev)
            self.session.commitConfiguration()
            self.publishFieldOfView()
            self.refreshDiagnostics()
        }
    }

    func setLongExposureFormat(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: "longExposureFormat")
        queue.async {
            guard let dev = self.device else { return }
            self.session.beginConfiguration()
            self.attach(dev, force: true)
            self.session.commitConfiguration()
            self.publishFieldOfView()
            self.refreshDiagnostics()
        }
    }

    private func attach(_ dev: AVCaptureDevice, force: Bool = false) {
        if dev != device || force {
            if let input { session.removeInput(input) }
            if session.canSetSessionPreset(.photo) { session.sessionPreset = .photo }
            guard let newInput = try? AVCaptureDeviceInput(device: dev), session.canAddInput(newInput) else {
                publish { $0.status = "Não foi possível abrir \(dev.localizedName)." }
                return
            }
            session.addInput(newInput)
            input = newInput
            device = dev
        }
        UserDefaults.standard.set(dev.uniqueID, forKey: "lens")
        let longExp = UserDefaults.standard.bool(forKey: "longExposureFormat")

        do {
            try dev.lockForConfiguration()
            if longExp {
                let formats = dev.formats
                let candidates = formats.map { f -> (pixels: Int, maxExposure: Double) in
                    let d = f.supportedMaxPhotoDimensions.max { $0.width * $0.height < $1.width * $1.height }
                    return (Int(d?.width ?? 0) * Int(d?.height ?? 0), f.maxExposureDuration.seconds)
                }
                if let i = CameraMath.bestLongExposure(candidates) { dev.activeFormat = formats[i] }
            }
            // desliga automatismos que atrapalham astrofotografia
            if dev.isLowLightBoostSupported { dev.automaticallyEnablesLowLightBoostWhenAvailable = false }
            if dev.activeFormat.isVideoHDRSupported {
                dev.automaticallyAdjustsVideoHDREnabled = false
                dev.isVideoHDREnabled = false
            }
            dev.videoZoomFactor = 1 // zoom do sensor fica em 1; o zoom da tela é só visual
            dev.unlockForConfiguration()
        } catch {
            publish { $0.message = "Erro ao configurar a lente: \(error.localizedDescription)" }
        }

        if let maxDim = dev.activeFormat.supportedMaxPhotoDimensions.max(by: { $0.width * $0.height < $1.width * $1.height }) {
            photoOutput.maxPhotoDimensions = maxDim
        }
        if let c = videoOutput.connection(with: .video), c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .off }
        if let c = photoOutput.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }

        let f = dev.activeFormat
        let iso = Double(f.minISO)...Double(max(f.minISO, f.maxISO))
        let exp = f.minExposureDuration.seconds...max(f.minExposureDuration.seconds, f.maxExposureDuration.seconds)
        let focusOK = dev.isLockingFocusWithCustomLensPositionSupported
        let wbOK = dev.isLockingWhiteBalanceWithCustomDeviceGainsSupported
        let dims = photoOutput.maxPhotoDimensions
        let savedFocus = UserDefaults.standard.object(forKey: "focus." + dev.uniqueID) as? Float
        var s = currentSettingsSnapshot()
        if let savedFocus { s.lensPosition = savedFocus }
        s.iso = CameraMath.clamp(s.iso, iso.lowerBound, iso.upperBound)
        s.exposure = CameraMath.clamp(s.exposure, exp.lowerBound, exp.upperBound)
        let settingsToApply = s
        publish {
            $0.lensID = dev.uniqueID
            $0.isoRange = iso
            $0.expRange = exp
            $0.focusLockSupported = focusOK
            $0.wbLockSupported = wbOK
            $0.photoSize = "\(dims.width)×\(dims.height)"
            $0.settings = settingsToApply
            $0.bestSharpness = 0
        }
        applyOnQueue(settingsToApply)
    }

    /// Chamar na fila da sessão, depois de commitConfiguration (o formato ativo já está definido).
    private func publishFieldOfView() {
        guard let d = device else { return }
        let f = d.activeFormat
        let fov = Double(d.isGeometricDistortionCorrectionEnabled ? f.geometricDistortionCorrectedVideoFieldOfView : f.videoFieldOfView)
        let dims = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
        let aspect = Double(min(dims.width, dims.height)) / Double(max(1, max(dims.width, dims.height)))
        publish { $0.fieldOfView = fov; $0.sensorAspect = aspect }
    }

    private var snapshot = ManualSettings()
    private func currentSettingsSnapshot() -> ManualSettings { snapshot }

    // MARK: - Ajustes manuais

    /// Chamado pela UI (thread principal) a cada mudança.
    func apply() {
        let s = settings
        if !s.autoFocus { UserDefaults.standard.set(s.lensPosition, forKey: "focus." + lensID) }
        queue.async { self.applyOnQueue(s) }
    }

    private func applyOnQueue(_ s: ManualSettings) {
        snapshot = s
        guard let d = device else { return }
        do { try d.lockForConfiguration() } catch { return }
        defer { d.unlockForConfiguration() }
        let f = d.activeFormat

        if s.autoExposure {
            if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
        } else if d.isExposureModeSupported(.custom) {
            var t = CMTime(seconds: s.exposure, preferredTimescale: 1_000_000_000)
            if CMTimeCompare(t, f.maxExposureDuration) > 0 { t = f.maxExposureDuration }
            if CMTimeCompare(t, f.minExposureDuration) < 0 { t = f.minExposureDuration }
            let iso = CameraMath.clamp(Float(s.iso), f.minISO, f.maxISO)
            d.setExposureModeCustom(duration: t, iso: iso, completionHandler: nil)
        }

        if s.autoFocus {
            if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
        } else if d.isLockingFocusWithCustomLensPositionSupported {
            d.setFocusModeLocked(lensPosition: CameraMath.clamp(s.lensPosition, 0, 1), completionHandler: nil)
        }

        if s.autoWB {
            if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { d.whiteBalanceMode = .continuousAutoWhiteBalance }
        } else if d.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
            let tt = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: s.temperature, tint: s.tint)
            let g = d.deviceWhiteBalanceGains(for: tt)
            let c = CameraMath.clampGains(r: g.redGain, g: g.greenGain, b: g.blueGain, maxGain: d.maxWhiteBalanceGain)
            d.setWhiteBalanceModeLocked(with: AVCaptureDevice.WhiteBalanceGains(redGain: c.0, greenGain: c.1, blueGain: c.2), completionHandler: nil)
        }
    }

    // MARK: - Captura

    /// Tira `count` fotos com `interval` segundos entre elas, depois de `delay` segundos.
    func capture(count: Int, interval: Double, delay: Double) {
        guard shotsTotal == 0 || shotsDone >= shotsTotal else { cancelCapture(); return }
        shotsDone = 0
        shotsTotal = max(1, count)
        queue.asyncAfter(deadline: .now() + delay) {
            self.pendingShots = max(1, count)
            self.shotInterval = interval
            self.shoot()
        }
    }

    func cancelCapture() {
        queue.async { self.pendingShots = 0 }
        shotsTotal = 0
        message = "Sequência cancelada."
    }

    private func shoot() {
        guard pendingShots > 0 else { return }
        pendingShots -= 1
        let settings: AVCapturePhotoSettings
        if photoOutput.availablePhotoCodecTypes.contains(.hevc) {
            settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
        } else {
            settings = AVCapturePhotoSettings()
        }
        settings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
        settings.photoQualityPrioritization = .speed // sem fusão multi-quadro: a foto respeita a exposição manual
        settings.flashMode = .off
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    private func save(_ data: Data) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { st in
            guard st == .authorized || st == .limited else {
                self.publish { $0.message = "Sem permissão para salvar no Fotos." }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }) { ok, err in
                if !ok { self.publish { $0.message = "Erro ao salvar: \(err?.localizedDescription ?? "?")" } }
            }
        }
    }

    // MARK: - Interrupções

    private func observeInterruptions() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: .main) { [weak self] _ in
            self?.status = "Câmera interrompida…"
        }
        nc.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: .main) { [weak self] _ in
            self?.status = ""; self?.resume()
        }
        nc.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] _ in
            self?.resume()
        }
    }

    // MARK: - Diagnóstico

    func refreshDiagnostics() {
        queue.async {
            var out = ""
            for d in self.discovery.devices {
                let f = d.activeFormat
                let maxExp = d.formats.map { $0.maxExposureDuration.seconds }.max() ?? 0
                let dims = f.supportedMaxPhotoDimensions.map { "\($0.width)×\($0.height)" }.joined(separator: ", ")
                out += """
                \(Self.lensName(d))\(d == self.device ? " (ativa)" : "") — \(d.localizedName)
                  ISO \(Int(f.minISO))–\(Int(f.maxISO)) · exposição \(CameraMath.shutterText(f.minExposureDuration.seconds))–\(CameraMath.shutterText(f.maxExposureDuration.seconds))
                  maior exposição entre \(d.formats.count) formatos: \(CameraMath.shutterText(maxExp))
                  fotos: \(dims)
                  foco manual: \(d.isLockingFocusWithCustomLensPositionSupported ? "sim" : "não") · foco mínimo \(d.minimumFocusDistance) mm
                  WB manual: \(d.isLockingWhiteBalanceWithCustomDeviceGainsSupported ? "sim" : "não") · ganho máx \(String(format: "%.2f", d.maxWhiteBalanceGain))

                """
            }
            let raw = self.photoOutput.availableRawPhotoPixelFormatTypes.count
            out += """
            Saída de foto (lente ativa): \(self.photoOutput.maxPhotoDimensions.width)×\(self.photoOutput.maxPhotoDimensions.height)
              RAW Bayer: \(raw > 0 ? "sim (\(raw) formatos)" : "não") · ProRAW: \(self.photoOutput.isAppleProRAWSupported ? "sim" : "não")
              sessão: \(self.session.sessionPreset.rawValue)
            """
            self.publish { $0.diagnostics = out }
        }
    }

    // MARK: - util

    private func publish(_ change: @escaping (CameraController) -> Void) {
        DispatchQueue.main.async { change(self) }
    }
}

// MARK: - Fotos

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            publish { $0.message = "Erro na foto: \(error.localizedDescription)" }
        } else if let data = photo.fileDataRepresentation() {
            save(data)
        }
        publish { $0.shotsDone += 1 }
        queue.asyncAfter(deadline: .now() + shotInterval) { self.shoot() }
    }
}

// MARK: - Medidores (histograma, nitidez, lupa)

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        guard now - lastMetric > 0.25, let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastMetric = now
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0)?.assumingMemoryBound(to: UInt8.self) else { return }
        let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0)
        let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)

        let step = max(1, Int((Double(w * h) / 40_000).squareRoot()))
        var samples = [UInt8]()
        samples.reserveCapacity((w / step + 1) * (h / step + 1))
        for y in Swift.stride(from: 0, to: h, by: step) {
            let row = base + y * rowBytes
            for x in Swift.stride(from: 0, to: w, by: step) { samples.append(row[x]) }
        }
        // região central em pixels nativos (1:1) para nitidez e lupa
        let n = min(256, w, h), x0 = (w - n) / 2, y0 = (h - n) / 2
        var region = [UInt8](repeating: 0, count: n * n)
        for y in 0..<n {
            let row = base + (y0 + y) * rowBytes + x0
            for x in 0..<n { region[y * n + x] = row[x] }
        }
        let hist = CameraMath.histogram(samples)
        let sat = CameraMath.saturatedFraction(hist)
        let sharp = CameraMath.sharpness(region, width: n, height: n)
        let img = Self.grayImage(region, n)
        let dev = device
        let iso = Double(dev?.iso ?? 0), exp = dev?.exposureDuration.seconds ?? 0, lens = dev?.lensPosition ?? 0
        publish {
            $0.histogram = hist
            $0.saturated = sat
            $0.sharpness = sharp
            $0.bestSharpness = max($0.bestSharpness * 0.995, sharp)
            $0.loupe = img
            $0.actualISO = iso
            $0.actualExposure = exp
            $0.actualLens = lens
        }
    }

    private static func grayImage(_ bytes: [UInt8], _ n: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: n,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
