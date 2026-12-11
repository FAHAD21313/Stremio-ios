import ImageIO
import UIKit

enum NativeStyle {
    static let surface = UIColor(red: 34 / 255, green: 31 / 255, blue: 45 / 255, alpha: 1)

    static func color(_ rgb: UInt32) -> UIColor {
        UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}

@MainActor
final class PosterArtwork {
    struct Tones: Equatable {
        let top: UInt32
        let bottom: UInt32
    }

    struct Result {
        let image: UIImage
        let isPoster: Bool
        let tones: Tones?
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

    func request(poster: String, backdrop: String, pixels: Int, channelTones: Bool = false,
                 completion: @escaping @MainActor (Result?) -> Void) -> Operation? {
        if poster.isEmpty && backdrop.isEmpty {
            completion(nil)
            return nil
        }
        let key = "\(pixels)|\(channelTones)|\(poster)|\(backdrop)"
        if let cached = cache.object(forKey: key as NSString) {
            completion(cached.result)
            return nil
        }

        let operation = BlockOperation()
        operation.addExecutionBlock { [weak operation, weak self] in
            guard let operation = operation, !operation.isCancelled else { return }
            let result: Result? = autoreleasepool {
                if let image = Self.thumbnail(poster, pixels: pixels) {
                    return Result(image: image, isPoster: true, tones: channelTones ? Self.channelTones(image.cgImage) : nil)
                }
                guard !operation.isCancelled, backdrop != poster,
                      let image = Self.thumbnail(backdrop, pixels: min(pixels * 2, 960)) else { return nil }
                return Result(image: image, isPoster: false, tones: channelTones ? Self.channelTones(image.cgImage) : nil)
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

    private nonisolated static func channelTones(_ image: CGImage?) -> Tones? {
        guard let image, let color = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let side = 64
        var rgba = [UInt8](repeating: 0, count: side * side * 4)
        return rgba.withUnsafeMutableBufferPointer { bytes in
            let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            guard let context = CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: color, bitmapInfo: flags) else { return nil }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            for index in stride(from: 0, to: bytes.count, by: 4) {
                let alpha = Int(bytes[index + 3])
                if alpha >= 200 && alpha < 255 {
                    for component in index..<(index + 3) {
                        bytes[component] = UInt8(min(255, Int(bytes[component]) * 255 / alpha))
                    }
                }
            }
            var palette = Palette()
            palette_of(bytes.baseAddress, Int32(side), Int32(side), 1, 1, &palette)
            let vivid = palette.vibrant.ok != 0 ? palette.vibrant : palette.muted.ok != 0 ? palette.muted : palette.light
            let dark = palette.darkMuted.ok != 0 ? palette.darkMuted : palette.dark.ok != 0 ? palette.dark : vivid
            let top: UInt32 = vivid.ok == 0 ? 0x2a243e : hsl2rgb(vivid.h, min(vivid.s, 0.62), 0.30)
            let bottom: UInt32 = dark.ok == 0 ? 0x100e18 : hsl2rgb(dark.h, min(dark.s, 0.50), 0.11)
            return Tones(top: top, bottom: bottom)
        }
    }
}
