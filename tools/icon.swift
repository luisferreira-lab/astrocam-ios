// Gera o ícone do app (1024×1024, opaco): céu noturno, Via Láctea, Lua crescente e retícula vermelha.
// Uso: swift tools/icon.swift <saida.png>
import AppKit

let S: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: cs, components: [r, g, b, a])! }

// gerador determinístico
var seed: UInt64 = 42
func rnd() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(seed >> 33) / CGFloat(1 << 31) }

// 1. fundo: azul-noite no alto, preto embaixo
let bg = CGGradient(colorsSpace: cs, colors: [rgb(0.07, 0.09, 0.24), rgb(0.03, 0.03, 0.10), rgb(0.01, 0.01, 0.03)] as CFArray, locations: [0, 0.55, 1])!
ctx.drawRadialGradient(bg, startCenter: CGPoint(x: S * 0.35, y: S * 0.85), startRadius: 0,
                       endCenter: CGPoint(x: S * 0.5, y: S * 0.5), endRadius: S * 0.95, options: [.drawsAfterEndLocation])

// 2. Via Láctea: faixa diagonal de brilho difuso
func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: CGColor) {
    let g = CGGradient(colorsSpace: cs, colors: [c, c.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(g, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
}
for i in 0..<26 {
    let t = CGFloat(i) / 25
    let x = S * (-0.05 + 1.1 * t), y = S * (0.05 + 0.95 * t) + (rnd() - 0.5) * 90
    glow(x, y, 150 + rnd() * 120, rgb(0.45, 0.38, 0.70, 0.07))
    glow(x + (rnd() - 0.5) * 80, y + (rnd() - 0.5) * 80, 70 + rnd() * 60, rgb(0.85, 0.70, 0.75, 0.06))
}

// 3. estrelas: mais densas perto da faixa
func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ a: CGFloat, warm: Bool) {
    let c = warm ? rgb(1, 0.88, 0.75, a) : rgb(0.85, 0.92, 1, a)
    glow(x, y, r * 3, c.copy(alpha: a * 0.35)!)
    ctx.setFillColor(c)
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}
for _ in 0..<700 {
    let t = rnd(), off = (rnd() - 0.5) * (rnd() < 0.6 ? 220 : 1100)
    let x = S * t + off * 0.7, y = S * t - off * 0.7
    guard x > 0, x < S, y > 0, y < S else { continue }
    star(x, y, 0.6 + pow(rnd(), 4) * 2.4, 0.35 + rnd() * 0.6, warm: rnd() < 0.3)
}
// estrelas brilhantes com raios de difração
for (x, y, r) in [(0.17, 0.80, 7.0), (0.84, 0.30, 6.0), (0.78, 0.88, 4.5), (0.12, 0.22, 4.0)] as [(CGFloat, CGFloat, CGFloat)] {
    let p = CGPoint(x: S * x, y: S * y)
    glow(p.x, p.y, r * 9, rgb(0.8, 0.9, 1, 0.35))
    ctx.setStrokeColor(rgb(0.9, 0.95, 1, 0.75)); ctx.setLineWidth(1.6)
    ctx.move(to: CGPoint(x: p.x - r * 7, y: p.y)); ctx.addLine(to: CGPoint(x: p.x + r * 7, y: p.y))
    ctx.move(to: CGPoint(x: p.x, y: p.y - r * 7)); ctx.addLine(to: CGPoint(x: p.x, y: p.y + r * 7))
    ctx.strokePath()
    star(p.x, p.y, r * 0.6, 1, warm: false)
}

// 4. Lua crescente no centro
let c = CGPoint(x: S / 2, y: S / 2), R: CGFloat = 215
glow(c.x, c.y, R * 1.9, rgb(1, 0.93, 0.78, 0.22))
ctx.saveGState()
// disco da Lua menos o disco de sombra
ctx.addEllipse(in: CGRect(x: c.x - R, y: c.y - R, width: 2 * R, height: 2 * R)); ctx.clip()
let shadow = CGMutablePath()
shadow.addRect(CGRect(x: 0, y: 0, width: S, height: S))
shadow.addEllipse(in: CGRect(x: c.x - R + 110, y: c.y - R + 55, width: 2 * R, height: 2 * R))
ctx.addPath(shadow); ctx.clip(using: .evenOdd)
let mg = CGGradient(colorsSpace: cs, colors: [rgb(1, 0.98, 0.90), rgb(0.96, 0.84, 0.60), rgb(0.78, 0.62, 0.42)] as CFArray, locations: [0, 0.6, 1])!
ctx.drawLinearGradient(mg, start: CGPoint(x: c.x - R, y: c.y + R), end: CGPoint(x: c.x + R, y: c.y - R), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
// crateras suaves
for (dx, dy, r) in [(-150, -40, 34), (-115, 95, 22), (-60, -150, 26), (-170, 60, 16), (-95, 20, 14)] as [(CGFloat, CGFloat, CGFloat)] {
    ctx.setFillColor(rgb(0.62, 0.50, 0.36, 0.35))
    ctx.fillEllipse(in: CGRect(x: c.x + dx - r, y: c.y + dy - r, width: 2 * r, height: 2 * r))
}
ctx.restoreGState()

// 5. retícula vermelha (a marca do app: mira do telescópio)
let red = rgb(1, 0.22, 0.20, 0.95)
ctx.setStrokeColor(red)
ctx.setShadow(offset: .zero, blur: 18, color: rgb(1, 0.1, 0.1, 0.9))
ctx.setLineWidth(14)
ctx.strokeEllipse(in: CGRect(x: c.x - 330, y: c.y - 330, width: 660, height: 660))
ctx.setLineWidth(9)
for (a, b) in [((c.x, c.y + 300), (c.x, c.y + 420)), ((c.x, c.y - 300), (c.x, c.y - 420)),
               ((c.x + 300, c.y), (c.x + 420, c.y)), ((c.x - 300, c.y), (c.x - 420, c.y))] {
    ctx.move(to: CGPoint(x: a.0, y: a.1)); ctx.addLine(to: CGPoint(x: b.0, y: b.1))
}
ctx.strokePath()
ctx.setLineWidth(5)
for k in 0..<36 where k % 9 != 0 { // marcas finas no anel
    let ang = CGFloat(k) * .pi / 18
    ctx.move(to: CGPoint(x: c.x + cos(ang) * 312, y: c.y + sin(ang) * 312))
    ctx.addLine(to: CGPoint(x: c.x + cos(ang) * (k % 3 == 0 ? 280 : 296), y: c.y + sin(ang) * (k % 3 == 0 ? 280 : 296)))
}
ctx.strokePath()

let img = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("ok \(out)")
