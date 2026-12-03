import AppKit
import RDPKit

/// Makes Mac cursors from the shapes the remote computer sends.
@MainActor
enum CursorFactory {
    /// A cursor that shows nothing, for when the remote computer hides its own.
    static let hidden: NSCursor = {
        let image = NSImage(size: NSSize(width: 1, height: 1), flipped: false) { _ in true }
        return NSCursor(image: image, hotSpot: .zero)
    }()

    /// The cursor to show over the desktop, or nil for the system's arrow.
    /// `pointsPerPixel` is how large one remote pixel is drawn, so the cursor
    /// is scaled with the desktop it points at.
    static func cursor(for cursor: RDPCursor, pointsPerPixel: CGFloat) -> NSCursor? {
        switch cursor {
        case .systemDefault:
            return nil
        case .hidden:
            return hidden
        case .image(let shape):
            guard let image = image(from: shape) else { return nil }
            let scale = pointsPerPixel > 0 ? pointsPerPixel : 1
            let size = NSSize(width: CGFloat(shape.width) * scale, height: CGFloat(shape.height) * scale)
            let hotSpot = NSPoint(x: CGFloat(shape.hotspotX) * scale, y: CGFloat(shape.hotspotY) * scale)
            return NSCursor(image: NSImage(cgImage: image, size: size), hotSpot: hotSpot)
        }
    }

    /// The shape as an image. Nil when there are too few pixels for its size.
    static func image(from shape: RDPCursorImage) -> CGImage? {
        BGRAImage.make(pixels: shape.pixels, width: shape.width, height: shape.height, hasAlpha: true)
    }
}
