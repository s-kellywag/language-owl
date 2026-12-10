import Foundation
import UIKit

/// Images attached to a note: the limit, the encoding and where they live in the data repository.
enum CaptureImages {
    static let maxCount = 10
    /// Longest side after downscaling. Enough to read a menu, a sign or a whiteboard; the checker allows the same.
    static let maxSide: CGFloat = 1600
    /// Target size per image. The checker refuses anything over 2 MB.
    static let maxBytes = 1_200_000
    static let captionLimit = 200

    /// Repository path for the n-th (1-based) image of a note, in the folder of the note's day.
    static func path(day: String, captureId: String, index: Int) -> String {
        "answers/images/\(day)/\(captureId)-\(index).jpg"
    }

    /// Decodes any image the system can read (HEIC, PNG, JPEG), draws it upright at most `maxSide` on its longest
    /// side, and re-encodes it as JPEG, lowering the quality until it fits `maxBytes`. Redrawing drops the photo's
    /// metadata (location, camera), so none of it reaches the repository. Nil if the data is not an image.
    static func encode(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return encode(image)
    }

    static func encode(_ image: UIImage) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: max(1, (size.width * scale).rounded(.down)), height: max(1, (size.height * scale).rounded(.down)))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let drawn = UIGraphicsImageRenderer(size: target, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        var best: Data?
        for q in [0.75, 0.6, 0.45, 0.3] as [CGFloat] {
            guard let d = drawn.jpegData(compressionQuality: q) else { return nil }
            best = d
            if d.count <= maxBytes { break }
        }
        return best
    }

    /// Trims a caption to the schema's limit; empty becomes nil.
    static func cleanCaption(_ s: String?) -> String? {
        let t = String((s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(captionLimit))
        return t.isEmpty ? nil : t
    }
}

/// An image picked in the note sheet, already encoded, waiting for Save.
struct PendingImage: Identifiable, Equatable {
    let id = UUID()
    var jpeg: Data
    var caption = ""
}
