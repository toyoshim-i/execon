import Cocoa

let args = CommandLine.arguments
let inPath = args[1]
let outPath = args[2]

guard let image = NSImage(contentsOfFile: inPath),
      var cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fatalError("Load err")
}

let width = cgImage.width
let height = cgImage.height
guard let provider = cgImage.dataProvider, let data = provider.data, let ptr = CFDataGetBytePtr(data) else {
    fatalError("Data err")
}

let bpr = cgImage.bytesPerRow
let bpp = cgImage.bitsPerPixel / 8

var minX = width, maxX = 0, minY = height, maxY = 0
let hasAlpha = (cgImage.alphaInfo == .first || cgImage.alphaInfo == .last || cgImage.alphaInfo == .premultipliedFirst || cgImage.alphaInfo == .premultipliedLast)

for y in 0..<height {
    for x in 0..<width {
        let off = y * bpr + x * bpp
        let r, g, b, a: UInt8
        
        if bpp == 4 {
            if hasAlpha {
                if cgImage.bitmapInfo.contains(.byteOrder32Little) {
                    b = ptr[off]; g = ptr[off+1]; r = ptr[off+2]; a = ptr[off+3]
                } else {
                    r = ptr[off]; g = ptr[off+1]; b = ptr[off+2]; a = ptr[off+3]
                }
            } else {
                r = ptr[off]; g = ptr[off+1]; b = ptr[off+2]; a = 255
            }
        } else {
            r = ptr[off]; g = ptr[off+1]; b = ptr[off+2]; a = 255
        }

        // If not pure white or transparent
        if a > 10 && (r < 245 || g < 245 || b < 245) {
            if x < minX { minX = x }
            if x > maxX { maxX = x }
            if y < minY { minY = y }
            if y > maxY { maxY = y }
        }
    }
}

if minX > maxX { minX = 0; maxX = width; minY = 0; maxY = height }

let pad = 0
minX = max(0, minX - pad)
maxX = min(width, maxX + pad)
minY = max(0, minY - pad)
maxY = min(height, maxY + pad)

let cropRect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
guard let cropped = cgImage.cropping(to: cropRect) else { fatalError("Crop err") }

let size = max(cropped.width, cropped.height)
let squarePad = 0
let finalSize = size + squarePad * 2

let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let context = CGContext(data: nil, width: finalSize, height: finalSize, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError("Ctx err") }

// Fill white
context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
context.fill(CGRect(x: 0, y: 0, width: finalSize, height: finalSize))

let dx = (finalSize - cropped.width) / 2
let dy = (finalSize - cropped.height) / 2
context.draw(cropped, in: CGRect(x: dx, y: dy, width: cropped.width, height: cropped.height))

guard let resultCG = context.makeImage() else { fatalError("Result err") }
let rep = NSBitmapImageRep(cgImage: resultCG)
if let pngData = rep.representation(using: .png, properties: [:]) {
    try! pngData.write(to: URL(fileURLWithPath: outPath))
    print("Done")
}
