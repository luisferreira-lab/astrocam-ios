import Foundation

// Executável de teste (compilado junto com CameraMath.swift por `make check`).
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

print(failures == 0 ? "\nTudo ok" : "\n\(failures) falha(s)")
exit(failures == 0 ? 0 : 1)
