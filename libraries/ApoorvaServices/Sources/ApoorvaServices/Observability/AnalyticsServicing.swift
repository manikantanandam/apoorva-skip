//
//  AnalyticsServicing.swift
//  ApoorvaServices
//

import Foundation

/// A single analytics parameter value. Kept as a closed, `Sendable` type (not `Any`) so the
/// abstraction below never leaks a concrete provider's SDK types to call sites.
public enum AnalyticsParameterValue: Sendable, Equatable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
}

/// A provider-neutral analytics event. Names/params follow docs/06 §2b's schema.
public struct AnalyticsEvent: Sendable {
    public let name: String
    public let parameters: [String: AnalyticsParameterValue]

    public init(name: String, parameters: [String: AnalyticsParameterValue] = [:]) {
        self.name = name
        self.parameters = parameters
    }
}

public extension AnalyticsEvent {
    static func signInMethod(_ method: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "sign_in_method", parameters: ["method": .string(method)])
    }

    static func billSaved(itemCount: Int, mode: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "bill_saved", parameters: ["item_count": .int(itemCount), "mode": .string(mode)])
    }

    static func trialStarted(days: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "trial_started", parameters: ["days": .int(days)])
    }

    /// Defined for schema completeness; no real purchase/upgrade flow exists yet to call it from.
    static func subscribed(plan: String, period: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "subscribed", parameters: ["plan": .string(plan), "period": .string(period)])
    }
}

// MARK: - Ecommerce (GA4 recommended names, so the built-in monetisation reports fill in)

public extension AnalyticsEvent {
    /// Every amount the app handles is in rupees.
    static let currency = "INR"

    private static func money(_ value: Double) -> [String: AnalyticsParameterValue] {
        ["value": .double(value), "currency": .string(currency)]
    }

    /// `source`: tap, scan, weight, variant, custom, calculator.
    static func addToCart(value: Double, quantity: Int, source: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "add_to_cart", parameters: money(value).merging(["quantity": .int(quantity), "source": .string(source)]) { $1 })
    }

    static func removeFromCart(value: Double, quantity: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "remove_from_cart", parameters: money(value).merging(["quantity": .int(quantity)]) { $1 })
    }

    static func beginCheckout(value: Double, itemCount: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "begin_checkout", parameters: money(value).merging(["item_count": .int(itemCount)]) { $1 })
    }

    /// `paymentType` is the joined payment modes, e.g. "Cash+UPI".
    static func purchase(transactionId: String, value: Double, discount: Double, itemCount: Int, paymentType: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "purchase", parameters: money(value).merging([
            "transaction_id": .string(transactionId), "discount": .double(discount),
            "item_count": .int(itemCount), "payment_type": .string(paymentType)
        ]) { $1 })
    }

    /// A return bill carries its value; a cancelled bill is a full refund of `transactionId`, so it has none.
    static func refund(transactionId: String, value: Double?, reason: String) -> AnalyticsEvent {
        var parameters: [String: AnalyticsParameterValue] = ["transaction_id": .string(transactionId), "reason": .string(reason)]
        if let value { parameters.merge(money(value)) { $1 } }
        return AnalyticsEvent(name: "refund", parameters: parameters)
    }
}

// MARK: - Core usage and feature adoption (docs/06 §2b)

public extension AnalyticsEvent {
    static func billHeld(itemCount: Int, value: Double) -> AnalyticsEvent {
        AnalyticsEvent(name: "bill_held", parameters: money(value).merging(["item_count": .int(itemCount)]) { $1 })
    }

