import AppKit

func drawMark(size: CGFloat) -> NSBitmapImageRep {
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  let context = NSGraphicsContext.current!.cgContext
  context.translateBy(x: 0, y: size)
  context.scaleBy(x: size / 100, y: -size / 100)

  let inset: CGFloat = 9
  let box = CGRect(x: inset, y: inset, width: 100 - inset * 2, height: 100 - inset * 2)
  context.saveGState()
  context.translateBy(x: box.minX, y: box.minY)
  context.scaleBy(x: box.width / 100, y: box.height / 100)

  let rounded = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), cornerWidth: 23, cornerHeight: 23, transform: nil)
  context.addPath(rounded)
  context.clip()
  let gradient = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [CGColor(red: 0.188, green: 0.216, blue: 0.227, alpha: 1), CGColor(red: 0.086, green: 0.098, blue: 0.102, alpha: 1)] as CFArray,
    locations: [0, 1])!
  context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 100), options: [])
  context.resetClip()

  context.setLineCap(.round)
  context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
  context.setLineWidth(9)
  context.move(to: CGPoint(x: 36, y: 74))
  context.addLine(to: CGPoint(x: 36, y: 40))
  context.strokePath()
  context.addEllipse(in: CGRect(x: 36, y: 35, width: 26, height: 26))
  context.strokePath()

  let teal = CGColor(red: 0.098, green: 0.776, blue: 0.690, alpha: 1)
  context.setStrokeColor(teal)
  context.setLineWidth(6)
  context.addArc(center: CGPoint(x: 56, y: 48), radius: 19.2, startAngle: -0.89, endAngle: 0.89, clockwise: false)
  context.strokePath()
  context.setStrokeColor(teal.copy(alpha: 0.55)!)
  context.setLineWidth(5)
  context.addArc(center: CGPoint(x: 56, y: 48), radius: 31.1, startAngle: -0.83, endAngle: 0.83, clockwise: false)
  context.strokePath()

  context.setFillColor(CGColor(red: 1, green: 0.812, blue: 0.29, alpha: 1))
  context.fillEllipse(in: CGRect(x: 68, y: 18, width: 8, height: 8))
  context.restoreGState()
  NSGraphicsContext.restoreGraphicsState()
  return rep
}

let iconset = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let rep = drawMark(size: CGFloat(base * scale))
    let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
    try rep.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
  }
}
