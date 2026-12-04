// Draws the Glovebox app icon: a gauge whose needle sits in the "healthy" zone.
// Usage: swift tools/make-icon.swift <output.png> [size]
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let size = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2]) ?? 1024 : 1024
let scale = CGFloat(size) / 1024

let space = CGColorSpace(name: CGColorSpace.sRGB)!
// No alpha channel: the App Store rejects icons with transparency.
let context = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!
context.scaleBy(x: scale, y: scale)

func color(_ hex: UInt32) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1
    )
}

// Teal background, lighter at the top left.
let background = CGGradient(
    colorsSpace: space,
    colors: [color(0x14B8A6), color(0x0F766E), color(0x0B4F4A)] as CFArray,
    locations: [0, 0.55, 1]
)!
context.drawLinearGradient(background, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 1024, y: 0), options: [])

// Gauge: a 270° arc open at the bottom. CoreGraphics' origin is bottom-left, so angles run counter-clockwise.
let center = CGPoint(x: 512, y: 470)
context.setLineCap(.round)
context.setStrokeColor(color(0xFFFFFF))
context.setLineWidth(64)
context.addArc(center: center, radius: 290, startAngle: .pi * 1.25, endAngle: -.pi * 0.25, clockwise: true)
context.strokePath()

// Three short ticks inside the arc.
context.setLineWidth(22)
for degrees in [150.0, 90.0, 30.0] {
    let angle = CGFloat(degrees) * .pi / 180
    context.move(to: CGPoint(x: center.x + cos(angle) * 196, y: center.y + sin(angle) * 196))
    context.addLine(to: CGPoint(x: center.x + cos(angle) * 226, y: center.y + sin(angle) * 226))
}
context.strokePath()

// Amber needle pointing up and to the right.
let needle = CGFloat(55) * .pi / 180
context.setStrokeColor(color(0xFBBF24))
context.setLineWidth(44)
context.move(to: center)
context.addLine(to: CGPoint(x: center.x + cos(needle) * 225, y: center.y + sin(needle) * 225))
context.strokePath()

// Hub.
context.setFillColor(color(0xFFFFFF))
context.fillEllipse(in: CGRect(x: center.x - 56, y: center.y - 56, width: 112, height: 112))
context.setFillColor(color(0x0F766E))
context.fillEllipse(in: CGRect(x: center.x - 20, y: center.y - 20, width: 40, height: 40))

let image = context.makeImage()!
let destination = CGImageDestinationCreateWithURL(
    URL(fileURLWithPath: output) as CFURL, UTType.png.identifier as CFString, 1, nil
)!
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(output)") }
print("Wrote \(output) (\(size)x\(size))")
