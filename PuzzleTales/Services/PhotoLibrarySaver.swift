import Foundation
import Photos
import UIKit
import UniformTypeIdentifiers

enum PhotoSaveError: LocalizedError, Equatable {
    case missingImage
    case imageEncodingFailed
    case permissionDenied
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingImage:
            return String(localized: "Puzzle image is unavailable.")
        case .imageEncodingFailed:
            return String(localized: "The puzzle image could not be converted for saving.")
        case .permissionDenied:
            return String(localized: "Allow photo access in Settings to save your finished puzzle.")
        case .writeFailed:
            return String(localized: "The photo could not be saved. Try again.")
        }
    }

    /// Whether the failure can only be fixed in the system Settings app.
    var needsSettings: Bool {
        if case .permissionDenied = self { return true }
        return false
    }
}

/// Writes a finished puzzle image to the photo library using add-only access
/// (no read permission is requested).
enum PhotoLibrarySaver {
    static func save(_ image: UIImage) async throws {
        try await ensureWriteAccess()
        guard let data = encodedData(from: image) else {
            throw PhotoSaveError.imageEncodingFailed
        }
        try await write(data)
    }

    /// Bundled artwork is WebP. Photos cannot write the `org.webmproject.webp`
    /// UTI, so hand it a freshly encoded PNG with an explicit type instead.
    /// Exposed for tests so the encoding step can be verified without Photos.
    static func encodedData(from image: UIImage) -> Data? {
        if let png = image.pngData() { return png }

        // Some decoded formats have no `cgImage`; redraw into a plain bitmap.
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = false
        let bounds = CGRect(origin: .zero, size: image.size)
        return UIGraphicsImageRenderer(size: image.size, format: format).pngData { _ in
            image.draw(in: bounds)
        }
    }

    private static func ensureWriteAccess() async throws {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited:
            return
        case .notDetermined:
            let status: PHAuthorizationStatus = await withCheckedContinuation { continuation in
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { continuation.resume(returning: $0) }
            }
            guard status == .authorized || status == .limited else {
                throw PhotoSaveError.permissionDenied
            }
        case .denied, .restricted:
            throw PhotoSaveError.permissionDenied
        @unknown default:
            throw PhotoSaveError.permissionDenied
        }
    }

    private static func write(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.uniformTypeIdentifier = UTType.png.identifier
                PHAssetCreationRequest.forAsset()
                    .addResource(with: .photo, data: data, options: options)
            } completionHandler: { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: PhotoSaveError.writeFailed(error?.localizedDescription ?? ""))
                }
            }
        }
    }
}
