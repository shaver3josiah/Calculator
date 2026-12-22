import UIKit
import ImageIO
import Vision
import BloomCore

/// Her whiteboard pictures on disk, one JPEG each beside the app's other data.
/// They never touch her camera roll, and they're covered by her phone backup.
enum BoardFiles {
    // Tuned for marker on a whiteboard: 2000px keeps small handwriting readable
    // when she zooms, at a few hundred KB instead of the camera's several MB.
    static let maxEdge: CGFloat = 2000
    static let quality: CGFloat = 0.6

    private static let directory = URL.applicationSupportDirectory
        .appending(path: "Bloom/Whiteboards", directoryHint: .isDirectory)

    static func url(_ id: UUID) -> URL { directory.appending(path: "\(id.uuidString).jpg") }

    static func save(_ image: UIImage, id: UUID) throws {
        let px = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let shrink = min(1, maxEdge / max(px.width, px.height, 1))
        let size = CGSize(width: (px.width * shrink).rounded(), height: (px.height * shrink).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        // Drawing also bakes in the camera's rotation, so the file is upright.
        let data = UIGraphicsImageRenderer(size: size, format: format)
            .jpegData(withCompressionQuality: quality) { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url(id), options: .atomic)
    }

    // NSCache empties itself under memory pressure.
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 40
        return c
    }()

    static func load(_ id: UUID, maxPixel: Int) -> UIImage? {
        let key = "\(id.uuidString)-\(maxPixel)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let source = CGImageSourceCreateWithURL(url(id) as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = UIImage(cgImage: cg)
        cache.setObject(image, forKey: key)
        return image
    }

    /// Finds the writing on a picture. Runs on the phone; nothing is uploaded.
    static func read(_ id: UUID) async -> [BoardText] {
        await Task.detached(priority: .userInitiated) {
            guard let picture = load(id, maxPixel: Int(maxEdge))?.cgImage else { return [] }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.customWords = Calendar.current.weekdaySymbols + Calendar.current.shortWeekdaySymbols
            try? VNImageRequestHandler(cgImage: picture).perform([request])
            return (request.results ?? []).compactMap { found in
                // Vision counts up from the bottom; the app counts down from the top.
                let r = found.boundingBox
                return found.topCandidates(1).first.map {
                    BoardText($0.string, minX: r.minX, maxX: r.maxX, minY: 1 - r.maxY, maxY: 1 - r.minY)
                }
            }
        }.value
    }

    static func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: url(id))
    }

    static func bytes(_ ids: [UUID]) -> Int64 {
        ids.reduce(0) { sum, id in
            sum + Int64((try? url(id).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }
}
