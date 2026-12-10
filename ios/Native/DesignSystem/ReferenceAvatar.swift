import SwiftUI
import UIKit

struct ReferenceAvatar: Equatable, Hashable {
    let seed: UInt32
    let palette: Int32
}

@MainActor
enum ReferenceAvatarImages {
    private static let queue = DispatchQueue(label: "app.stremioorigin.profile-art", qos: .userInitiated)
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 10 * 1024 * 1024
        return cache
    }()
    private static var requests: [String: [(UIImage?) -> Void]] = [:]

    static func load(_ avatar: ReferenceAvatar, large: Bool = false, completion: @escaping (UIImage?) -> Void) {
        let seed = avatar.seed % 16
        let key = "\(seed)/\(avatar.palette)/\(large)"
        if let image = cache.object(forKey: key as NSString) { completion(image); return }
        if requests[key] != nil { requests[key]?.append(completion); return }
        requests[key] = [completion]

        let pixels: Int32 = large ? 320 : 108
        queue.async {
            let artwork = sb_profile_image_create(seed, avatar.palette, pixels, large ? 2 : 0)
            DispatchQueue.main.async {
                let image = artwork.map { UIImage(cgImage: $0, scale: large ? 2 : 3, orientation: .up).withRenderingMode(.alwaysOriginal) }
                if let image {
                    cache.setObject(image, forKey: key as NSString, cost: Int(pixels * pixels * 4))
                }
                let callbacks = requests.removeValue(forKey: key) ?? []
                callbacks.forEach { $0(image) }
            }
        }
    }
}

@MainActor
final class ReferenceAvatarCell: UITableViewCell {
    static let identifier = "Profile portrait"
    private var request: UUID?

    override func prepareForReuse() {
        super.prepareForReuse()
        request = nil
    }

    func show(_ avatar: ReferenceAvatar, size: CGFloat, padding: CGFloat, content: UIListContentConfiguration) {
        let request = UUID()
        self.request = request
        ReferenceAvatarImages.load(avatar) { [weak self] image in
            guard let self, self.request == request, let mask = image?.cgImage else { return }
            var artwork = content
            artwork.image = UIImage(cgImage: mask, scale: CGFloat(mask.width) / size, orientation: .up)
                .withRenderingMode(.alwaysOriginal)
            artwork.imageProperties.reservedLayoutSize = CGSize(width: size, height: size)
            artwork.imageToTextPadding = padding
            self.contentConfiguration = artwork
        }
    }
}

@MainActor
struct ReferenceProfileFace: View {
    let avatar: ReferenceAvatar
    let size: CGFloat
    var selected = false
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Circle().fill(Color(uiColor: NativeStyle.color(sb_profiles_palette(avatar.palette))))
            if let image { Image(uiImage: image).resizable().scaledToFit() }
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2.5).padding(-2.5))
        .task(id: avatar) {
            image = nil
            let next: UIImage? = await withCheckedContinuation { continuation in
                ReferenceAvatarImages.load(avatar, large: size >= 80) { continuation.resume(returning: $0) }
            }
            if !Task.isCancelled { image = next }
        }
        .accessibilityHidden(true)
    }
}
