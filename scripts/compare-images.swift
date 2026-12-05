// Compares two PNGs the way ReferenceImageTests does: a pixel differs if any channel moves by more
// than 24 (of 255); the images match if at most 0.2% of pixels differ. Keep these numbers in step
// with ReferenceImageTests.channelTolerance and allowedChangedFraction.
//
//   swift scripts/compare-images.swift new.png stored.png
//
// Prints "matches" or "differs" with the count; exits 1 if they differ or can't be compared.
import CoreGraphics
import Foundation
import ImageIO

func pixels(_ path: String) -> (bytes: [UInt8], width: Int, height: Int)? {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                      bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return true
    }
    return drawn ? (bytes, image.width, image.height) : nil
}

let arguments = CommandLine.arguments
guard arguments.count == 3, let a = pixels(arguments[1]), let b = pixels(arguments[2]),
      a.width == b.width, a.height == b.height else {
    print("can't compare (missing file or different sizes)")
    exit(1)
}
var changed = 0
for k in stride(from: 0, to: a.bytes.count, by: 4) where (0..<3).contains(where: { abs(Int(a.bytes[k + $0]) - Int(b.bytes[k + $0])) > 24 }) {
    changed += 1
}
let fraction = Double(changed) / Double(a.width * a.height)
print("\(fraction <= 0.002 ? "matches" : "differs") (\(changed) pixels, \(String(format: "%.3f", fraction * 100))%)")
exit(fraction <= 0.002 ? 0 : 1)
