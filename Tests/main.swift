import Foundation

// Executável de teste (compilado junto com CameraMath.swift e SkyMath.swift por `make check`).
var failures = 0
func check(_ cond: Bool, _ msg: String) {
    print((cond ? "ok    " : "FALHA ") + msg)
    if !cond { failures += 1 }
}
func near(_ a: Double, _ b: Double, _ tol: Double = 1e-6) -> Bool { abs(a - b) <= tol * max(1, abs(b)) }

check(CameraMath.clamp(5, 0, 3) == 3 && CameraMath.clamp(-1, 0, 3) == 0, "clamp")
check(CameraMath.clamp(2, 5, 1) == 5, "clamp com faixa invertida não quebra")

let lo = 1.0 / 8000, hi = 1.0
check(near(CameraMath.logValue(0, min: lo, max: hi), lo), "log slider início")
check(near(CameraMath.logValue(1, min: lo, max: hi), hi), "log slider fim")
check(near(CameraMath.logValue(0.5, min: 50, max: 3200), 400), "log slider meio ISO 50–3200 = 400")
check(near(CameraMath.logValue(2, min: lo, max: hi), hi), "log slider fora da faixa é limitado")
for t in [0.1, 0.37, 0.9] {
    let v = CameraMath.logValue(t, min: lo, max: hi)
    check(near(CameraMath.logPosition(v, min: lo, max: hi), t), "log ida e volta \(t)")
}

check(CameraMath.shutterText(1.0 / 250) == "1/250", "texto 1/250")
check(CameraMath.shutterText(0.25) == "1/4", "texto 1/4")
check(CameraMath.shutterText(0.8) == "0.8 s", "texto 0.8 s")

let g = CameraMath.clampGains(r: 0.5, g: 2, b: 9, maxGain: 4)
check(g.0 == 1 && g.1 == 2 && g.2 == 4, "ganhos de WB limitados a 1...max")

let hist = CameraMath.histogram([0, 0, 255, 251, 128])
check(hist[0] == 2 && hist[255] == 1 && hist.reduce(0, +) == 5, "histograma")
check(near(CameraMath.saturatedFraction(hist), 0.4), "fração saturada")

// imagem nítida (tabuleiro) vs borrada (constante)
let w = 32, h = 32
let sharp = (0..<(w * h)).map { i -> UInt8 in ((i % w) / 2 + (i / w) / 2) % 2 == 0 ? 0 : 255 }
let flat = [UInt8](repeating: 128, count: w * h)
check(CameraMath.sharpness(sharp, width: w, height: h) > CameraMath.sharpness(flat, width: w, height: h) + 1000, "nitidez distingue foco")
check(CameraMath.sharpness([1, 2], width: 1, height: 2) == 0, "nitidez com região inválida")

let best = CameraMath.bestLongExposure([(12_000_000, 0.5), (48_000_000, 1.0), (12_000_000, 1.0)])
check(best == 1, "formato de exposição longa (empate → maior)")
check(CameraMath.bestLongExposure([]) == nil, "sem formatos")

// MARK: - SkyMath

func utc(_ s: String) -> Double { SkyMath.julianDay(ISO8601DateFormatter().date(from: s)!) }
func close(_ a: Double, _ b: Double, _ tol: Double) -> Bool { abs(a - b) <= tol }
/// Separação angular em graus.
func separation(_ a: Equatorial, _ b: Equatorial) -> Double {
    let va = SkyMath.vector(alt: a.dec, az: a.ra), vb = SkyMath.vector(alt: b.dec, az: b.ra)
    return acos(max(-1, min(1, va.dot(vb)))) * 180 / .pi
}

check(SkyMath.julianDay(Date(timeIntervalSince1970: 946_728_000)) == 2451545, "JD de J2000")
// Meeus, exemplos 12.a e 12.b
check(close(SkyMath.gmst(utc("1987-04-10T00:00:00Z")), 197.693195, 1e-4), "GMST 1987-04-10 0h")
check(close(SkyMath.gmst(utc("1987-04-10T19:21:00Z")), 128.737873, 1e-4), "GMST 1987-04-10 19:21")
check(close(SkyMath.localSidereal(utc("1987-04-10T19:21:00Z"), longitude: -77.065556), 51.672317, 1e-3), "tempo sideral local")

// Meeus, exemplo 13.b: Vênus visto de Washington (azimute do livro é a partir do sul)
let hz = SkyMath.horizontal(Equatorial(ra: 347.3193375, dec: -6.719892), latitude: 38.921389,
                            lst: SkyMath.localSidereal(utc("1987-04-10T19:21:00Z"), longitude: -77.065556))
check(close(hz.alt, 15.1249, 0.02) && close(hz.az, 248.0337, 0.02), "RA/Dec → alt/az")

let now = utc("2026-12-26T03:00:00Z")
let polaris = Equatorial(ra: 37.9546, dec: 89.2641)
check(close(SkyMath.precess(polaris, to: now).dec, 89.37, 0.02), "precessão da Polaris")
for lat in [40.0, 10.0] {
    let d = SkyMath.direction(polaris, jd: now, latitude: lat, longitude: -50)
    check(close(asin(d.u) * 180 / .pi, lat, 0.8) && d.n > 0, "altitude da Polaris ≈ latitude \(lat)")
}

// Sol: meio-dia em Greenwich no equinócio → altitude ≈ 90 − latitude, ao sul
let noon = utc("2026-03-20T12:07:00Z")
let sunNoon = SkyMath.horizontal(SkyMath.precess(SkyMath.sunPosition(jd: noon), to: noon),
                                 latitude: 45, lst: SkyMath.localSidereal(noon, longitude: 0))
