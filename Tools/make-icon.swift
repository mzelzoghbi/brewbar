// Draws the app icon at every size macOS asks for. Run from the repository: swift Tools/make-icon.swift
import AppKit

let folder = URL(filePath: "Brewbar/Resources/Assets.xcassets/AppIcon.appiconset")
let art = NSImage(contentsOf: URL(filePath: "Tools/app-icon.svg"))!
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let side = points * scale, name = "icon-\(side).png"
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        art.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let info: [String: Any] = ["author": "xcode", "version": 1]
let options: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys]
try JSONSerialization.data(withJSONObject: ["images": images, "info": info], options: options).write(to: folder.appending(path: "Contents.json"))
try JSONSerialization.data(withJSONObject: ["info": info], options: options).write(to: folder.deletingLastPathComponent().appending(path: "Contents.json"))
