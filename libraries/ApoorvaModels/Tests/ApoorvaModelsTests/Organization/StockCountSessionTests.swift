//
//  StockCountSessionTests.swift
//  ApoorvaModels
//

import Testing
import Foundation
@testable import ApoorvaModels

@Suite("StockCountSession Tests")
struct StockCountSessionTests {

    private func session(_ lines: [StockCountLine]) -> StockCountSession {
        StockCountSession(number: 3, scope: .all, lines: lines, startedBy: "u1")
    }

    @Test func lineStartsUncountedAndUnadjusted() {
        let line = StockCountLine(itemId: "a", itemName: "A", expectedQty: 4)
        #expect(line.countedQty == nil)
        #expect(line.delta == nil)
        #expect(line.isAdjusted == false)
    }

    @Test func deltaIsCountedMinusExpected() {
        #expect(StockCountLine(itemId: "a", itemName: "A", expectedQty: 10, countedQty: 7).delta == -3)
        #expect(StockCountLine(itemId: "a", itemName: "A", expectedQty: 10, countedQty: 12).delta == 2)
    }

    @Test func varianceIgnoresUncountedAndMatchingLines() {
        let sut = session([StockCountLine(itemId: "a", itemName: "A", expectedQty: 10),
                           StockCountLine(itemId: "b", itemName: "B", expectedQty: 5, countedQty: 5),
                           StockCountLine(itemId: "c", itemName: "C", expectedQty: 5, countedQty: 0)])
        #expect(sut.variance.map(\.itemId) == ["c"])
    }

    @Test func pendingAdjustmentsExcludeAdjustedLines() {
        let sut = session([StockCountLine(itemId: "a", itemName: "A", expectedQty: 10, countedQty: 8, adjustedAt: Date()),
                           StockCountLine(itemId: "b", itemName: "B", expectedQty: 5, countedQty: 9)])
        #expect(sut.variance.count == 2)
        #expect(sut.pendingAdjustments.map(\.itemId) == ["b"])
    }

    @Test func csvReportListsOnlyMismatchesWithAdjustedFlag() {
        let sut = session([StockCountLine(itemId: "a", itemName: "A", expectedQty: 10, countedQty: 8, adjustedAt: Date()),
                           StockCountLine(itemId: "b", itemName: "B", expectedQty: 5, countedQty: 5),
                           StockCountLine(itemId: "c", itemName: "C", expectedQty: 2, countedQty: 6)])
        let rows = sut.csvReport.split(separator: "\n").map(String.init)
        #expect(rows == ["Item,Expected,Counted,Difference,Adjusted", "A,10,8,-2,yes", "C,2,6,4,no"])
    }

    @Test func lineDecodesWithoutAdjustedAtFromOlderData() throws {
        let json = #"{"itemId":"a","itemName":"A","expectedQty":3,"countedQty":2}"#
        let line = try JSONDecoder().decode(StockCountLine.self, from: Data(json.utf8))
        #expect(line.adjustedAt == nil)
        #expect(line.delta == -1)
    }

    @Test func sessionRoundTripsThroughCodable() throws {
        let original = session([StockCountLine(itemId: "a", itemName: "A", expectedQty: 3, countedQty: 1, adjustedAt: Date(timeIntervalSince1970: 100))])
        let copy = try JSONDecoder().decode(StockCountSession.self, from: JSONEncoder().encode(original))
        #expect(copy.lines == original.lines)
        #expect(copy.number == 3)
    }
}
