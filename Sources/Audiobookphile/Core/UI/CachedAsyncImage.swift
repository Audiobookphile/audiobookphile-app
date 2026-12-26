import SwiftUI
import Observation

#if canImport(UIKit)
import UIKit
#endif

#if !SKIP
import ImageIO
#endif

/// Decode budgets (max pixel dimension) for cover surfaces. Bucketed keys let
/// the player keep crisp art while grid cells hold thumbnails, and keep the
/// memory cost of each entry proportional to where it is shown.
public enum CoverDecodeBudget {
    /// Mini-player thumbnails and other ~50pt artwork.
    public static let thumbnail: CGFloat = 240
    /// Bookshelf grid cells and continue-listening cards (~120-160pt at 3x).
    public static let grid: CGFloat = 480
    /// Large detail headers and full-width artwork at 3x.
    public static let standard: CGFloat = 800
    /// Full-screen player artwork (blurred backdrops use standard).
    public static let player: CGFloat = 1600
}

#if os(iOS)
/// Decode an image at display size instead of materializing the provider's
/// full-resolution bitmap — a scraped 2000px cover costs ~16MB decoded but
/// ~2.5MB at the standard budget, and the thumbnail decode path skips the
/// full-size pass entirely.
nonisolated func downsampledImage(data: Data, maxPixelSize: CGFloat) -> UIImage? {
    let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
    guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
        return nil
    }
    let thumbnailOptions = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
    ] as CFDictionary
    guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else {
        return nil
    }
    return UIImage(cgImage: cgImage)
}
#endif

/// Stable cache identity for a cover URL. Auth query params rotate whenever the
/// access token refreshes (`token`, `apikey`), so they must not split cache
/// entries between launches.
func canonicalCoverURLString(_ url: URL) -> String {
    guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let items = components.queryItems else {
        return url.absoluteString
    }
    components.queryItems = items.filter { $0.name != "token" && $0.name != "apikey" }
    return components.url?.absoluteString ?? url.absoluteString
}

/// Deterministic 64-bit FNV-1a hash — used for on-disk cache file names.
func coverCacheHash(_ string: String) -> String {
    var hash: UInt64 = 0xcbf29ce484222325
    for byte in string.utf8 {
        hash ^= UInt64(byte)
        hash = hash &* 0x100000001b3
    }
    return String(hash, radix: 16)
}

#if os(iOS)
/// Persists raw cover bytes across launches so a cold start can decode real
/// artwork from disk without waiting on the network (and while offline).
final class CoverDiskCache: @unchecked Sendable {
    static let shared = CoverDiskCache()

    private let directory: URL?
    private let fileManager = FileManager.default
    private let queue = DispatchQueue(label: "club.foodshare.audiobookphile.cover-disk-cache", qos: .utility)
    private let maxFiles = 400
    private let maxTotalBytes: Int64 = 200 * 1024 * 1024

    private init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        let dir = base?.appendingPathComponent("CoverImages", isDirectory: true)
        directory = dir
        if let dir {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    private func fileURL(for url: URL) -> URL? {
        guard let directory else { return nil }
        return directory.appendingPathComponent(coverCacheHash(canonicalCoverURLString(url)))
    }

    func data(for url: URL) -> Data? {
        guard let fileURL = fileURL(for: url) else { return nil }
        return try? Data(contentsOf: fileURL)
    }

    func store(_ data: Data, for url: URL) {
        queue.async { [self] in
            guard let fileURL = fileURL(for: url) else { return }
            try? data.write(to: fileURL, options: .atomic)
            pruneIfNeeded()
        }
    }

    private func pruneIfNeeded() {
        guard let directory,
              let files = try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]
              ) else { return }

        var entries: [(url: URL, modified: Date, size: Int64)] = []
        var totalBytes: Int64 = 0
        for url in files {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            let size = Int64(values?.fileSize ?? 0)
            totalBytes += size
            entries.append((url, values?.contentModificationDate ?? .distantPast, size))
        }

        guard entries.count > maxFiles || totalBytes > maxTotalBytes else { return }

        // Evict least-recently-written entries until both the entry-count and
        // byte budgets are back under their limits.
        entries.sort { $0.modified < $1.modified }
        var count = entries.count
        var bytes = totalBytes
        for entry in entries {
            guard count > maxFiles || bytes > maxTotalBytes else { break }
            try? fileManager.removeItem(at: entry.url)
            count -= 1
            bytes -= entry.size
        }
    }
}
#endif

/// A memory cache for UIImages to prevent flickering when scrolling `AsyncImage`.
@MainActor
class ImageMemoryCache {
    static let shared = ImageMemoryCache()

    #if os(iOS)
    private let cache = NSCache<NSURL, UIImage>()

    init() {
        cache.countLimit = 500 // Store up to 500 cover art images in RAM
        cache.totalCostLimit = 200 * 1024 * 1024 // 200 MB memory limit
    }

    private static func key(_ url: URL, maxPixelSize: CGFloat) -> NSURL {
        NSURL(string: "\(canonicalCoverURLString(url))#\(Int(maxPixelSize))") ?? (url as NSURL)
    }

    func get(url: URL, maxPixelSize: CGFloat) -> UIImage? {
        return cache.object(forKey: Self.key(url, maxPixelSize: maxPixelSize))
    }

    func set(image: UIImage, for url: URL, maxPixelSize: CGFloat) {
        // Cost in decoded bytes so totalCostLimit bounds actual memory, not
        // just the entry count.
        let cost = Int(
            image.size.width * image.scale * image.size.height * image.scale * 4
        )
        cache.setObject(
            image,
            forKey: Self.key(url, maxPixelSize: maxPixelSize),
            cost: cost,
        )
    }

