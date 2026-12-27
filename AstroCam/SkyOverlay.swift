import CoreLocation
import CoreMotion
import SwiftUI

struct SkyObject {
    enum Kind { case body, star, messier, constellation }
    let kind: Kind
    let name: String
    let magnitude: Double
    let direction: SkyVector
}

/// Sensores (localização + atitude) e posições dos astros no céu local.
/// Os sensores só ficam ligados entre `start()` e `stop()`.
final class SkyOverlay: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var camera: CameraBasis?
    @Published private(set) var warning: String?
    private(set) var objects: [SkyObject] = []

    // lazy: o @State da ContentView recria este objeto a cada atualização do pai;
    // os gerenciadores só existem na instância que de fato liga os sensores.
    private lazy var location: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
        return manager
    }()
    private lazy var motion = CMMotionManager()
    private var active = false
    private var coordinate: CLLocationCoordinate2D?
    private var computedAt = Date.distantPast
    private lazy var stars: [CatalogStar] = Self.catalog("stars")
    private lazy var messier: [CatalogMessier] = Self.catalog("messier")
    private lazy var constellations: [CatalogConstellation] = Self.catalog("constellations")

    private static func catalog<T: Decodable>(_ name: String) -> [T] {
        SkyCatalog.load(Bundle.main.url(forResource: name, withExtension: "json"))
    }

    // MARK: - Ciclo de vida

    func start() {
        guard !active else { return }
        active = true
        computedAt = .distantPast
        if location.authorizationStatus == .notDetermined { location.requestWhenInUseAuthorization() }
        authorizationChanged()
    }

    func stop() {
        guard active else { return }
        active = false
        location.stopUpdatingLocation()
        motion.stopDeviceMotionUpdates()
        camera = nil
        warning = nil
    }

    private func authorizationChanged() {
        guard active else { return }
        switch location.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            setWarning(coordinate == nil ? "Obtendo localização…" : nil)
            location.startUpdatingLocation()
            if coordinate != nil { startMotion() }
        case .notDetermined:
            setWarning("Permita a localização para ver os nomes.")
        default:
            motion.stopDeviceMotionUpdates()
            camera = nil
            setWarning("Localização indisponível. Ative em Ajustes → AstroCam.")
        }
    }

    /// Norte verdadeiro depende da localização: o movimento só começa depois da primeira posição.
    private func startMotion() {
        guard !motion.isDeviceMotionActive else { return }
        guard motion.isDeviceMotionAvailable,
              CMMotionManager.availableAttitudeReferenceFrames().contains(.xTrueNorthZVertical) else {
            setWarning("Bússola indisponível neste aparelho.")
            return
        }
        motion.deviceMotionUpdateInterval = 1.0 / 30
        motion.showsDeviceMovementDisplay = true // tela de calibração do sistema, se preciso
        motion.startDeviceMotionUpdates(using: .xTrueNorthZVertical, to: .main) { [weak self] data, error in
            guard let self, self.active else { return }
            guard let data else {
                if error != nil { self.camera = nil; self.setWarning("Sensores indisponíveis: verifique a bússola e a localização.") }
                return
            }
            self.update(data)
        }
    }

    private func update(_ data: CMDeviceMotion) {
        if Date().timeIntervalSince(computedAt) > 10 { recompute() }
        let accuracy = data.magneticField.accuracy
        setWarning(accuracy == .uncalibrated || accuracy == .low ? "Calibre a bússola: mova o iPhone em 8." : nil)
        let m = data.attitude.rotationMatrix
        camera = CameraBasis(m11: m.m11, m12: m.m12, m13: m.m13,
                             m21: m.m21, m22: m.m22, m23: m.m23,
                             m31: m.m31, m32: m.m32, m33: m.m33)
    }

    private func setWarning(_ text: String?) {
        if warning != text { warning = text }
    }

    /// As posições mudam 0,25°/min: basta recalcular de vez em quando.
    private func recompute() {
        guard let c = coordinate else { return }
        computedAt = Date()
        let jd = SkyMath.julianDay(computedAt)
        func dir(_ ra: Double, _ dec: Double) -> SkyVector {
            SkyMath.direction(Equatorial(ra: ra, dec: dec), jd: jd, latitude: c.latitude, longitude: c.longitude)
        }
        // A ordem é a prioridade dos rótulos quando há sobreposição.
        var list = SkyBody.allCases.map {
            SkyObject(kind: .body, name: $0.rawValue, magnitude: 0,
                      direction: SkyMath.direction($0, jd: jd, latitude: c.latitude, longitude: c.longitude))
        }
        list += stars.compactMap { s -> SkyObject? in
            guard let n = s.n, let m = s.m else { return nil }
            return SkyObject(kind: .star, name: n, magnitude: m, direction: dir(s.ra, s.dec))
        }.sorted { $0.magnitude < $1.magnitude }
        list += messier.compactMap { o in
            guard let n = o.n else { return nil }
            return SkyObject(kind: .messier, name: "\(o.id) \(n)", magnitude: o.m ?? 0, direction: dir(o.ra, o.dec))
        }
        list += constellations.map {
            SkyObject(kind: .constellation, name: $0.n, magnitude: 0, direction: dir($0.ra, $0.dec))
        }
        objects = list.filter { $0.direction.u > -0.035 } // esconde o que está mais de 2° abaixo do horizonte
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { authorizationChanged() }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard active, let last = locations.last else { return }
        if coordinate == nil { computedAt = .distantPast }
        coordinate = last.coordinate
        startMotion()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if active && coordinate == nil { setWarning("Localização indisponível.") }
    }
}

