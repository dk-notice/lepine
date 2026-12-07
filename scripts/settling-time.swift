// How fast the window's picture settles (step 11b): compares each frame of a control-channel
// `record` with a clean `still` of the same view, and finds the first frame from which every
// frame stays within a set distance of it.
//
//   swift scripts/settling-time.swift <recording folder> <still.png> [levels]
//
// Distance: the mean difference per color channel, in 8-bit sRGB levels (0 to 255), as
// LiveRayTracingTests measures it. `levels` is the limit, 4 if not given. Prints each frame's
// distance, then "settled at frame N" (frames counted from 0, the first frame recorded) or "not
// settled"; exits 1 if it can't compare or never settles.
//
// A recording to compare, over the control channel (`docs/features/control-channel.md`):
//   set speed stopped; camera yaw 2; still 256 /tmp/s/still.png; camera yaw 2.3; camera yaw 2;
//   record 60 /tmp/s/frames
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

/// Mean difference per color channel, in levels.
func distance(_ a: [UInt8], _ b: [UInt8]) -> Double {
    var sum = 0
    for k in stride(from: 0, to: a.count, by: 4) {
        for c in 0..<3 { sum += abs(Int(a[k + c]) - Int(b[k + c])) }
    }
    return Double(sum) / Double(a.count / 4 * 3)
}

let arguments = CommandLine.arguments
guard (3...4).contains(arguments.count), let still = pixels(arguments[2]),
      let limit = arguments.count == 4 ? Double(arguments[3]) : 4 else {
    print("usage: swift scripts/settling-time.swift <recording folder> <still.png> [levels]")
    exit(1)
}
let names = ((try? FileManager.default.contentsOfDirectory(atPath: arguments[1])) ?? [])
    .filter { $0.hasPrefix("frame-") && $0.hasSuffix(".png") }.sorted()
guard !names.isEmpty else {
    print("no frame-NNN.png in \(arguments[1])")
    exit(1)
}
var distances: [Double] = []
for name in names {
    guard let frame = pixels(arguments[1] + "/" + name), frame.width == still.width, frame.height == still.height else {
        print("can't compare \(name) (unreadable, or not the still's size)")
        exit(1)
    }
    distances.append(distance(frame.bytes, still.bytes))
    print(name + String(format: " %.2f", distances.last!))
}
// The first frame from which none is over the limit.
let settled = distances.indices.first { i in distances[i...].allSatisfy { $0 <= limit } }
if let settled {
    print(String(format: "settled at frame %d (within %.1f levels; last %.2f)", settled, limit, distances.last!))
} else {
    print(String(format: "not settled (limit %.1f levels; last %.2f)", limit, distances.last!))
    exit(1)
}