    private static let decodeBudgets: [CGFloat] = [
        CoverDecodeBudget.player,
        CoverDecodeBudget.standard,
        CoverDecodeBudget.grid,
        CoverDecodeBudget.thumbnail,
    ]

    /// Any already-decoded bitmap for this URL, across decode budgets — lets
    /// color extraction reuse pixels instead of a second network fetch.
    func cachedImage(for url: URL) -> UIImage? {
        for budget in Self.decodeBudgets {
            if let image = get(url: url, maxPixelSize: budget) {
                return image
            }
        }
        return nil
    }
    #else
    // Stub for Skip Android compilation if needed. Skip handles standard NSCache mostly but image mapping might differ.
    func get(url: URL, maxPixelSize: CGFloat) -> Image? { return nil }
    func set(image: Any, for url: URL, maxPixelSize: CGFloat) {}
    func cachedImage(for url: URL) -> Any? { return nil }
    #endif
}

@Observable
@MainActor
class CachedImageLoader {
    var image: Image?
    var isLoading = false

    @ObservationIgnored private var loadGeneration = 0

    /// Loads `url`, or resets to empty when `url` becomes nil. Each call owns
    /// a generation token so a superseded task (SwiftUI cancels `.task(id:)`
    /// when the cover changes, but an in-flight URLSession callback can still
    /// resume once) can never overwrite the newer cover or its loading state.
    func load(url: URL?, maxPixelSize: CGFloat = CoverDecodeBudget.standard) async {
        loadGeneration &+= 1
        let generation = loadGeneration
        defer {
            if generation == loadGeneration {
                isLoading = false
            }
        }

        #if os(iOS)
        guard let url else {
            image = nil
            return
        }

        if let cached = ImageMemoryCache.shared.get(url: url, maxPixelSize: maxPixelSize) {
            image = Image(uiImage: cached)
            return
        }

        self.image = nil
        isLoading = true

        // Disk tier: decode a cover saved on a previous launch off the main
        // actor so cold-start cards paint real artwork without a fetch.
        let diskImage: UIImage? = await Task.detached(priority: .userInitiated) {
            guard let data = CoverDiskCache.shared.data(for: url) else { return nil }
            return downsampledImage(data: data, maxPixelSize: maxPixelSize) ?? UIImage(data: data)
        }.value
        guard !Task.isCancelled, generation == loadGeneration else { return }
        if let diskImage {
            ImageMemoryCache.shared.set(image: diskImage, for: url, maxPixelSize: maxPixelSize)
            self.image = Image(uiImage: diskImage)
            return
        }

        let maxRetries = 6
        var currentAttempt = 0

        while currentAttempt <= maxRetries {
            guard !Task.isCancelled, generation == loadGeneration else { return }
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard !Task.isCancelled, generation == loadGeneration else { return }

                if let httpResponse = response as? HTTPURLResponse,
                   httpResponse.statusCode == 200 {
                    // Persist the raw bytes so the next cold start paints from
                    // disk; storing is fire-and-forget and never blocks paint.
                    CoverDiskCache.shared.store(data, for: url)
                    // Decode off the main actor — ImageIO thumbnailing of a
                    // multi-megapixel JPEG is real work and belongs off-frame.
                    let uiImage = await Task.detached(priority: .utility) {
                        downsampledImage(data: data, maxPixelSize: maxPixelSize) ??
                            UIImage(data: data)
                    }.value
                    guard !Task.isCancelled, generation == loadGeneration else { return }
                    if let uiImage {
                        ImageMemoryCache.shared.set(
                            image: uiImage,
                            for: url,
                            maxPixelSize: maxPixelSize,
                        )
                        self.image = Image(uiImage: uiImage)
                    }
                    return
                } else if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 404 {
                    // Not found, permanently missing for now. Do not retry.
                    return
                } else {
                    // 429 or a non-200 response: retry so backend scraping can finish.
                    throw URLError(.badServerResponse)
                }
            } catch {
                if error is CancellationError || Task.isCancelled || (error as? URLError)?.code == .cancelled {
                    return
                }
                currentAttempt += 1
                guard currentAttempt <= maxRetries else { return }
                let backoff = pow(2.0, Double(currentAttempt)) // 2s, 4s, 8s, 16s, 32s, 64s
                do {
                    try await Task.sleep(nanoseconds: UInt64(backoff * 1_000_000_000))
                } catch {
                    return
                }
            }
        }
        #else
        _ = url
        _ = maxPixelSize
        #endif
    }
}

public struct CachedAsyncImage<Content: View, Placeholder: View>: View {
    let url: URL?
    let maxPixelSize: CGFloat
    let content: (Image) -> Content
    let placeholder: () -> Placeholder

    @State var loader = CachedImageLoader()

    public init(
        url: URL?,
        maxPixelSize: CGFloat = CoverDecodeBudget.standard,
        @ViewBuilder content: @escaping (Image) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.url = url
        self.maxPixelSize = maxPixelSize
        self.content = content
        self.placeholder = placeholder
    }

    public var body: some View {
        #if os(iOS)
        ZStack {
            if let image = loader.image {
                content(image)
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            await loader.load(url: url, maxPixelSize: maxPixelSize)
        }
        #else
        // Fallback for Skip compilation
        if let url = url {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    content(image)
                } else if phase.error != nil {
                    placeholder()
                } else {
                    placeholder()
                }
            }
        } else {
            placeholder()
        }
        #endif
    }
}
