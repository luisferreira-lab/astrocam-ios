import Foundation

/// Astronomia e projeção puras (só Foundation): testáveis no Mac com `make check`.
/// Ângulos em graus. Coordenadas equatoriais em J2000, salvo indicação.

struct Equatorial: Equatable {
    var ra: Double
    var dec: Double
}

/// Vetor no referencial local Norte-Leste-Cima.
struct SkyVector: Equatable {
    var n: Double
    var e: Double
    var u: Double
    func dot(_ o: SkyVector) -> Double { n * o.n + e * o.e + u * o.u }
}

/// Eixos da câmera traseira (retrato) expressos em Norte-Leste-Cima.
struct CameraBasis: Equatable {
    var right: SkyVector
    var up: SkyVector
    var forward: SkyVector

    init(right: SkyVector, up: SkyVector, forward: SkyVector) {
        self.right = right
        self.up = up
        self.forward = forward
    }

    /// A partir da `CMRotationMatrix` de `.xTrueNorthZVertical`. A matriz leva o referencial
    /// (X = norte, Y = oeste, Z = cima) para o aparelho (X = direita, Y = topo, Z = saindo da tela),
    /// então cada linha é um eixo do aparelho no referencial. A câmera traseira aponta para −Z.
    init(m11: Double, m12: Double, m13: Double,
         m21: Double, m22: Double, m23: Double,
         m31: Double, m32: Double, m33: Double) {
        right = SkyVector(n: m11, e: -m12, u: m13)
        up = SkyVector(n: m21, e: -m22, u: m23)
        forward = SkyVector(n: -m31, e: m32, u: -m33)
    }
}

enum SkyBody: String, CaseIterable {
    case moon = "Lua", mercury = "Mercúrio", venus = "Vênus", mars = "Marte"
    case jupiter = "Júpiter", saturn = "Saturno", uranus = "Urano", neptune = "Netuno"
}

enum SkyMath {
    private static let rad = Double.pi / 180
    private static let obliquityJ2000 = 23.43928

    static func normalize(_ deg: Double) -> Double {
        let r = deg.truncatingRemainder(dividingBy: 360)
        return r < 0 ? r + 360 : r
    }

    // MARK: - Tempo

    static func julianDay(_ date: Date) -> Double { date.timeIntervalSince1970 / 86400 + 2440587.5 }

    /// Séculos julianos desde J2000 (a diferença TT−UT, ~70 s, é ignorada).
    private static func centuries(_ jd: Double) -> Double { (jd - 2451545) / 36525 }

    static func gmst(_ jd: Double) -> Double {
        let t = centuries(jd)
        return normalize(280.46061837 + 360.98564736629 * (jd - 2451545) + 0.000387933 * t * t - t * t * t / 38_710_000)
    }

    /// Tempo sideral local; longitude positiva a leste.
    static func localSidereal(_ jd: Double, longitude: Double) -> Double { normalize(gmst(jd) + longitude) }

    // MARK: - Coordenadas

    /// Precessão J2000 → equinócio da data (Meeus, cap. 21).
    static func precess(_ p: Equatorial, to jd: Double) -> Equatorial {
        let t = centuries(jd)
        let zeta = (2306.2181 * t + 0.30188 * t * t + 0.017998 * t * t * t) / 3600
        let z = (2306.2181 * t + 1.09468 * t * t + 0.018203 * t * t * t) / 3600
        let theta = (2004.3109 * t - 0.42665 * t * t - 0.041833 * t * t * t) / 3600
        let a0 = (p.ra + zeta) * rad, d0 = p.dec * rad, th = theta * rad
        let a = cos(d0) * sin(a0)
        let b = cos(th) * cos(d0) * cos(a0) - sin(th) * sin(d0)
        let c = sin(th) * cos(d0) * cos(a0) + cos(th) * sin(d0)
        return Equatorial(ra: normalize(atan2(a, b) / rad + z), dec: asin(max(-1, min(1, c))) / rad)
    }

    /// RA/Dec da data → altitude e azimute (a partir do norte, para leste).
    static func horizontal(_ p: Equatorial, latitude: Double, lst: Double) -> (alt: Double, az: Double) {
        let h = (lst - p.ra) * rad, d = p.dec * rad, f = latitude * rad
        let sinAlt = sin(f) * sin(d) + cos(f) * cos(d) * cos(h)
        let az = atan2(-cos(d) * sin(h), sin(d) * cos(f) - cos(d) * cos(h) * sin(f))
        return (asin(max(-1, min(1, sinAlt))) / rad, normalize(az / rad))
    }