    static func scanUsed(matched: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "scan_used", parameters: ["matched": .bool(matched)])
    }

    /// `kind`: cashIn, cashOut, transfer.
    static func cashEntryAdded(kind: String, category: String, value: Double) -> AnalyticsEvent {
        AnalyticsEvent(name: "cash_entry_added", parameters: money(value).merging([
            "kind": .string(kind), "category": .string(category)
        ]) { $1 })
    }

    static func cashEntryEdited(category: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "cash_entry_edited", parameters: ["category": .string(category)])
    }

    static func cashEntryDeleted(category: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "cash_entry_deleted", parameters: ["category": .string(category)])
    }

    static func expenseAdded(category: String, value: Double, isNew: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "expense_added", parameters: money(value).merging([
            "category": .string(category), "is_new": .bool(isNew)
        ]) { $1 })
    }

    static func customerSaved(isNew: Bool, allowsCredit: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "customer_saved", parameters: ["is_new": .bool(isNew), "allows_credit": .bool(allowsCredit)])
    }

    static func dueCollected(value: Double, mode: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "due_collected", parameters: money(value).merging(["mode": .string(mode)]) { $1 })
    }

    static func itemSaved(isNew: Bool, hasVariants: Bool, hasBarcode: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "item_saved", parameters: [
            "is_new": .bool(isNew), "has_variants": .bool(hasVariants), "has_barcode": .bool(hasBarcode)
        ])
    }

    static func purchaseRecorded(value: Double, lineCount: Int, isReturn: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "purchase_recorded", parameters: money(value).merging([
            "line_count": .int(lineCount), "is_return": .bool(isReturn)
        ]) { $1 })
    }

    static func orderCreated(value: Double, advance: Double) -> AnalyticsEvent {
        AnalyticsEvent(name: "order_created", parameters: money(value).merging(["advance": .double(advance)]) { $1 })
    }

    static func openingBalancesSaved(customerCount: Int, supplierCount: Int, hasCash: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "opening_balances_saved", parameters: [
            "customer_count": .int(customerCount), "supplier_count": .int(supplierCount), "has_cash": .bool(hasCash)
        ])
    }
}

// MARK: - Funnel, plan limits and operations

public extension AnalyticsEvent {
    /// Fires once per install, on the first bill the shop ever saves.
    static func firstBillSaved(itemCount: Int, value: Double) -> AnalyticsEvent {
        AnalyticsEvent(name: "first_bill_saved", parameters: money(value).merging(["item_count": .int(itemCount)]) { $1 })
    }

    /// `step`: vertical, shop_created.
    static func onboardingStep(_ step: String, index: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "onboarding_step", parameters: ["step": .string(step), "index": .int(index)])
    }

    static func limit80pct(billsUsed: Int, limit: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "limit_80pct", parameters: ["bills_used": .int(billsUsed), "limit": .int(limit)])
    }

    static func limitReached(billsUsed: Int, limit: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "limit_reached", parameters: ["bills_used": .int(billsUsed), "limit": .int(limit)])
    }

    static func limitGraceExhausted(graceBills: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "limit_grace_exhausted", parameters: ["grace_bills": .int(graceBills)])
    }

    static func staffSwitched(role: String, isOwner: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "staff_switched", parameters: ["role": .string(role), "is_owner": .bool(isOwner)])
    }

    static func dayClosed(expected: Double, counted: Double, carryForward: Bool) -> AnalyticsEvent {
        AnalyticsEvent(name: "day_closed", parameters: [
            "expected": .double(expected), "counted": .double(counted),
            "difference": .double(counted - expected), "carry_forward": .bool(carryForward), "currency": .string(currency)
        ])
    }

    /// `varianceCount`: lines whose counted quantity differs from the expected one.
    static func stockCountFinished(lineCount: Int, countedLines: Int, varianceCount: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "stock_count_finished", parameters: [
            "line_count": .int(lineCount), "counted_lines": .int(countedLines), "variance_count": .int(varianceCount)
        ])
    }

    /// `scope`: all (adjust all) or item (a single line).
    static func stockAdjusted(scope: String, lineCount: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "stock_adjusted", parameters: ["scope": .string(scope), "line_count": .int(lineCount)])
    }

    /// `action`: replace, repair, refund.
    static func warrantyClaimed(action: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "warranty_claimed", parameters: ["action": .string(action)])
    }

    /// `status`: the status the tap moved the day to (present, half day, absent…).
    static func attendanceMarked(status: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "attendance_marked", parameters: ["status": .string(status)])
    }

    /// `kind`: salary or advance.
    static func salaryPaid(kind: String, value: Double, mode: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "salary_paid", parameters: money(value).merging(["kind": .string(kind), "mode": .string(mode)]) { $1 })
    }
}

// MARK: - Reliability

public extension AnalyticsEvent {
    /// One event per full sync pass, never per collection.
    /// `completedAt` is when this pass finished; `lastSuccessAt` is the newest per-collection success (nil if none yet).
    /// Both are sent as epoch ms and ISO-8601 so they can be checked against Firestore/Analytics in the portal.
    static func syncCompleted(durationMs: Int, collectionCount: Int, failedCount: Int,
                              force: Bool = false, completedAt: Date = Date(), lastSuccessAt: Date? = nil) -> AnalyticsEvent {
        var parameters: [String: AnalyticsParameterValue] = [
            "duration_ms": .int(durationMs), "collection_count": .int(collectionCount), "failed_count": .int(failedCount),
            "force": .bool(force),
            "completed_at_ms": .int(Int(completedAt.timeIntervalSince1970 * 1000)),
            "completed_at": .string(ISO8601DateFormatter().string(from: completedAt))
        ]
        if let lastSuccessAt {
            parameters["last_success_at_ms"] = .int(Int(lastSuccessAt.timeIntervalSince1970 * 1000))
            parameters["last_success_at"] = .string(ISO8601DateFormatter().string(from: lastSuccessAt))
        }
        return AnalyticsEvent(name: "sync_completed", parameters: parameters)
    }

