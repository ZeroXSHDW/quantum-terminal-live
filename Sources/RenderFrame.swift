import AppKit
import ImageIO

guard CommandLine.arguments.count >= 5 else {
    fputs("usage: RenderFrame input.png output.jpg width height [time]\n", stderr)
    exit(2)
}
let input = CommandLine.arguments[1]
let output = CommandLine.arguments[2]
guard let width = Int(CommandLine.arguments[3]),
      let height = Int(CommandLine.arguments[4]),
      width > 0, height > 0 else {
    fputs("invalid dimensions\n", stderr)
    exit(2)
}
let time: Double
if CommandLine.arguments.count > 5 {
    guard let parsed = Double(CommandLine.arguments[5]) else {
        fputs("invalid time: \(CommandLine.arguments[5])\n", stderr)
        exit(2)
    }
    time = parsed
} else {
    time = 15.0
}

let url = URL(fileURLWithPath: input) as CFURL
guard let source = CGImageSourceCreateWithURL(url, nil),
      let base = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    fputs("cannot load base image\n", stderr)
    exit(3)
}

let space = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(data: nil, width: width, height: height,
                          bitsPerComponent: 8, bytesPerRow: 0, space: space,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fputs("cannot create bitmap context\n", stderr)
    exit(4)
}
QuantumScene.render(ctx, size: CGSize(width: width, height: height),
                    time: time, base: base)
guard let image = ctx.makeImage() else {
    fputs("cannot render frame\n", stderr)
    exit(5)
}
let rep = NSBitmapImageRep(cgImage: image)
guard let data = rep.representation(using: .jpeg,
                                    properties: [.compressionFactor: 0.94]) else {
    fputs("unable to encode \(output)\n", stderr)
    exit(6)
}
do {
    try data.write(to: URL(fileURLWithPath: output))
} catch {
    fputs("unable to write \(output): \(error)\n", stderr)
    exit(7)
}
print("wrote \(output) at t=\(time)")
