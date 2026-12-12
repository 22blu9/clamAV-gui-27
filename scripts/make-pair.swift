// Fuses a light- and dark-appearance screenshot into ONE window image,
// split by a slanted "cleave" (Catppuccin-style header art).
// Usage:
//   swift scripts/make-pair.swift OUT LIGHT DARK [angleDeg] [centerFrac] [radius] [shadowW] [outScale] [borderPct] [backRRGGBB]
//   angleDeg    seam tilt from vertical         (default 5)
//   centerFrac  horizontal midpoint of seam     (default 0.50)
//   radius      outer corner rounding           (default 24 — swallows JPEG white chips)
//   shadowW     px of shading past seam         (default 0 = none)
//   outScale    output scale vs source pixels   (default 1.0 = lossless)
//   borderPct   matting border, % of width per side     (default 6)
//   backRRGGBB  opaque backdrop hex                     (default 0d1117, Mocha Base)
// The backdrop REPLACES transparency: identical rendering on any GitHub
// theme, corners never read as page-colored holes.
import AppKit
import ImageIO

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 3 else {
    print("usage: make-pair.swift OUT LIGHT DARK [angleDeg=5] [centerFrac=0.50] [radius=24] [shadowW=0] [outScale=1.0] [borderPct=6] [backRRGGBB=0d1117]")
    exit(EXIT_FAILURE)
}
let out       = args[0]
let num = { (i: Int, _ def: Double) -> Double in args.count > i ? Double(args[i]) ?? def : def }
let angleDeg   = num(3, 5)
let centerFrac = num(4, 0.50)
let radiusIn   = CGFloat(num(5, 24))
let shadowW    = CGFloat(num(6, 0))
let outScale   = CGFloat(num(7, 1.0))
let borderPct  = num(8, 6)
let backHexRaw = args.count > 9 ? args[9].lowercased() : "0d1117"
let backHex    = UInt32(backHexRaw, radix: 16) ?? 0x0D1117
let backR = CGFloat((backHex >> 16) & 0xFF) / 255
let backG = CGFloat((backHex >> 8)  & 0xFF) / 255
let backB = CGFloat( backHex        & 0xFF) / 255

func loadPixelImage(_ path: String, label: String) -> CGImage {
    guard FileManager.default.fileExists(atPath: path) else {
        print("make-pair: \(label) not found at '\(path)'")
        print("           ran from: \(FileManager.default.currentDirectoryPath)")
        exit(EXIT_FAILURE)
    }
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        print("make-pair: cannot decode '\(path)' as an image")
        exit(EXIT_FAILURE)
    }
    return cg
}

let lightCG = loadPixelImage(args[1], label: "light shot")
let darkCG  = loadPixelImage(args[2], label: "dark shot")

let W = CGFloat(lightCG.width)          // working space = light shot's pixel grid
let H = CGFloat(lightCG.height)

// --- Seam geometry (y grows upward; top edge is y == H) --------------------
var lean = CGFloat(tan(angleDeg * .pi / 180)) * H / 2
var topX    = W * CGFloat(centerFrac) + lean
var bottomX = W * CGFloat(centerFrac) - lean
if topX < 1 || bottomX < 1 || topX > W - 1 || bottomX > W - 1 {
    topX = min(max(topX, 1), W - 1)
    bottomX = min(max(bottomX, 1), W - 1)
    print("note: angle/cmid pushed the seam off-canvas; clamped.")
}
if bottomX > topX { swap(&topX, &bottomX); print("note: seam leaned the other way; sides swapped.") }

let lightPoly = CGMutablePath()
lightPoly.move(to: CGPoint(x: 0,     y: H))
lightPoly.addLine(to: CGPoint(x: topX, y: H))
lightPoly.addLine(to: CGPoint(x: bottomX, y: 0))
lightPoly.addLine(to: CGPoint(x: 0,     y: 0))
lightPoly.closeSubpath()

let darkPoly = CGMutablePath()
darkPoly.move(to: CGPoint(x: topX,    y: H))
darkPoly.addLine(to: CGPoint(x: W,    y: H))
darkPoly.addLine(to: CGPoint(x: W,    y: 0))
darkPoly.addLine(to: CGPoint(x: bottomX, y: 0))
darkPoly.closeSubpath()

// --- Render ------------------------------------------------------------------
let border = W * CGFloat(borderPct) / 100      // matte margin, per side
let cw = W + border * 2                        // padded working canvas
let ch = H + border * 2
let ow = max(1, Int(cw * outScale)), oh = max(1, Int(ch * outScale))

let ctx = CGContext(data: nil, width: ow, height: oh,
                    bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)
ctx.interpolationQuality = .high

// Opaque backdrop first — replaces transparency entirely.
ctx.scaleBy(x: outScale, y: outScale)
ctx.setFillColor(CGColor(red: backR, green: backG, blue: backB, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: cw, height: ch))
ctx.translateBy(x: border, y: border)

let frame = CGRect(x: 0, y: 0, width: W, height: H)
let outline = CGPath(roundedRect: frame, cornerWidth: radiusIn, cornerHeight: radiusIn, transform: nil)

ctx.saveGState()
ctx.addPath(outline)
ctx.clip()

// Base layer: dark everywhere…
ctx.saveGState()
ctx.addPath(darkPoly); ctx.clip()
ctx.draw(darkCG, in: frame)

// Optional shading band falling away from the seam (disabled at width 0).
if shadowW > 0 {
    let band = CGMutablePath()
    band.move(to: CGPoint(x: topX,      y: H))
    band.addLine(to: CGPoint(x: topX + shadowW, y: H))
    band.addLine(to: CGPoint(x: bottomX + shadowW, y: 0))
    band.addLine(to: CGPoint(x: bottomX, y: 0))
    band.closeSubpath()
    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                             colors: [CGColor(red: 0, green: 0, blue: 0, alpha: 0.22),
                                      CGColor(red: 0, green: 0, blue: 0, alpha: 0)] as CFArray,
                             locations: [0, 1]) {
        ctx.addPath(band); ctx.clip()
        ctx.drawLinearGradient(grad,
                               start: CGPoint(x: topX, y: H),
                               end:   CGPoint(x: topX + shadowW, y: H),
                               options: [])
    }
}
ctx.restoreGState()

// Foreground slice: light, only left of the cleave.
ctx.saveGState()
ctx.addPath(lightPoly); ctx.clip()
ctx.draw(lightCG, in: frame)
ctx.restoreGState()

ctx.restoreGState()   // rounded-corner clip ends

// Hairline separating window from the matte (subtle glassy rim).
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.12))
ctx.setLineWidth(1)
ctx.addPath(outline)
ctx.strokePath()

let finalCG = ctx.makeImage()!
let repOut = NSBitmapImageRep(cgImage: finalCG)
try repOut.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out): \(ow)x\(oh) px · matte #\(backHexRaw) · paste width=\(ow / 2) in the README")
print("tune:  swift scripts/make-pair.swift OUT L D 5 0.5 24 0 1.0 6 <RRGGBB>")
