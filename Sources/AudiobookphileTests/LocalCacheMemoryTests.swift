#if !SKIP
import Testing
@testable import Audiobookphile

@Suite("LocalCacheService memory tier")
struct LocalCacheMemoryTests {

    @Test func readPromotesEntryToMostRecentlyUsed() {
        let cache = CacheMemoryBox(maxEntries: 3)
        cache.set("a", 1)
        cache.set("b", 2)
        cache.set("c", 3)

        let a: Int? = cache.get("a")
        #expect(a == 1)

        cache.set("d", 4)

        let evictedB: Int? = cache.get("b")
        let keptA: Int? = cache.get("a")
        let keptC: Int? = cache.get("c")
        let keptD: Int? = cache.get("d")
        #expect(evictedB == nil)
        #expect(keptA == 1)
        #expect(keptC == 3)
        #expect(keptD == 4)
    }

    @Test func updatingExistingEntryRefreshesRecency() {
        let cache = CacheMemoryBox(maxEntries: 3)
        cache.set("a", 1)
        cache.set("b", 2)
        cache.set("c", 3)
        cache.set("a", 10)
        cache.set("d", 4)

        let updatedA: Int? = cache.get("a")
        let evictedB: Int? = cache.get("b")
        let keptC: Int? = cache.get("c")
        let keptD: Int? = cache.get("d")
        #expect(updatedA == 10)
        #expect(evictedB == nil)
        #expect(keptC == 3)
        #expect(keptD == 4)
    }
}
#endif
