import AppKit

// Draws the picture behind the icons in the disk image. Usage: dmg-background <output.png> <scale>
let scale = Double(CommandLine.arguments[2])!
let width = 660.0, height = 420.0
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale), bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: width, height: height)
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let canvas = NSRect(x: 0, y: 0, width: width, height: height)

func color(_ hex: Int, _ alpha: Double = 1) -> NSColor {
    NSColor(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: alpha)
}

func glow(_ hex: Int, _ alpha: Double, x: Double, y: Double, radius: Double) {
    NSGradient(starting: color(hex, alpha), ending: color(hex, 0))!
        .draw(fromCenter: NSPoint(x: x, y: y), radius: 0, toCenter: NSPoint(x: x, y: y), radius: radius)
}

func write(_ text: String, size: Double, weight: NSFont.Weight, color: NSColor, y: Double) {
    let line = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
    line.draw(at: NSPoint(x: (width - line.size().width) / 2, y: y))
}

NSGradient(starting: color(0xF4F6FA), ending: color(0xDDE3EC))!.draw(in: canvas, angle: -90)
glow(0xFF5C52, 0.30, x: 180, y: 215, radius: 230)
glow(0x5B7CFA, 0.26, x: 490, y: 215, radius: 250)
glow(0xFFFFFF, 0.70, x: 330, y: 430, radius: 300)

write("Drag Headstart into Applications", size: 21, weight: .semibold, color: color(0x141922), y: 344)
write("Then open it from there", size: 13, weight: .regular, color: color(0x4A5464), y: 320)

// The arrow between the two icons, at the height of their centers.
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 283, y: 215))
arrow.line(to: NSPoint(x: 375, y: 215))
arrow.move(to: NSPoint(x: 358, y: 232))
arrow.line(to: NSPoint(x: 375, y: 215))
arrow.line(to: NSPoint(x: 358, y: 198))
arrow.lineWidth = 5
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
color(0xE8473D).setStroke()
arrow.stroke()

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
