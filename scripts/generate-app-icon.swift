#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Deterministic macOS AppIcon generator following `docs/BRAND.md`.
// Renders a 1024x1024 squircle master (obsidian anodized slate gradient,
// minimalist brushed remote silhouette, circular clickpad ring + recessed well,
// and subtle #38BDF8 wireless indicator dot) and emits all AppIcon.appiconset PNGs.

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconSetURL = root.appendingPathComponent("src/AppleTVRemoteApp/Resources/Assets.xcassets/AppIcon.appiconset")
let assetsURL = iconSetURL.deletingLastPathComponent()

try FileManager.default.createDirectory(at: iconSetURL, withIntermediateDirectories: true)

func renderIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS squircle inset (824/1024 optical frame)
    let inset = s * (100.0 / 1024.0)
    let frame = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = frame.width * 0.2237
    let squircle = CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Background obsidian slate gradient (#1D222B -> #0D0F14)
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let bgColors = [
        CGColor(red: 0.114, green: 0.133, blue: 0.169, alpha: 1.0),
        CGColor(red: 0.051, green: 0.059, blue: 0.078, alpha: 1.0)
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: frame.midX, y: frame.maxY),
        end: CGPoint(x: frame.midX, y: frame.minY),
        options: []
    )

    // Subtle specular inner rim
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.11))
    ctx.setLineWidth(max(1, s * 0.004))
    ctx.addPath(squircle)
    ctx.strokePath()
    ctx.restoreGState()

    // Minimalist brushed-metal remote silhouette centered inside squircle
    let remoteW = frame.width * 0.44
    let remoteH = frame.height * 0.78
    let remoteRect = CGRect(
        x: frame.midX - remoteW / 2,
        y: frame.midY - remoteH / 2,
        width: remoteW,
        height: remoteH
    )
    let remotePath = CGPath(roundedRect: remoteRect, cornerWidth: remoteW * 0.22, cornerHeight: remoteW * 0.22, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.032, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.55))
    let bodyColors = [
        CGColor(red: 0.205, green: 0.228, blue: 0.275, alpha: 1.0),
        CGColor(red: 0.118, green: 0.133, blue: 0.169, alpha: 1.0)
    ] as CFArray
    ctx.addPath(remotePath)
    ctx.clip()
    let bodyGrad = CGGradient(colorsSpace: colorSpace, colors: bodyColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(
        bodyGrad,
        start: CGPoint(x: remoteRect.midX, y: remoteRect.maxY),
        end: CGPoint(x: remoteRect.midX, y: remoteRect.minY),
        options: []
    )
    ctx.restoreGState()

    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
    ctx.setLineWidth(max(1, s * 0.005))
    ctx.addPath(remotePath)
    ctx.strokePath()

    // Circular clickpad outer ring
    let padSize = remoteW * 0.78
    let padCenter = CGPoint(x: remoteRect.midX, y: remoteRect.maxY - remoteW * 0.58)
    let padRect = CGRect(x: padCenter.x - padSize / 2, y: padCenter.y - padSize / 2, width: padSize, height: padSize)
    ctx.setFillColor(CGColor(red: 0.090, green: 0.102, blue: 0.133, alpha: 1.0))
    ctx.fillEllipse(in: padRect)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.26))
    ctx.setLineWidth(max(1, s * 0.007))
    ctx.strokeEllipse(in: padRect)

    // Recessed center select well
    let wellSize = padSize * 0.38
    let wellRect = CGRect(x: padCenter.x - wellSize / 2, y: padCenter.y - wellSize / 2, width: wellSize, height: wellSize)
    ctx.setFillColor(CGColor(red: 0.160, green: 0.180, blue: 0.225, alpha: 1.0))
    ctx.fillEllipse(in: wellRect)

    // Subtle 2x2 lower buttons + vertical volume capsule
    let btnSize = remoteW * 0.26
    let leftX = remoteRect.midX - remoteW * 0.20 - btnSize / 2
    let rightX = remoteRect.midX + remoteW * 0.20 - btnSize / 2
    let row1Y = remoteRect.minY + remoteH * 0.30
    let row2Y = remoteRect.minY + remoteH * 0.13

    ctx.setFillColor(CGColor(red: 0.085, green: 0.098, blue: 0.128, alpha: 1.0))
    ctx.fillEllipse(in: CGRect(x: leftX, y: row1Y, width: btnSize, height: btnSize))
    ctx.fillEllipse(in: CGRect(x: rightX, y: row1Y, width: btnSize, height: btnSize))
    ctx.fillEllipse(in: CGRect(x: leftX, y: row2Y, width: btnSize, height: btnSize))

    // Volume pill
    let pillRect = CGRect(x: rightX, y: row2Y, width: btnSize, height: (row1Y + btnSize - row2Y) * 0.56)
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: btnSize / 2, cornerHeight: btnSize / 2, transform: nil)
    ctx.addPath(pillPath)
    ctx.fillPath()

    // Luminescent #38BDF8 wireless status dot at top edge
    let dotSize = remoteW * 0.11
    let dotRect = CGRect(x: remoteRect.midX - dotSize / 2, y: remoteRect.maxY - remoteW * 0.16 - dotSize / 2, width: dotSize, height: dotSize)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: s * 0.022, color: CGColor(red: 0.220, green: 0.741, blue: 0.973, alpha: 0.95))
    ctx.setFillColor(CGColor(red: 0.220, green: 0.741, blue: 0.973, alpha: 1.0))
    ctx.fillEllipse(in: dotRect)
    ctx.restoreGState()

    let cgImage = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])!
}

let specs: [(filename: String, size: Int, scale: String, pt: String)] = [
    ("icon_16x16.png", 16, "1x", "16x16"),
    ("icon_16x16@2x.png", 32, "2x", "16x16"),
    ("icon_32x32.png", 32, "1x", "32x32"),
    ("icon_32x32@2x.png", 64, "2x", "32x32"),
    ("icon_128x128.png", 128, "1x", "128x128"),
    ("icon_128x128@2x.png", 256, "2x", "128x128"),
    ("icon_256x256.png", 256, "1x", "256x256"),
    ("icon_256x256@2x.png", 512, "2x", "256x256"),
    ("icon_512x512.png", 512, "1x", "512x512"),
    ("icon_512x512@2x.png", 1024, "2x", "512x512")
]

var imagesJSON: [[String: String]] = []
for spec in specs {
    let data = renderIcon(size: spec.size)
    try data.write(to: iconSetURL.appendingPathComponent(spec.filename))
    imagesJSON.append([
        "filename": spec.filename,
        "idiom": "mac",
        "scale": spec.scale,
        "size": spec.pt
    ])
}

let iconContents: [String: Any] = [
    "images": imagesJSON,
    "info": ["author": "xcode", "version": 1]
]
let rootContents: [String: Any] = [
    "info": ["author": "xcode", "version": 1]
]

let iconJSONData = try JSONSerialization.data(withJSONObject: iconContents, options: [.prettyPrinted, .sortedKeys])
try iconJSONData.write(to: iconSetURL.appendingPathComponent("Contents.json"))
let rootJSONData = try JSONSerialization.data(withJSONObject: rootContents, options: [.prettyPrinted, .sortedKeys])
try rootJSONData.write(to: assetsURL.appendingPathComponent("Contents.json"))
print("Generated AppIcon.appiconset with \(specs.count) PNG sizes.")
