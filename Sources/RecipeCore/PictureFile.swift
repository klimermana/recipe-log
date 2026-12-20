import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Turns an image file into the small picture stored in a recipe: at most `side` pixels, JPEG for
/// photos and PNG for art with transparency, so drawings keep working on the dark page.
/// SVG and PDF are rasterized through AppKit: ImageIO cannot read SVG, and it renders PDF onto opaque
/// white at its own size.
public enum PictureFile {
    public static func thumbnail(_ url: URL, side: CGFloat = 320) -> Data? {
        let type = UTType(filenameExtension: url.pathExtension)
        let isVector = type.map { $0.conforms(to: .svg) || $0.conforms(to: .pdf) } ?? false
        let image = isVector ? vector(url, side: side) : raster(url, side: side) ?? vector(url, side: side)
        guard let image else { return nil }
        let rep = NSBitmapImageRep(cgImage: image)
        if hasTransparency(image) { return rep.representation(using: .png, properties: [:]) }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }

    private static func raster(_ url: URL, side: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0
        else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(
            source, 0,
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: side,
            ] as CFDictionary)
    }

    private static func vector(_ url: URL, side: CGFloat) -> CGImage? {
        guard let image = NSImage(contentsOf: url), image.size.width > 0, image.size.height > 0 else {
            return nil
        }
        let scale = side / max(image.size.width, image.size.height)
        let width = max(1, Int((image.size.width * scale).rounded()))
        let height = max(1, Int((image.size.height * scale).rounded()))
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }

    /// True when any pixel is not fully opaque; an alpha channel alone is not enough, since many
    /// opaque photos carry one.
    private static func hasTransparency(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: break
        }
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard
            let context = CGContext(
                data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return true }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return stride(from: 3, to: pixels.count, by: 4).contains { pixels[$0] < 255 }
    }
}
