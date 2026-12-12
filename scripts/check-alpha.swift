import Foundation
import ImageIO

let path = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/window-pair.png"
guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
      let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
    print("cannot read \(path)"); exit(1)
}
print("format alphaInfo:", img.alphaInfo == .none ? "OPAQUE" : "has alpha (\(img.alphaInfo.rawValue))")

// Normalize into RGBA8 and sample real pixels
let w = img.width, h = img.height
var buf = [UInt8](repeating: 0, count: w * h * 4)
let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8,
                    bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(img, in: CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h)))
func rgba(_ x: Int, _ y: Int) -> String {
    let i = (y * w + x) * 4
    return "(\(buf[i]),\(buf[i+1]),\(buf[i+2]),\(buf[i+3]))"
}
print("border corner        :", rgba(1, h - 2), " ← expect A=0")
print("border mid-top       :", rgba(w / 2, h - 2), "← expect A=0")
print("just inside left edge:", rgba(w / 10, h / 2), "← expect A=255")
