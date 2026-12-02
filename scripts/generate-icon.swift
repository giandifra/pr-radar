#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

func drawAppIcon(size: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()

    guard let ctx = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let scale = size / 1024.0
    ctx.scaleBy(x: scale, y: scale)

    // macOS Big Sur+ HIG icon canvas: 824x824 squircle centered in 1024x1024
    let iconRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let cornerRadius: CGFloat = 186
    let squirclePath = NSBezierPath(roundedRect: iconRect, xRadius: cornerRadius, yRadius: cornerRadius)

    // 1. Subtle drop shadow behind the squircle
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -18),
        blur: 32,
        color: NSColor(calibratedWhite: 0, alpha: 0.42).cgColor
    )
    NSColor(calibratedRed: 0.06, green: 0.10, blue: 0.20, alpha: 1.0).setFill()
    squirclePath.fill()
    ctx.restoreGState()

    // Clip all interior layers to the squircle
    ctx.saveGState()
    squirclePath.addClip()

    // 2. Deep midnight-indigo background gradient
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(calibratedRed: 0.05, green: 0.08, blue: 0.17, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.09, green: 0.15, blue: 0.30, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.12, green: 0.22, blue: 0.40, alpha: 1.0).cgColor
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: 512, y: 100),
            end: CGPoint(x: 512, y: 924),
            options: []
        )
    }

    // 3. Soft radial glow in the upper-right (radar origin)
    let radarCenter = CGPoint(x: 668, y: 690)
    let glowColors = [
        NSColor(calibratedRed: 0.13, green: 0.83, blue: 0.93, alpha: 0.26).cgColor,
        NSColor(calibratedRed: 0.13, green: 0.83, blue: 0.93, alpha: 0.0).cgColor
    ] as CFArray
    if let glowGradient = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glowGradient,
            startCenter: radarCenter,
            startRadius: 10,
            endCenter: radarCenter,
            endRadius: 520,
            options: []
        )
    }

    // 4. Radar sweep wedge (subtle cyan cone)
    ctx.saveGState()
    let sweepPath = CGMutablePath()
    sweepPath.move(to: radarCenter)
    sweepPath.addArc(
        center: radarCenter,
        radius: 560,
        startAngle: .pi * 0.92,
        endAngle: .pi * 1.32,
        clockwise: false
    )
    sweepPath.closeSubpath()
    ctx.addPath(sweepPath)
    ctx.clip()

    let sweepColors = [
        NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.24).cgColor,
        NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.02).cgColor
    ] as CFArray
    if let sweepGradient = CGGradient(colorsSpace: colorSpace, colors: sweepColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            sweepGradient,
            startCenter: radarCenter,
            startRadius: 20,
            endCenter: radarCenter,
            endRadius: 540,
            options: []
        )
    }
    ctx.restoreGState()

    // 5. Concentric radar rings
    let ringRadii: [(CGFloat, CGFloat)] = [
        (140, 0.34),
        (255, 0.22),
        (375, 0.14),
        (495, 0.08)
    ]
    for (radius, alpha) in ringRadii {
        ctx.saveGState()
        ctx.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: alpha).cgColor)
        ctx.setLineWidth(6)
        ctx.addArc(center: radarCenter, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // 6. Git Pull Request Symbol (bold, crisp white with soft shadow)
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -8),
        blur: 18,
        color: NSColor(calibratedWhite: 0, alpha: 0.35).cgColor
    )

    let strokeColor = NSColor(calibratedWhite: 0.98, alpha: 1.0).cgColor
    ctx.setStrokeColor(strokeColor)
    ctx.setFillColor(strokeColor)
    ctx.setLineWidth(44)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    let leftX: CGFloat = 356
    let rightX: CGFloat = 668
    let topY: CGFloat = 690
    let bottomY: CGFloat = 334
    let nodeRadius: CGFloat = 58

    // Left vertical trunk (between top node and bottom node)
    ctx.move(to: CGPoint(x: leftX, y: topY - nodeRadius))
    ctx.addLine(to: CGPoint(x: leftX, y: bottomY + nodeRadius))
    ctx.strokePath()

    // Right branch curving from bottom-right node up toward top-right node
    let branchPath = CGMutablePath()
    branchPath.move(to: CGPoint(x: rightX, y: bottomY + nodeRadius))
    branchPath.addLine(to: CGPoint(x: rightX, y: 545))
    branchPath.addCurve(
        to: CGPoint(x: leftX + 128, y: topY),
        control1: CGPoint(x: rightX, y: 655),
        control2: CGPoint(x: rightX - 72, y: topY)
    )
    ctx.addPath(branchPath)
    ctx.strokePath()

    // Arrowhead pointing left toward top-left node
    let arrowTip = CGPoint(x: leftX + 106, y: topY)
    ctx.move(to: CGPoint(x: arrowTip.x + 62, y: arrowTip.y + 56))
    ctx.addLine(to: arrowTip)
    ctx.addLine(to: CGPoint(x: arrowTip.x + 62, y: arrowTip.y - 56))
    ctx.strokePath()

    // Three PR nodes (hollow white rings with dark fill so lines don't bleed through)
    let nodeCenters = [
        CGPoint(x: leftX, y: topY),
        CGPoint(x: leftX, y: bottomY),
        CGPoint(x: rightX, y: bottomY)
    ]
    for center in nodeCenters {
        let circleRect = CGRect(
            x: center.x - nodeRadius,
            y: center.y - nodeRadius,
            width: nodeRadius * 2,
            height: nodeRadius * 2
        )
        ctx.setFillColor(NSColor(calibratedRed: 0.08, green: 0.14, blue: 0.27, alpha: 1.0).cgColor)
        ctx.fillEllipse(in: circleRect)
        ctx.setStrokeColor(strokeColor)
        ctx.setLineWidth(40)
        ctx.strokeEllipse(in: circleRect)
    }
    ctx.restoreGState()

    // 7. Vibrant coral-orange notification alert dot at top-right (radar beacon)
    ctx.saveGState()
    let dotCenter = radarCenter
    let dotRadius: CGFloat = 68

    // Outer warm glow
    let dotGlowColors = [
        NSColor(calibratedRed: 0.98, green: 0.45, blue: 0.09, alpha: 0.55).cgColor,
        NSColor(calibratedRed: 0.98, green: 0.45, blue: 0.09, alpha: 0.0).cgColor
    ] as CFArray
    if let dotGlow = CGGradient(colorsSpace: colorSpace, colors: dotGlowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            dotGlow,
            startCenter: dotCenter,
            startRadius: dotRadius * 0.4,
            endCenter: dotCenter,
            endRadius: dotRadius * 2.3,
            options: []
        )
    }

    // Main coral-orange sphere with subtle gradient
    let dotRect = CGRect(
        x: dotCenter.x - dotRadius,
        y: dotCenter.y - dotRadius,
        width: dotRadius * 2,
        height: dotRadius * 2
    )
    ctx.saveGState()
    ctx.addEllipse(in: dotRect)
    ctx.clip()
    let dotColors = [
        NSColor(calibratedRed: 0.92, green: 0.25, blue: 0.15, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.99, green: 0.52, blue: 0.12, alpha: 1.0).cgColor
    ] as CFArray
    if let dotGrad = CGGradient(colorsSpace: colorSpace, colors: dotColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            dotGrad,
            start: CGPoint(x: dotCenter.x, y: dotRect.minY),
            end: CGPoint(x: dotCenter.x, y: dotRect.maxY),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp white inner beacon core
    let innerCoreRadius: CGFloat = 22
    let innerCoreRect = CGRect(
        x: dotCenter.x - innerCoreRadius,
        y: dotCenter.y - innerCoreRadius,
        width: innerCoreRadius * 2,
        height: innerCoreRadius * 2
    )
    ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.92).cgColor)
    ctx.fillEllipse(in: innerCoreRect)
    ctx.restoreGState()

    // 8. Subtle top glass specular highlight & inner rim border
    let rimPath = NSBezierPath(roundedRect: iconRect.insetBy(dx: 2, dy: 2), xRadius: cornerRadius - 2, yRadius: cornerRadius - 2)
    NSColor(calibratedWhite: 1.0, alpha: 0.14).setStroke()
    rimPath.lineWidth = 4
    rimPath.stroke()

    ctx.restoreGState()

    image.unlockFocus()
    return image
}

func savePNG(_ image: NSImage, to path: String) throws {
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:])
    else {
        throw NSError(domain: "IconGen", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try png.write(to: URL(fileURLWithPath: path))
}

let fm = FileManager.default
let resourcesDir = "Resources"
let iconsetDir = "\(resourcesDir)/AppIcon.iconset"
let masterPNG = "\(resourcesDir)/AppIcon.png"
let icnsOutput = "\(resourcesDir)/AppIcon.icns"

try fm.createDirectory(atPath: iconsetDir, withIntermediateDirectories: true)

let masterImage = drawAppIcon(size: 1024)
try savePNG(masterImage, to: masterPNG)

let iconSizes: [(String, CGFloat)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in iconSizes {
    let resized = drawAppIcon(size: px)
    try savePNG(resized, to: "\(iconsetDir)/\(filename)")
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir, "-o", icnsOutput]
try process.run()
process.waitUntilExit()

guard process.terminationStatus == 0 else {
    fputs("iconutil failed with status \(process.terminationStatus)\n", stderr)
    exit(1)
}

try? fm.removeItem(atPath: iconsetDir)
print("Generated \(masterPNG) and \(icnsOutput)")
