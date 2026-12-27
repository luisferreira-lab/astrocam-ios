import AVKit
import SwiftUI

enum Panel: String, CaseIterable, Identifiable {
    case exposure = "Exposição", focus = "Foco", color = "Cor", capture = "Captura"
    var id: String { rawValue }
}

struct ContentView: View {
    @EnvironmentObject var camera: CameraController
    @AppStorage("night") private var night = false
    @AppStorage("reticle") private var reticle = ReticleStyle.circles.rawValue
    @AppStorage("loupeOn") private var loupeOn = true
    @AppStorage("previewZoom") private var previewZoom = 1.0
    @AppStorage("delay") private var delay = 3
    @AppStorage("count") private var count = 1
    @AppStorage("interval") private var interval = 1.0
    @AppStorage("skyNames") private var skyNames = false
    @Environment(\.scenePhase) private var phase
    // @State (e não @StateObject): só as subviews observam os ~30 Hz dos sensores.
    @State private var sky = SkyOverlay()
    @State private var panel = Panel.exposure
    @State private var showDiag = false
    @State private var countdown = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            PreviewView(session: camera.session)
                .scaleEffect(previewZoom)
                .clipped()
                .ignoresSafeArea()
            ReticleView(style: ReticleStyle(rawValue: reticle) ?? .circles).ignoresSafeArea()
            if skyNames {
                SkyOverlayView(sky: sky, fieldOfView: camera.fieldOfView, aspect: camera.sensorAspect, zoom: previewZoom)
                    .ignoresSafeArea()
            }
            VStack(spacing: 0) {
                topBar
                HStack(alignment: .top) { hud; Spacer(); loupeView }
                    .padding(.horizontal, 10)
                Spacer()
                if countdown > 0 { Text("\(countdown)").font(.system(size: 110, weight: .thin)).foregroundStyle(.red) }
                Spacer()
                controls
            }
            if night {
                Color.red.blendMode(.multiply).ignoresSafeArea().allowsHitTesting(false)
            }
        }
        .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.55))
        .tint(.red)
        .onAppear { if skyNames { sky.start() } }
        .onChange(of: skyNames) { _, on in
            if on { sky.start() } else { sky.stop() }
        }
        .onChange(of: phase) { _, p in // .inactive (ex.: pedido de permissão) não desliga
            if p == .background { sky.stop() }
            if p == .active && skyNames { sky.start() }
        }
        .sheet(isPresented: $showDiag) { DiagnosticsView().environmentObject(camera) }
        .onCameraCaptureEvent { event in // botões de volume (e Controle da Câmera)
            if event.phase == .ended { shutter() }
        }
        .alert(camera.message ?? "", isPresented: Binding(get: { camera.message != nil }, set: { if !$0 { camera.message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: topo

    private var topBar: some View {
        HStack(spacing: 8) {
            Picker("Lente", selection: Binding(get: { camera.lensID }, set: { camera.selectLens($0) })) {
                ForEach(camera.lenses) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.menu)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .background(.black.opacity(0.5), in: Capsule())
            Spacer()
            Button { skyNames.toggle() } label: { Image(systemName: "sparkles").opacity(skyNames ? 1 : 0.4) }
                .accessibilityLabel("Nomes dos astros")
            Button { night.toggle() } label: { Image(systemName: night ? "moon.fill" : "moon") }
            Button { showDiag = true } label: { Image(systemName: "info.circle") }
        }
        .font(.title3)
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }

    private var hud: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !camera.status.isEmpty { Text(camera.status) }
            Text("ISO \(Int(camera.actualISO))  \(CameraMath.shutterText(camera.actualExposure))  foco \(String(format: "%.3f", camera.actualLens))")
            Text("nitidez \(String(format: "%.0f", camera.sharpness))  melhor \(String(format: "%.0f", camera.bestSharpness))")
            Text("saturados \(String(format: "%.1f", camera.saturated * 100))%  foto \(camera.photoSize)")
            if camera.shotsTotal > 0 && camera.shotsDone < camera.shotsTotal {
                Text("● foto \(camera.shotsDone + 1)/\(camera.shotsTotal)")
            }
            if skyNames { SkyWarningView(sky: sky) }
        }
        .font(.system(size: 11, design: .monospaced))
        .shadow(color: .black, radius: 2)
    }

    @ViewBuilder private var loupeView: some View {
        if loupeOn, let img = camera.loupe {
            Image(decorative: img, scale: 1)
                .resizable()
                .interpolation(.none)
                .rotationEffect(.degrees(90)) // sensor é paisagem; a tela é retrato
                .frame(width: 130, height: 130)
                .clipped()
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(.red))
        }
    }

    // MARK: painel inferior

    private var controls: some View {
        VStack(spacing: 8) {
            Picker("Painel", selection: $panel) {
                ForEach(Panel.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            Group {
                switch panel {
                case .exposure: exposurePanel
                case .focus: focusPanel
                case .color: colorPanel
                case .capture: capturePanel
                }
            }
            .frame(minHeight: 150, alignment: .top)

            HStack {
                Text(previewZoom == 1 ? "1×" : String(format: "%.1f×", previewZoom)).font(.caption).frame(width: 40)
                Slider(value: $previewZoom, in: 1...10)
                shutterButton
            }
        }
        .padding(12)
        .background(.black.opacity(0.75))
    }

    private var exposurePanel: some View {
        VStack(spacing: 6) {
            Toggle("Exposição automática", isOn: bind(\.autoExposure))
            if !camera.settings.autoExposure {
                LogSlider(title: "Tempo", value: bind(\.exposure), range: camera.expRange, text: CameraMath.shutterText) { camera.apply() }
                LogSlider(title: "ISO", value: bind(\.iso), range: camera.isoRange, text: { "\(Int($0))" }) { camera.apply() }
            }
            HistogramView(bins: camera.histogram).frame(height: 44)
            Toggle("Formato de exposição mais longa", isOn: Binding(
                get: { camera.longExposureFormat },
                set: { camera.longExposureFormat = $0; camera.setLongExposureFormat($0) }
            )).font(.caption)
        }
    }

    private var focusPanel: some View {
        VStack(spacing: 6) {
            Toggle("Foco automático", isOn: bind(\.autoFocus)).disabled(!camera.focusLockSupported)
            if !camera.settings.autoFocus {
                HStack { Text("Posição da lente"); Spacer(); Text(String(format: "%.3f", camera.settings.lensPosition)).monospacedDigit() }.font(.caption)
                Slider(value: bind(\.lensPosition), in: 0...1)
                HStack {
                    ForEach([-0.01, -0.002, 0.002, 0.01], id: \.self) { d in
                        Button(d > 0 ? String(format: "+%.3f", d) : String(format: "%.3f", d)) {
                            camera.settings.lensPosition = CameraMath.clamp(camera.settings.lensPosition + Float(d), 0, 1)
                            camera.apply()
                        }
                        .buttonStyle(.bordered).font(.caption)
                    }
                }
                Text("Foque pelo medidor de nitidez (maior = melhor) e pela lupa. 1.0 não é necessariamente o infinito.")
                    .font(.caption2).opacity(0.7)
            }
        }
    }

    private var colorPanel: some View {
        VStack(spacing: 6) {
            Toggle("Balanço de branco automático", isOn: bind(\.autoWB)).disabled(!camera.wbLockSupported)
            if !camera.settings.autoWB {
                HStack { Text("Temperatura"); Spacer(); Text("\(Int(camera.settings.temperature)) K").monospacedDigit() }.font(.caption)
                Slider(value: bind(\.temperature), in: 2500...9000)
                HStack { Text("Matiz"); Spacer(); Text("\(Int(camera.settings.tint))").monospacedDigit() }.font(.caption)
                Slider(value: bind(\.tint), in: -100...100)
            }
            Picker("Retícula", selection: $reticle) {
                ForEach(ReticleStyle.allCases) { Text($0.rawValue).tag($0.rawValue) }
            }
            Toggle("Lupa de foco", isOn: $loupeOn)
            Toggle("Nomes dos astros", isOn: $skyNames)
        }
    }

    private var capturePanel: some View {
        VStack(spacing: 6) {
            Stepper("Atraso: \(delay) s", value: $delay, in: 0...30)
            Stepper("Fotos na sequência: \(count)", value: $count, in: 1...500)
            Stepper("Intervalo: \(String(format: "%.1f", interval)) s", value: $interval, in: 0...30, step: 0.5)
            Text("Fotos salvas no app Fotos em HEIC, resolução máxima da lente.").font(.caption2).opacity(0.7)
        }
        .font(.callout)
    }

    private var shutterButton: some View {
        let busy = camera.shotsTotal > 0 && camera.shotsDone < camera.shotsTotal
        return Button(action: shutter) {
            ZStack {
                Circle().stroke(.red, lineWidth: 3).frame(width: 64, height: 64)
                if busy { RoundedRectangle(cornerRadius: 4).fill(.red).frame(width: 24, height: 24) }
                else { Circle().fill(.red.opacity(0.8)).frame(width: 52, height: 52) }
            }
        }
    }

    // MARK: ações

    private func shutter() {
        if camera.shotsTotal > 0 && camera.shotsDone < camera.shotsTotal { camera.cancelCapture(); return }
        if countdown > 0 { return }
        Task { @MainActor in
            countdown = delay
            while countdown > 0 {
                try? await Task.sleep(for: .seconds(1))
                countdown -= 1
            }
            camera.capture(count: count, interval: interval, delay: 0)
        }
    }

    /// Binding para um campo dos ajustes manuais que reaplica na câmera a cada mudança.
    private func bind<T>(_ kp: WritableKeyPath<ManualSettings, T>) -> Binding<T> {
        Binding(get: { camera.settings[keyPath: kp] }, set: { camera.settings[keyPath: kp] = $0; camera.apply() })
    }
}