    /// One event per full sync pass, answering "did the pass actually bring in new data, and how old is what we have?".
    /// `advancedCount`: collections whose cursor moved (they fetched something). `emptyCount`: delta pulls that fetched
    /// nothing. Ages are whole hours since the newest record each empty collection already holds; `staleCount` is how many
    /// of those exceed the stale threshold. `watchedCursorAgeHours` is the same age for the collections we alert on (sales).
    static func syncFreshness(advancedCount: Int, emptyCount: Int, oldestEmptyCursorAgeHours: Int,
                              staleCount: Int, watchedCursorAgeHours: Int?) -> AnalyticsEvent {
        var parameters: [String: AnalyticsParameterValue] = [
            "advanced_count": .int(advancedCount), "empty_count": .int(emptyCount),
            "oldest_empty_cursor_age_h": .int(oldestEmptyCursorAgeHours), "stale_count": .int(staleCount)
        ]
        if let watchedCursorAgeHours { parameters["watched_cursor_age_h"] = .int(watchedCursorAgeHours) }
        return AnalyticsEvent(name: "sync_freshness", parameters: parameters)
    }

    /// `collection` is the sync key; `reason` is the error type name, never its message (which can carry data).
    static func syncFailed(collection: String, reason: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "sync_failed", parameters: ["collection": .string(collection), "reason": .string(reason)])
    }

    /// One event per operation+collection bucket per flush. `docsRead` is the billed read count; `collection` has no ids.
    /// `operation`: get_documents, get_document, set_data, update_data, listen.
    static func firestoreUsage(operation: String, collection: String, calls: Int, docsRead: Int, errors: Int, avgMs: Int, maxMs: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "firestore_usage", parameters: [
            "operation": .string(operation), "collection": .string(collection), "calls": .int(calls),
            "docs_read": .int(docsRead), "errors": .int(errors), "avg_ms": .int(avgMs), "max_ms": .int(maxMs)
        ])
    }

    /// Logged per failed call; `reason` is the error type name, never its message.
    static func firestoreError(operation: String, collection: String, reason: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "firestore_error", parameters: [
            "operation": .string(operation), "collection": .string(collection), "reason": .string(reason)
        ])
    }

    /// A document that was fetched but couldn't be (fully) decoded. `field` is empty when the whole document failed;
    /// `reason` is the error type name or a short tag, never the message, which can carry data.
    static func decodeFailed(model: String, field: String, reason: String) -> AnalyticsEvent {
        AnalyticsEvent(name: "decode_failed", parameters: [
            "model": .string(model), "field": .string(field), "reason": .string(reason)
        ])
    }

    /// Fires when a collection's pull hung past its deadline instead of completing or throwing —
    /// otherwise invisible to `syncCompleted`/`syncFailed` and to Performance Monitoring, since
    /// neither one ever observes an operation that simply never returns.
    static func syncTimedOut(collection: String, afterSeconds: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "sync_timed_out", parameters: ["collection": .string(collection), "after_seconds": .int(afterSeconds)])
    }

    /// The main thread was unresponsive; `durationMs` is how long until it responded again (iOS only, see `AppHangMonitor`).
    static func appHang(durationMs: Int) -> AnalyticsEvent {
        AnalyticsEvent(name: "app_hang", parameters: ["duration_ms": .int(durationMs)])
    }
}

/// Provider-agnostic event tracking: swap the conformer, not the call sites.
public protocol AnalyticsServicing: Sendable {
    func log(_ event: AnalyticsEvent)
    func setUserProperty(_ value: String?, forName name: String)
    func setUserId(_ id: String?)
    func setAnalyticsCollectionEnabled(_ enabled: Bool)
}

public extension AnalyticsServicing {
    func logScreenView(_ screenName: String) {
        log(AnalyticsEvent(name: "screen_view", parameters: ["screen_name": .string(screenName)]))
    }
}
