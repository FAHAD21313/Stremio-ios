import ImageIO
import UIKit

enum NativeStyle {
    static let page = UIColor(red: 12 / 255, green: 11 / 255, blue: 17 / 255, alpha: 1)
    static let surface = UIColor(red: 34 / 255, green: 31 / 255, blue: 45 / 255, alpha: 1)
    static let spacing: CGFloat = 10

    static func color(_ rgb: UInt32) -> UIColor {
        UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}

@MainActor
final class PosterArtwork {
    struct Result {
        let image: UIImage
        let isPoster: Bool
    }

    private final class Entry {
        let result: Result

        init(_ result: Result) { self.result = result }
    }

    private let cache = NSCache<NSString, Entry>()
    private let workers = OperationQueue()

    init() {
        workers.maxConcurrentOperationCount = 3
        workers.qualityOfService = .utility
        cache.totalCostLimit = 24 * 1024 * 1024
        cache.countLimit = 160
    }

    func clear() { cache.removeAllObjects() }
    func cancelPending() { workers.cancelAllOperations() }

    func request(poster: String, backdrop: String, pixels: Int, completion: @escaping @MainActor (Result?) -> Void) -> Operation? {
        if poster.isEmpty && backdrop.isEmpty {
            completion(nil)
            return nil
        }
        let key = "\(pixels)|\(poster)|\(backdrop)"
        if let cached = cache.object(forKey: key as NSString) {
            completion(cached.result)
            return nil
        }

        let operation = BlockOperation()
        operation.addExecutionBlock { [weak operation, weak self] in
            guard let operation = operation, !operation.isCancelled else { return }
            let result: Result? = autoreleasepool {
                if let image = Self.thumbnail(poster, pixels: pixels) {
                    return Result(image: image, isPoster: true)
                }
                guard !operation.isCancelled, backdrop != poster,
                      let image = Self.thumbnail(backdrop, pixels: min(pixels * 2, 960)) else { return nil }
                return Result(image: image, isPoster: false)
            }
            DispatchQueue.main.async { [weak self] in
                guard !operation.isCancelled, let self = self else { return }
                if let result = result, let bitmap = result.image.cgImage {
                    self.cache.setObject(Entry(result), forKey: key as NSString, cost: bitmap.bytesPerRow * bitmap.height)
                }
                completion(result)
            }
        }
        workers.addOperation(operation)
        return operation
    }

    private nonisolated static func thumbnail(_ url: String, pixels: Int) -> UIImage? {
        guard !url.isEmpty else { return nil }
        var length = 0
        var downloaded: Int32 = 0
        guard let bytes = sb_library_artwork(url, &length, &downloaded) else { return nil }
        let data = Data(bytesNoCopy: UnsafeMutableRawPointer(bytes), count: length, deallocator: .free)
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels
        ] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        if downloaded != 0 {
            withExtendedLifetime(data) { sb_library_artwork_cache(url, bytes, length) }
        }
        return UIImage(cgImage: image)
    }
}
