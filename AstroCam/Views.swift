import AVFoundation
import SwiftUI

/// Pré-visualização da câmera.
struct PreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> LayerView {
        let v = LayerView()
        v.backgroundColor = .black
        v.preview.session = session
        v.preview.videoGravity = .resizeAspect
        return v
    }
    func updateUIView(_ uiView: LayerView, context: Context) {}
}

/// Histograma de luminância.
struct HistogramView: View {
    let bins: [Int]
    var body: some View {
        Canvas { ctx, size in
            let maxV = max(1, bins.dropFirst().dropLast().max() ?? 1)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: size.height))
            for (i, v) in bins.enumerated() {
                let x = CGFloat(i) / 255 * size.width
                let y = size.height - min(1, CGFloat(v) / CGFloat(maxV)) * size.height
                path.addLine(to: CGPoint(x: x, y: y))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            ctx.fill(path, with: .color(.red.opacity(0.7)))
        }
        .background(Color.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

enum ReticleStyle: String, CaseIterable, Identifiable {
    case none = "Nenhuma", cross = "Cruz", circles = "Cruz + círculos", grid = "Grade"
    var id: String { rawValue }
}

struct ReticleView: View {
    let style: ReticleStyle
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let unit = min(size.width, size.height) / 100
            var p = Path()
            if style == .cross || style == .circles {
                p.move(to: CGPoint(x: 0, y: c.y)); p.addLine(to: CGPoint(x: c.x - 3 * unit, y: c.y))
                p.move(to: CGPoint(x: c.x + 3 * unit, y: c.y)); p.addLine(to: CGPoint(x: size.width, y: c.y))
                p.move(to: CGPoint(x: c.x, y: 0)); p.addLine(to: CGPoint(x: c.x, y: c.y - 3 * unit))
                p.move(to: CGPoint(x: c.x, y: c.y + 3 * unit)); p.addLine(to: CGPoint(x: c.x, y: size.height))
            }
            if style == .circles {
                for r in [6.0, 18, 36] {
                    p.addEllipse(in: CGRect(x: c.x - r * unit, y: c.y - r * unit, width: 2 * r * unit, height: 2 * r * unit))
                }
            }
            if style == .grid {
                for i in stride(from: -40.0, through: 40, by: 10) {
                    p.move(to: CGPoint(x: c.x + i * unit, y: 0)); p.addLine(to: CGPoint(x: c.x + i * unit, y: size.height))
                    p.move(to: CGPoint(x: 0, y: c.y + i * unit)); p.addLine(to: CGPoint(x: size.width, y: c.y + i * unit))
                }
            }
            ctx.stroke(p, with: .color(.red.opacity(0.7)), lineWidth: 0.7)
        }
        .allowsHitTesting(false)
    }
}

/// Slider em escala logarítmica para exposição e ISO.
struct LogSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let text: (Double) -> String
    var onCommit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack { Text(title); Spacer(); Text(text(value)).monospacedDigit() }.font(.caption)
            Slider(value: Binding(
                get: { CameraMath.logPosition(value, min: range.lowerBound, max: range.upperBound) },
                set: { value = CameraMath.logValue($0, min: range.lowerBound, max: range.upperBound); onCommit() }
            ), in: 0...1)
        }
    }
}

struct DiagnosticsView: View {
    @EnvironmentObject var camera: CameraController
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(camera.diagnostics).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    Text("""
                    Como usar
                    1. Use a lente Principal 1×: maior sensor, mais fácil de alinhar.
                    2. Desligue Auto em Exposição; comece com ISO 400 e 1/30 e ajuste pelo histograma (sem saturar a Lua).
                    3. Desligue Auto em Foco e ajuste pelo medidor de nitidez e pela lupa. A posição fica salva por lente.
                    4. Fixe o balanço de branco para todas as fotos da sequência terem a mesma cor.
                    5. Dispare pelo botão de volume ou com timer para não tremer.
                    """).font(.callout)
                }.padding()
            }
            .navigationTitle("Diagnóstico")
            .toolbar { Button("Fechar") { dismiss() } }
        }
        .onAppear { camera.refreshDiagnostics() }
    }
}
