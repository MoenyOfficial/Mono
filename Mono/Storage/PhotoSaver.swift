import Foundation
import Photos

enum PhotoSaverError: Error { case denied }

enum PhotoSaver {
    private static func ensureAccess() async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw PhotoSaverError.denied }
    }

    /// The untouched capture, with the ProRAW DNG attached as the alternate resource when present.
    static func saveOriginal(_ data: Data, rawURL: URL?) async throws {
        try await ensureAccess()
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: data, options: nil)
            if let rawURL {
                let options = PHAssetResourceCreationOptions()
                options.shouldMoveFile = true
                request.addResource(with: .alternatePhoto, fileURL: rawURL, options: options)
            }
        }
    }

    static func saveNew(_ data: Data, uti: String) async throws {
        try await ensureAccess()
        try await PHPhotoLibrary.shared().performChanges {
            let options = PHAssetResourceCreationOptions()
            options.uniformTypeIdentifier = uti
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: options)
        }
    }
}
