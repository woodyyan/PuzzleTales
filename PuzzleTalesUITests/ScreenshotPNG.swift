import Foundation
import UIKit

/// Orientation normalization for true native screenshot pixels. Never resize
/// an incompatible display or generate a screenshot from a mockup.
@MainActor
enum ScreenshotPNG {
    /// PNG IHDR contains the actual encoded pixel width and height.
    static func size(_ data: Data) -> String? {
        let bytes = Array(data.prefix(24))
        guard bytes.count == 24,
              Array(bytes.prefix(8)) == [137, 80, 78, 71, 13, 10, 26, 10],
              Array(bytes[12..<16]) == [73, 72, 68, 82] else { return nil }
        func read(_ start: Int) -> UInt32 {
            bytes[start..<(start + 4)].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        }
        return "\(read(16))x\(read(20))"
    }

    static func matches(_ data: Data, allowedSizes: Set<String>) -> Bool {
        guard let size = size(data) else { return false }
        return allowedSizes.contains(size)
    }

    static func transposedMatches(_ data: Data, allowedSizes: Set<String>) -> Bool {
        guard let size = size(data) else { return false }
        let parts = size.split(separator: "x")
        guard parts.count == 2 else { return false }
        return allowedSizes.contains("\(parts[1])x\(parts[0])")
    }

    /// Device orientation is physical, not UIInterfaceOrientation (which
    /// reverses the landscape names). A device with its bottom on the right
    /// needs a counterclockwise quarter-turn of portrait-ordered pixels.
    static func landscapeCorrection(for orientation: UIDeviceOrientation) -> UIImage.Orientation? {
        switch orientation {
        case .landscapeLeft: return .left
        case .landscapeRight: return .right
        default: return nil
        }
    }

    /// Apply a specified EXIF/UIImage orientation at exactly 1 pixel per unit.
    /// No interpolation by scaling and no cropping/padding of the source.
    static func uprightPNG(_ image: UIImage, orientation: UIImage.Orientation) -> Data? {
        guard let cg = image.cgImage else { return nil }
        let swap: Bool
        switch orientation {
        case .left, .right, .leftMirrored, .rightMirrored: swap = true
        default: swap = false
        }
        let measured = CGSize(width: CGFloat(swap ? cg.height : cg.width),
                              height: CGFloat(swap ? cg.width : cg.height))
        let drawable = UIImage(cgImage: cg, scale: 1, orientation: orientation)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: measured, format: format).pngData { _ in
            drawable.draw(in: CGRect(origin: .zero, size: measured))
        }
    }
}
