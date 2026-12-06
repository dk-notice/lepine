// Turns a square render of the movement into the app icon's 1024 × 1024 master: the picture
// shrunk into an 824 × 824 rounded square of the app's background color, with a margin so the
// dial doesn't touch the edges, centered on a transparent canvas. That is
// Apple's macOS icon grid (since Big Sur: an 824-point body with corners of about 185 in a
// 1024 canvas), so macOS shows it as an icon of its own shape rather than shrinking it onto a
// gray tile, as macOS 26 does with icons that don't follow the grid.
//
//   swift scripts/make-icon.swift render.png icon.png
//
// Used by scripts/make-app.sh, which renders the picture and makes the .icns from the result.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
guard arguments.count == 3,
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: arguments[1]) as CFURL, nil),
      let picture = CGImageSourceCreateImageAtIndex(source, 0, nil),
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    print("usage: swift scripts/make-icon.swift render.png icon.png (render must be a readable image)")
    exit(1)
}

let body = CGRect(x: 100, y: 100, width: 824, height: 824)
context.addPath(CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil))
context.clip()
// The window's background, sRGB (30, 30, 32), so the margin matches the render's own.
context.setFillColor(CGColor(srgbRed: 30 / 255, green: 30 / 255, blue: 32 / 255, alpha: 1))
context.fill(body)
context.interpolationQuality = .high
context.draw(picture, in: body.insetBy(dx: 50, dy: 50))

guard let icon = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: arguments[2]) as CFURL,
                                                        UTType.png.identifier as CFString, 1, nil) else {
    print("can't write \(arguments[2])")
    exit(1)
}
CGImageDestinationAddImage(destination, icon, nil)
exit(CGImageDestinationFinalize(destination) ? 0 : 1)
