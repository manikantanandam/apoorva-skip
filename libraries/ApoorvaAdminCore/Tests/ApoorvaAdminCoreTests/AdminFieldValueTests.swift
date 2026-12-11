import Testing
import Foundation
@testable import ApoorvaAdminCore

struct AdminFieldValueTests {
    @Test func readsRawTypes() {
        #expect(AdminFieldValue("x") == .string("x"))
        #expect(AdminFieldValue(true) == .bool(true))
        #expect(AdminFieldValue(1) == .int(1))
        #expect(AdminFieldValue(0) == .int(0))
        #expect(AdminFieldValue(1.5) == .double(1.5))
        #expect(AdminFieldValue(NSNull()) == .null)
        #expect(AdminFieldValue(nil) == .null)
        #expect(AdminFieldValue(Date(timeIntervalSince1970: 5)) == .timestamp(Date(timeIntervalSince1970: 5)))
        #expect(AdminFieldValue(["a", 1] as [Any]) == .array([.string("a"), .int(1)]))
        #expect(AdminFieldValue(["k": true]) == .map(["k": .bool(true)]))
    }

    @Test func integerZeroAndOneAreNotBooleans() {
        #expect(AdminFieldValue(NSNumber(value: 1)).type == .int)
        #expect(AdminFieldValue(NSNumber(value: false)).type == .bool)
    }

    @Test func numberIsNotATimestamp() {
        // Legacy `*InMs` / epoch fields must stay numbers.
        #expect(AdminFieldValue(1_700_000_000).type == .int)
    }

    @Test func parsesEachType() throws {
        #expect(try AdminFieldValue.parse("hi ", as: .string) == .string("hi "))
        #expect(try AdminFieldValue.parse(" 42 ", as: .int) == .int(42))
        #expect(try AdminFieldValue.parse("2.5", as: .double) == .double(2.5))
        #expect(try AdminFieldValue.parse("TRUE", as: .bool) == .bool(true))
        #expect(try AdminFieldValue.parse("", as: .null) == .null)
        #expect(try AdminFieldValue.parse("[1,\"a\"]", as: .array) == .array([.int(1), .string("a")]))
        #expect(try AdminFieldValue.parse("{\"a\":1}", as: .map) == .map(["a": .int(1)]))
    }

    @Test func rejectsBadInput() {
        #expect(throws: AdminError.self) { try AdminFieldValue.parse("1.5", as: .int) }
        #expect(throws: AdminError.self) { try AdminFieldValue.parse("yes", as: .bool) }
        #expect(throws: AdminError.self) { try AdminFieldValue.parse("nan", as: .double) }
        #expect(throws: AdminError.self) { try AdminFieldValue.parse("not a date", as: .timestamp) }
        #expect(throws: AdminError.self) { try AdminFieldValue.parse("{}", as: .array) }
        #expect(throws: AdminError.self) { try AdminFieldValue.parse("[", as: .array) }
    }

    @Test func editableTextRoundTrips() throws {
        let values: [AdminFieldValue] = [
            .string("a b"), .int(-3), .double(0.1), .bool(false),
            .timestamp(Date(timeIntervalSince1970: 1_700_000_000.5)),
            .array([.int(1), .map(["k": .string("v")])]), .map(["n": .null])
        ]
        for value in values {
            let type = try #require(value.type)
            #expect(try AdminFieldValue.parse(value.editableText, as: type) == value)
        }
    }

    @Test func unsupportedValuesAreNotEditable() {
        let value = AdminFieldValue(Data([1]))
        #expect(value.type == nil)
        #expect(!value.isEditable)
        #expect(!AdminFieldValue.array([value]).isEditable)
    }
}
