import AppKit
let size = CGSize(width: 1024, height: 1024)
let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
context.setFillColor(CGColor(red: 0.045, green: 0.19, blue: 0.17, alpha: 1))
context.fill(CGRect(origin: .zero, size: size))
context.setLineWidth(83)
context.setLineCap(.round)
context.setLineJoin(.round)
for (offset, color) in [(0, CGColor(red: 0.5, green: 0.93, blue: 0.71, alpha: 1)), (150, CGColor(red: 0.94, green: 0.96, blue: 0.83, alpha: 1))] {
    let shift = CGFloat(offset)
    context.setStrokeColor(color)
    context.move(to: CGPoint(x: 190, y: 360 + shift))
    context.addLine(to: CGPoint(x: 340, y: 360 + shift))
    context.addCurve(to: CGPoint(x: 680, y: 560 + shift), control1: CGPoint(x: 480, y: 360 + shift), control2: CGPoint(x: 500, y: 560 + shift))
    context.addLine(to: CGPoint(x: 830, y: 560 + shift))
    context.strokePath()
}
let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
