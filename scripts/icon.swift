// Draws mac/AppIcon.icns, the same buds and colour as the Android icon: swift scripts/icon.swift
import AppKit

func png(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    // Apple's icon grid: an 824 pt rounded square centred on 1024.
    NSColor(srgbRed: 0x0F / 255, green: 0x76 / 255, blue: 0x6E / 255, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).fill()
    // buds.xml's 24-unit grid, y down; the buds span y 4...20.25, so centre on 12.125.
    c.translateBy(x: 512, y: 512)
    c.scaleBy(x: 25, y: -25)
    c.translateBy(x: -12, y: -12.125)
    NSColor.white.setFill()
    for (head, stem) in [(2.5, 6.0), (13.5, 14.5)] {
        NSBezierPath(ovalIn: NSRect(x: head, y: 4, width: 8, height: 8)).fill()
        NSBezierPath(roundedRect: NSRect(x: stem, y: 8, width: 3.5, height: 12.25), xRadius: 1.75, yRadius: 1.75).fill()
    }
    return rep.representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try png(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
    try png(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
let p = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", "mac/AppIcon.icns"])
p.waitUntilExit()
try? FileManager.default.removeItem(at: set)
exit(p.terminationStatus)