    static func vector(alt: Double, az: Double) -> SkyVector {
        let a = alt * rad, z = az * rad
        return SkyVector(n: cos(a) * cos(z), e: cos(a) * sin(z), u: sin(a))
    }

    /// Direção local de um ponto J2000.
    static func direction(_ p: Equatorial, jd: Double, latitude: Double, longitude: Double) -> SkyVector {
        let h = horizontal(precess(p, to: jd), latitude: latitude, lst: localSidereal(jd, longitude: longitude))
        return vector(alt: h.alt, az: h.az)
    }

    /// Direção local de um planeta ou da Lua. Na Lua, aplica a paralaxe (até ~1° no horizonte).
    static func direction(_ body: SkyBody, jd: Double, latitude: Double, longitude: Double) -> SkyVector {
        let p = precess(position(body, jd: jd), to: jd)
        var h = horizontal(p, latitude: latitude, lst: localSidereal(jd, longitude: longitude))
        if body == .moon { h.alt -= 0.95 * cos(h.alt * rad) }
        return vector(alt: h.alt, az: h.az)
    }

    private static func equatorial(eclipticX x: Double, y: Double, z: Double) -> Equatorial {
        let e = obliquityJ2000 * rad
        let ye = y * cos(e) - z * sin(e), ze = y * sin(e) + z * cos(e)
        return Equatorial(ra: normalize(atan2(ye, x) / rad), dec: atan2(ze, (x * x + ye * ye).squareRoot()) / rad)
    }

    // MARK: - Sol, planetas e Lua

    /// a, e, I, L, ϖ, Ω e as taxas por século.
    private typealias Elements = (base: [Double], rate: [Double])

    // JPL, "Approximate Positions of the Planets", tabela 1 (1800–2050).
    private static let earth: Elements = (
        [1.00000261, 0.01671123, -0.00001531, 100.46457166, 102.93768193, 0],
        [0.00000562, -0.00004392, -0.01294668, 35999.37244981, 0.32327364, 0])

    private static func elements(_ body: SkyBody) -> Elements? {
        switch body {
        case .moon: return nil
        case .mercury: return (
            [0.38709927, 0.20563593, 7.00497902, 252.25032350, 77.45779628, 48.33076593],
            [0.00000037, 0.00001906, -0.00594749, 149472.67411175, 0.16047689, -0.12534081])
        case .venus: return (
            [0.72333566, 0.00677672, 3.39467605, 181.97909950, 131.60246718, 76.67984255],
            [0.00000390, -0.00004107, -0.00078890, 58517.81538729, 0.00268329, -0.27769418])
        case .mars: return (
            [1.52371034, 0.09339410, 1.84969142, -4.55343205, -23.94362959, 49.55953891],
            [0.00001847, 0.00007882, -0.00813131, 19140.30268499, 0.44441088, -0.29257343])
        case .jupiter: return (
            [5.20288700, 0.04838624, 1.30439695, 34.39644051, 14.72847983, 100.47390909],
            [-0.00011607, -0.00013253, -0.00183714, 3034.74612775, 0.21252668, 0.20469106])
        case .saturn: return (
            [9.53667594, 0.05386179, 2.48599187, 49.95424423, 92.59887831, 113.66242448],
            [-0.00125060, -0.00050991, 0.00193609, 1222.49362201, -0.41897216, -0.28867794])
        case .uranus: return (
            [19.18916464, 0.04725744, 0.77263783, 313.23810451, 170.95427630, 74.01692503],
            [-0.00196176, -0.00004397, -0.00242939, 428.48202785, 0.40805281, 0.04240589])
        case .neptune: return (
            [30.06992276, 0.00859048, 1.77004347, -55.12002969, 44.96476227, 131.78422574],
            [0.00026291, 0.00005105, 0.00035372, 218.45945325, -0.32241464, -0.00508664])
        }
    }

    /// Posição heliocêntrica na eclíptica J2000, em UA.
    private static func heliocentric(_ el: Elements, _ t: Double) -> (x: Double, y: Double, z: Double) {
        let v = (0..<6).map { el.base[$0] + el.rate[$0] * t }
        let a = v[0], e = v[1], inc = v[2] * rad, node = v[5] * rad
        let w = (v[4] - v[5]) * rad
        var m = normalize(v[3] - v[4])
        if m > 180 { m -= 360 }
        let mr = m * rad
        var ecc = mr + e * sin(mr)
        for _ in 0..<8 { ecc -= (ecc - e * sin(ecc) - mr) / (1 - e * cos(ecc)) }
        let xp = a * (cos(ecc) - e), yp = a * (1 - e * e).squareRoot() * sin(ecc)
        let x = (cos(w) * cos(node) - sin(w) * sin(node) * cos(inc)) * xp + (-sin(w) * cos(node) - cos(w) * sin(node) * cos(inc)) * yp
        let y = (cos(w) * sin(node) + sin(w) * cos(node) * cos(inc)) * xp + (-sin(w) * sin(node) + cos(w) * cos(node) * cos(inc)) * yp
        let z = sin(w) * sin(inc) * xp + cos(w) * sin(inc) * yp
        return (x, y, z)
    }

