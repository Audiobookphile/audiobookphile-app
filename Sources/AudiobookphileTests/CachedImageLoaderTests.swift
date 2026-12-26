#if !SKIP && os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import Audiobookphile

@MainActor
@Suite("Cached image loader")
struct CachedImageLoaderTests {

    private func makeImage() -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2))
        return renderer.image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }
    }

    @Test func memoryCacheHitClearsPreviousLoadingFlag() async {
        let url = URL(string: "https://example.test/cover-memory-hit.jpg")!
        ImageMemoryCache.shared.set(
            image: makeImage(),
            for: url,
            maxPixelSize: CoverDecodeBudget.thumbnail
        )

        let loader = CachedImageLoader()
        loader.isLoading = true
        await loader.load(url: url, maxPixelSize: CoverDecodeBudget.thumbnail)

        #expect(loader.image != nil)
        #expect(!loader.isLoading)
    }

    @Test func nilURLResetsImageAndLoadingState() async {
        let loader = CachedImageLoader()
        loader.image = Image(uiImage: makeImage())
        loader.isLoading = true
        await loader.load(url: nil, maxPixelSize: CoverDecodeBudget.thumbnail)

        #expect(loader.image == nil)
        #expect(!loader.isLoading)
    }
}
#endif
