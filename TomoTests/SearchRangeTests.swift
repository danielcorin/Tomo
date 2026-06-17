@testable import Tomo
import Foundation
import XCTest

final class SearchRangeTests: XCTestCase {
    func testASCIISingleMatch() {
        let ranges = SearchService.findRanges(of: "test", in: "this is a test")
        XCTAssertEqual(ranges.count, 1)
        XCTAssertEqual(ranges[0], NSRange(location: 10, length: 4))
    }

    func testASCIIMultipleMatches() {
        let content = "test one test two test"
        let ranges = SearchService.findRanges(of: "test", in: content)
        XCTAssertEqual(ranges.count, 3)
        XCTAssertEqual(ranges[0], NSRange(location: 0, length: 4))
        XCTAssertEqual(ranges[1], NSRange(location: 9, length: 4))
        XCTAssertEqual(ranges[2], NSRange(location: 18, length: 4))
        for range in ranges {
            let swiftRange = Range(range, in: content)
            XCTAssertNotNil(swiftRange)
            XCTAssertEqual(content[swiftRange!], "test")
        }
    }

    func testCaseInsensitive() {
        let ranges = SearchService.findRanges(of: "TEST", in: "a Test here")
        XCTAssertEqual(ranges.count, 1)
        XCTAssertEqual(ranges[0], NSRange(location: 2, length: 4))
    }

    func testEmojiBeforeMatchMapsToCorrectCharacters() {
        let content = "👍 hello 👍 world"
        let ranges = SearchService.findRanges(of: "world", in: content)
        XCTAssertEqual(ranges.count, 1)

        let swiftRange = Range(ranges[0], in: content)
        XCTAssertNotNil(swiftRange)
        XCTAssertEqual(content[swiftRange!], "world")
        XCTAssertEqual(ranges[0].location, 12)
    }

    func testEmojiMatchItself() {
        let content = "hello 👍 there"
        let ranges = SearchService.findRanges(of: "there", in: content)
        XCTAssertEqual(ranges.count, 1)
        let swiftRange = Range(ranges[0], in: content)
        XCTAssertNotNil(swiftRange)
        XCTAssertEqual(content[swiftRange!], "there")
    }

    func testCombiningMarksBeforeMatch() {
        let content = "café résumé done"
        let ranges = SearchService.findRanges(of: "done", in: content)
        XCTAssertEqual(ranges.count, 1)
        let swiftRange = Range(ranges[0], in: content)
        XCTAssertNotNil(swiftRange)
        XCTAssertEqual(content[swiftRange!], "done")
    }

    func testMatchAtEndOfString() {
        let content = "go to the end"
        let ranges = SearchService.findRanges(of: "end", in: content)
        XCTAssertEqual(ranges.count, 1)
        XCTAssertEqual(ranges[0], NSRange(location: 10, length: 3))
        let swiftRange = Range(ranges[0], in: content)
        XCTAssertNotNil(swiftRange)
        XCTAssertEqual(content[swiftRange!], "end")
    }

    func testMatchAtEndAfterEmoji() {
        let content = "😀 end"
        let ranges = SearchService.findRanges(of: "end", in: content)
        XCTAssertEqual(ranges.count, 1)
        let swiftRange = Range(ranges[0], in: content)
        XCTAssertNotNil(swiftRange)
        XCTAssertEqual(content[swiftRange!], "end")
    }

    func testEmptyQueryReturnsNoRanges() {
        let ranges = SearchService.findRanges(of: "", in: "some content")
        XCTAssertTrue(ranges.isEmpty)
    }

    func testNoMatchReturnsNoRanges() {
        let ranges = SearchService.findRanges(of: "missing", in: "some content")
        XCTAssertTrue(ranges.isEmpty)
    }

    func testOverlappingTermAdvancesPastMatch() {
        let content = "aaa"
        let ranges = SearchService.findRanges(of: "aa", in: content)
        XCTAssertEqual(ranges.count, 1)
        XCTAssertEqual(ranges[0], NSRange(location: 0, length: 2))
    }

    func testAllReturnedRangesMapToValidSwiftRanges() {
        let content = "👍 aa hello aa 👍 aa end"
        let ranges = SearchService.findRanges(of: "aa", in: content)
        XCTAssertEqual(ranges.count, 3)
        for range in ranges {
            let swiftRange = Range(range, in: content)
            XCTAssertNotNil(swiftRange)
            XCTAssertEqual(content[swiftRange!], "aa")
        }
    }
}