    static func sunPosition(jd: Double) -> Equatorial {
        let p = heliocentric(earth, centuries(jd))
        return equatorial(eclipticX: -p.x, y: -p.y, z: -p.z)
    }

    /// Posição geocêntrica J2000.
    static func position(_ body: SkyBody, jd: Double) -> Equatorial {
        guard let el = elements(body) else { return moonPosition(jd: jd) }
        let t = centuries(jd)
        let p = heliocentric(el, t), o = heliocentric(earth, t)
        return equatorial(eclipticX: p.x - o.x, y: p.y - o.y, z: p.z - o.z)
    }

    /// Série curta do Astronomical Almanac (erro da ordem de 0,3°).
    private static func moonPosition(jd: Double) -> Equatorial {
        let t = centuries(jd)
        func s(_ a: Double, _ b: Double) -> Double { sin((a + b * t) * rad) }
        var lon = 218.32 + 481267.881 * t
        lon += 6.29 * s(135.0, 477198.87) - 1.27 * s(259.3, -413335.36)
        lon += 0.66 * s(235.7, 890534.22) + 0.21 * s(269.9, 954397.74)
        lon -= 0.19 * s(357.5, 35999.05) + 0.11 * s(186.5, 966404.03)
        var lat = 5.13 * s(93.3, 483202.02) + 0.28 * s(228.2, 960400.89)
        lat -= 0.28 * s(318.3, 6003.15) + 0.17 * s(217.6, -407332.21)
        lon -= 1.39697 * t // equinócio da data → J2000
        let l = lon * rad, b = lat * rad
        return equatorial(eclipticX: cos(b) * cos(l), y: cos(b) * sin(l), z: sin(b))
    }

    // MARK: - Projeção

    /// Ponto normalizado (−1…1, x para a direita, y para cima) ou nil se atrás ou fora do campo.
    static func project(_ dir: SkyVector, camera: CameraBasis, horizontalFOV: Double, verticalFOV: Double) -> (x: Double, y: Double)? {
        let depth = dir.dot(camera.forward)
        guard depth > 1e-6, horizontalFOV > 0, verticalFOV > 0 else { return nil }
        let x = dir.dot(camera.right) / depth / tan(horizontalFOV / 2 * rad)
        let y = dir.dot(camera.up) / depth / tan(verticalFOV / 2 * rad)
        guard abs(x) <= 1, abs(y) <= 1 else { return nil }
        return (x, y)
    }

    /// Área visível e campo de visão de um preview `resizeAspect` em retrato, centrado, com zoom só visual.
    /// - longFOV: `videoFieldOfView` (lado longo do sensor = vertical na tela).
    /// - aspect: lado curto / lado longo do formato.
    static func visibleField(longFOV: Double, aspect: Double, width: Double, height: Double, zoom: Double)
        -> (width: Double, height: Double, horizontalFOV: Double, verticalFOV: Double)? {
        guard longFOV > 0, longFOV < 180, aspect > 0, width > 0, height > 0, zoom > 0 else { return nil }
        let imageW = min(width, height * aspect), imageH = imageW / aspect
        let focal = imageH / 2 / tan(longFOV / 2 * rad) * zoom
        let w = min(width, imageW * zoom), h = min(height, imageH * zoom)
        return (w, h, 2 * atan(w / 2 / focal) / rad, 2 * atan(h / 2 / focal) / rad)
    }

    /// Magnitude limite das estrelas rotuladas: 2,5 sem zoom, mais fracas ao ampliar.
    static func starMagnitudeLimit(zoom: Double) -> Double { 2.5 + log2(max(1, zoom)) }
}

// MARK: - Catálogos (JSON em AstroCam/Resources)

struct CatalogStar: Decodable {
    let n: String?
    let ra: Double
    let dec: Double
    let m: Double?
}

struct CatalogMessier: Decodable {
    let id: String
    let n: String?
    let ra: Double
    let dec: Double
    let m: Double?
}

struct CatalogConstellation: Decodable {
    let abbr: String
    let n: String
    let ra: Double
    let dec: Double
}

enum SkyCatalog {
    /// Arquivo ausente ou inválido → lista vazia.
    static func load<T: Decodable>(_ url: URL?) -> [T] {
        guard let url, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([T].self, from: data)) ?? []
    }
}
