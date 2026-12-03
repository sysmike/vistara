import CoreGraphics
import Foundation

/// Images from the 32-bit BGRA pixels the remote computer sends: cursors,
/// program icons, and the desktop.
public enum BGRAImage {
    /// An image of `width` by `height` pixels, four bytes each, rows packed
    /// and top row first. Nil when there are fewer bytes than that. Without
    /// `hasAlpha`, the fourth byte is ignored and the image is opaque.
    public static func make(pixels: Data, width: Int, height: Int, hasAlpha: Bool) -> CGImage? {
        guard width > 0, height > 0, pixels.count >= width * height * 4,
            let provider = CGDataProvider(data: pixels as CFData),
            let space = CGColorSpace(name: CGColorSpace.sRGB)
        else { return nil }
        // BGRA in memory is ARGB read as little-endian words; alpha is straight.
        let alpha: CGImageAlphaInfo = hasAlpha ? .first : .noneSkipFirst
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}
