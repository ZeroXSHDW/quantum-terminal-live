import AppKit
import CoreGraphics

guard CommandLine.arguments.count >= 4 else {
    fputs("usage: RenderArtwork out.jpg width height\n", stderr)
    exit(2)
}
let out = CommandLine.arguments[1]
guard let width = Int(CommandLine.arguments[2]),
      let height = Int(CommandLine.arguments[3]),
      width > 0, height > 0 else {
    fputs("invalid dimensions: \(CommandLine.arguments[2]) x \(CommandLine.arguments[3])\n", stderr)
    exit(2)
}
let image = QuantumArtwork.generateBase(width: width, height: height)
let rep = NSBitmapImageRep(cgImage: image)
let isPNG = out.lowercased().hasSuffix(".png")
guard let data = isPNG
    ? rep.representation(using: .png, properties: [:])
    : rep.representation(using: .jpeg, properties: [.compressionFactor: 0.90]) else {
    fputs("unable to encode \(out)\n", stderr)
    exit(3)
}
do {
    try data.write(to: URL(fileURLWithPath: out))
} catch {
    fputs("unable to write \(out): \(error)\n", stderr)
    exit(4)
}
print("wrote \(out)")
