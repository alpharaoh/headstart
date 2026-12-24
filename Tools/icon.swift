import AppKit

// Draws the app icon: a record button with a clock hand pointing just before the hour.
let size = 1024.0
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
NSGradient(starting: NSColor(red: 0.16, green: 0.20, blue: 0.27, alpha: 1), ending: NSColor(red: 0.07, green: 0.09, blue: 0.13, alpha: 1))!.draw(in: tile, angle: -90)

let center = NSPoint(x: 512, y: 512)
let ring = NSBezierPath()
ring.appendArc(withCenter: center, radius: 250, startAngle: 90, endAngle: 126, clockwise: true)
ring.lineWidth = 48
ring.lineCapStyle = .round
NSColor.white.setStroke()
ring.stroke()
NSColor(red: 1, green: 0.36, blue: 0.32, alpha: 1).setFill()
NSBezierPath(ovalIn: NSRect(x: 382, y: 382, width: 260, height: 260)).fill()
let mark = 108.0 * .pi / 180
NSBezierPath(ovalIn: NSRect(x: 512 + 250 * cos(mark) - 30, y: 512 + 250 * sin(mark) - 30, width: 60, height: 60)).fill()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
