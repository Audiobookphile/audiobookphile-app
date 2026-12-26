//
//  BookshelfViewModelUpstreamTests.swift
//  AudiobookphileTests
//
//  Bookshelf behavior from the upstream-feature wave: continue-series shelf
//  population, signed-out empty state, and filter/search/sort pipelines.
//

import XCTest
@testable import Audiobookphile

@MainActor
final class BookshelfViewModelUpstreamTests: XCTestCase {

    func testContinueSeriesShelfPopulation() async throws {
        let mockService = MockLibraryService()
        let vm = BookshelfViewModel(service: mockService)

        XCTAssertTrue(vm.continueSeries.isEmpty)
        await vm.loadLibrary(libraryId: "mock-lib", isAuthenticated: false)

        XCTAssertFalse(vm.continueSeries.isEmpty)
        XCTAssertTrue(vm.continueSeries.allSatisfy { $0.seriesName != nil })
        XCTAssertEqual(vm.continueSeries.first?.seriesName, "The Midnight Collection")
    }

    func testBookshelfNeverFabricatesBooksWhenSignedOut() async throws {
        // No injected service: the production path. Signed out (or still
        // restoring) must stay empty instead of painting MockLibraryService's
        // fake books/Unsplash covers for a beat.
        let vm = BookshelfViewModel()
        await vm.loadLibrary(libraryId: "no-mock-lib", isAuthenticated: false)

        XCTAssertTrue(vm.books.isEmpty)
        XCTAssertTrue(vm.filteredBooks.isEmpty)
        XCTAssertTrue(vm.continueListening.isEmpty)
        XCTAssertTrue(vm.continueSeries.isEmpty)
        XCTAssertEqual(vm.listeningStreak, 0)
        XCTAssertFalse(vm.isLoading)
        XCTAssertNil(vm.errorMessage)
    }

    func testBookshelfFilterAndMultiCriteriaSorting() async throws {
        let mockService = MockLibraryService()
        let vm = BookshelfViewModel(service: mockService)

        await vm.loadLibrary(libraryId: "mock-lib", isAuthenticated: false)

        XCTAssertFalse(vm.books.isEmpty)
        XCTAssertEqual(vm.filteredBooks.count, vm.books.count)

        // 1. Filter by Series
        vm.setFilter(.series)
        XCTAssertEqual(vm.selectedFilter, .series)
        XCTAssertTrue(vm.filteredBooks.allSatisfy {
            !($0.seriesName?.isEmpty ?? true)
        })

        // 2. Search text within filtered set
        vm.setFilter(.all)
        vm.setSearchText("Dune")
        XCTAssertEqual(vm.filterSearchText, "Dune")
        XCTAssertTrue(vm.filteredBooks.allSatisfy {
            $0.title.localizedCaseInsensitiveContains("Dune") ||
            ($0.author?.localizedCaseInsensitiveContains("Dune") ?? false) ||
            ($0.seriesName?.localizedCaseInsensitiveContains("Dune") ?? false)
        })

        // 3. Reset filters
        vm.resetFilters()
        XCTAssertEqual(vm.selectedFilter, .all)
        XCTAssertEqual(vm.filterSearchText, "")
        XCTAssertEqual(vm.filteredBooks.count, vm.books.count)

        // 4. Multi-criteria sort switching
        await vm.changeSort(option: .titleAZ, libraryId: "mock-lib", isAuthenticated: false)
        XCTAssertEqual(vm.selectedSort, .titleAZ)
        XCTAssertEqual(vm.currentSort, "title")
        XCTAssertFalse(vm.currentDesc)

        await vm.changeSort(option: .longestDuration, libraryId: "mock-lib", isAuthenticated: false)
        XCTAssertEqual(vm.selectedSort, .longestDuration)
        XCTAssertEqual(vm.currentSort, "duration")
        XCTAssertTrue(vm.currentDesc)
    }
}