check(close(sunNoon.alt, 45, 0.5) && close(sunNoon.az, 180, 1), "Sol ao meio-dia")

// JPL Horizons, geocêntrico astrométrico (J2000), 2026-03-15 0h UTC
let ref = utc("2026-03-15T00:00:00Z")
check(separation(SkyMath.sunPosition(jd: ref), Equatorial(ra: 354.53573, dec: -2.36418)) < 0.2, "Sol × Horizons")
check(separation(SkyMath.position(.venus, jd: ref), Equatorial(ra: 9.84382, dec: 3.10000)) < 0.2, "Vênus × Horizons")
check(separation(SkyMath.position(.mars, jd: ref), Equatorial(ra: 341.39493, dec: -9.04698)) < 0.2, "Marte × Horizons")
check(separation(SkyMath.position(.jupiter, jd: ref), Equatorial(ra: 106.04427, dec: 22.97680)) < 0.3, "Júpiter × Horizons")
check(separation(SkyMath.position(.moon, jd: ref), Equatorial(ra: 307.30462, dec: -22.09407)) < 1, "Lua × Horizons")
// Meeus, exemplo 47.a (equinócio da data)
let moonDate = utc("1992-04-12T00:00:00Z")
check(separation(SkyMath.precess(SkyMath.position(.moon, jd: moonDate), to: moonDate), Equatorial(ra: 134.6885, dec: 13.7684)) < 1, "Lua 1992 × Meeus")
// Grande conjunção Júpiter–Saturno de 2020 (~0,1°)
let conj = utc("2020-12-21T18:00:00Z")
check(separation(SkyMath.position(.jupiter, jd: conj), SkyMath.position(.saturn, jd: conj)) < 0.3, "conjunção Júpiter–Saturno")

// Atitude: iPhone em pé com a câmera para o norte. Referencial: X norte, Y oeste, Z cima.
// Aparelho: X (direita) = leste, Y (topo) = cima, Z (tela) = sul.
let north = CameraBasis(m11: 0, m12: -1, m13: 0, m21: 0, m22: 0, m23: 1, m31: -1, m32: 0, m33: 0)
func proj(_ alt: Double, _ az: Double, _ cam: CameraBasis) -> (x: Double, y: Double)? {
    SkyMath.project(SkyMath.vector(alt: alt, az: az), camera: cam, horizontalFOV: 50, verticalFOV: 65)
}
let center = proj(0, 0, north)
check(center != nil && close(center!.x, 0, 1e-9) && close(center!.y, 0, 1e-9), "projeção do centro")
check((proj(0, 10, north)?.x ?? -1) > 0, "leste fica à direita olhando para o norte")
check((proj(10, 0, north)?.y ?? -1) > 0, "mais alto fica em cima")
check(proj(0, 180, north) == nil, "atrás da câmera")
check(proj(0, 40, north) == nil && proj(0, 24, north) != nil, "limite do campo horizontal")
// Deitado com a tela para baixo (câmera no zênite), topo do aparelho para o norte.
let zenith = CameraBasis(m11: 0, m12: 1, m13: 0, m21: 1, m22: 0, m23: 0, m31: 0, m32: 0, m33: -1)
check((proj(90, 0, zenith)?.y).map { close($0, 0, 1e-9) } ?? false, "zênite no centro")
check((proj(80, 0, zenith)?.y ?? -1) > 0 && (proj(80, 270, zenith)?.x ?? -1) > 0, "zênite: norte em cima, oeste à direita")

let field = SkyMath.visibleField(longFOV: 70, aspect: 0.75, width: 400, height: 870, zoom: 1)!
check(field.width == 400 && close(field.height, 533.333, 0.01), "área da imagem 3:4")
check(close(field.verticalFOV, 70, 1e-6) && close(field.horizontalFOV, 55.41, 0.05), "FOV em retrato")
let zoomed = SkyMath.visibleField(longFOV: 70, aspect: 0.75, width: 400, height: 870, zoom: 2)!
check(zoomed.width == 400 && zoomed.height == 870, "zoom preenche a tela")
check(close(tan(zoomed.horizontalFOV / 2 * .pi / 180), tan(field.horizontalFOV / 2 * .pi / 180) / 2, 1e-9), "zoom reduz o campo")
check(SkyMath.visibleField(longFOV: 0, aspect: 0.75, width: 400, height: 870, zoom: 1) == nil, "sem FOV")
check(SkyMath.starMagnitudeLimit(zoom: 1) == 2.5 && SkyMath.starMagnitudeLimit(zoom: 4) == 4.5, "magnitude limite")

// Catálogos
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("astrocam-stars-\(UUID()).json")
try! Data(#"[{"n":null,"ra":1,"dec":2,"m":3},{"n":"Vega","ra":279.23,"dec":38.78,"m":0.03}]"#.utf8).write(to: tmp)
let loaded: [CatalogStar] = SkyCatalog.load(tmp)
check(loaded.count == 2 && loaded[0].n == nil && loaded[1].n == "Vega", "catálogo de estrelas")
try? FileManager.default.removeItem(at: tmp)
let missing: [CatalogMessier] = SkyCatalog.load(tmp)
check(missing.isEmpty && (SkyCatalog.load(nil) as [CatalogConstellation]).isEmpty, "catálogo ausente")

print(failures == 0 ? "\nTudo ok" : "\n\(failures) falha(s)")
exit(failures == 0 ? 0 : 1)