/// Rótulos sobre o preview. Deve ocupar a tela inteira, como o preview (mesmo centro).
struct SkyOverlayView: View {
    @ObservedObject var sky: SkyOverlay
    let fieldOfView: Double
    let aspect: Double
    let zoom: Double

    var body: some View {
        // Lidos fora do Canvas para que cada leitura dos sensores redesenhe.
        let orientation = sky.camera
        let objects = sky.objects
        return Canvas { ctx, size in
            guard let camera = orientation,
                  let field = SkyMath.visibleField(longFOV: fieldOfView, aspect: aspect,
                                                   width: size.width, height: size.height, zoom: zoom) else { return }
            let limit = SkyMath.starMagnitudeLimit(zoom: zoom)
            var used: [CGRect] = []
            for object in objects {
                if object.kind == .star && object.magnitude > limit { continue }
                guard let p = SkyMath.project(object.direction, camera: camera,
                                              horizontalFOV: field.horizontalFOV, verticalFOV: field.verticalFOV) else { continue }
                let point = CGPoint(x: size.width / 2 + p.x * field.width / 2, y: size.height / 2 - p.y * field.height / 2)
                let text = ctx.resolve(label(object))
                let box = text.measure(in: size)
                let isConstellation = object.kind == .constellation
                let origin = isConstellation
                    ? CGPoint(x: point.x - box.width / 2, y: point.y - box.height / 2)
                    : CGPoint(x: point.x + 6, y: point.y - box.height / 2)
                let rect = CGRect(origin: origin, size: box)
                let free = !used.contains { $0.intersects(rect) }
                if !isConstellation {
                    let r: CGFloat = object.kind == .body ? 3.5 : 2
                    let dot = Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: 2 * r, height: 2 * r))
                    ctx.fill(dot, with: .color(Color(red: 1, green: 0.4, blue: 0.45)))
                }
                if free {
                    ctx.draw(text, in: rect)
                    used.append(rect)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func label(_ o: SkyObject) -> Text {
        let pink = Color(red: 1, green: 0.55, blue: 0.55)
        switch o.kind {
        case .body: return Text(o.name).font(.system(size: 14, weight: .semibold)).foregroundColor(pink)
        case .star: return Text(o.name).font(.system(size: 12)).foregroundColor(pink)
        case .messier: return Text(o.name).font(.system(size: 11)).italic().foregroundColor(pink.opacity(0.85))
        case .constellation: return Text(o.name.uppercased()).font(.system(size: 16, weight: .light)).foregroundColor(pink.opacity(0.5))
        }
    }
}

/// Aviso curto de calibração ou localização.
struct SkyWarningView: View {
    @ObservedObject var sky: SkyOverlay
    var body: some View {
        if let warning = sky.warning {
            Label(warning, systemImage: "exclamationmark.triangle").font(.caption2)
        }
    }
}
