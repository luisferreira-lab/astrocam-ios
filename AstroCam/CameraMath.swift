import Foundation

/// Lógica pura (sem AVFoundation): testável no Mac com `make check`.
/// Valores fora da faixa nas APIs manuais da câmera geram NSException (não capturável em Swift),
/// por isso TODO valor passa por estas funções antes de chegar ao dispositivo.
enum CameraMath {
    static func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T {
        guard lo <= hi else { return lo }
        return min(max(v, lo), hi)
    }

    /// Slider 0...1 → valor em escala logarítmica (exposição, ISO).
    static func logValue(_ t: Double, min lo: Double, max hi: Double) -> Double {
        guard lo > 0, hi > lo else { return lo }
        let t = clamp(t, 0, 1)
        return exp(log(lo) + t * (log(hi) - log(lo)))
    }

    /// Valor → posição 0...1 do slider logarítmico.
    static func logPosition(_ v: Double, min lo: Double, max hi: Double) -> Double {
        guard lo > 0, hi > lo else { return 0 }
        return clamp((log(clamp(v, lo, hi)) - log(lo)) / (log(hi) - log(lo)), 0, 1)
    }

    /// Texto do tempo de exposição: "1/250", "1/4", "0.8 s".
    static func shutterText(_ seconds: Double) -> String {
        guard seconds > 0 else { return "—" }
        if seconds >= 0.4 { return String(format: "%.1f s", seconds) }
        return "1/\(Int((1 / seconds).rounded()))"
    }

    /// Ganhos de balanço de branco válidos: cada canal em 1...maxGain.
    static func clampGains(r: Float, g: Float, b: Float, maxGain: Float) -> (Float, Float, Float) {
        let hi = Swift.max(1, maxGain)
        return (clamp(r, 1, hi), clamp(g, 1, hi), clamp(b, 1, hi))
    }

    /// Histograma de 256 classes a partir de luminância 8 bits.
    static func histogram(_ luma: [UInt8]) -> [Int] {
        var h = [Int](repeating: 0, count: 256)
        for v in luma { h[Int(v)] += 1 }
        return h
    }

    /// Fração de pixels saturados (≥ 250).
    static func saturatedFraction(_ hist: [Int]) -> Double {
        let total = hist.reduce(0, +)
        guard total > 0 else { return 0 }
        return Double(hist[250...].reduce(0, +)) / Double(total)
    }

    /// Nitidez: variância do laplaciano numa região w×h de luminância. Maior = mais focado.
    static func sharpness(_ luma: [UInt8], width w: Int, height h: Int) -> Double {
        guard w > 2, h > 2, luma.count >= w * h else { return 0 }
        var s = 0.0, s2 = 0.0, n = 0.0
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let i = y * w + x
                let l = 4 * Double(luma[i]) - Double(luma[i - 1]) - Double(luma[i + 1]) - Double(luma[i - w]) - Double(luma[i + w])
                s += l; s2 += l * l; n += 1
            }
        }
        let m = s / n
        return s2 / n - m * m
    }

    /// Escolhe, entre formatos (dimensão, exposição máxima), o de maior exposição; empate → maior dimensão.
    static func bestLongExposure(_ formats: [(pixels: Int, maxExposure: Double)]) -> Int? {
        formats.indices.max { a, b in
            let fa = formats[a], fb = formats[b]
            if abs(fa.maxExposure - fb.maxExposure) > 1e-6 { return fa.maxExposure < fb.maxExposure }
            return fa.pixels < fb.pixels
        }
    }
}
