//
//  MoneyViewModels.swift
//  ApoorvaModules
//
//  Cashflow day (83), cash entry (84), close day (85), history (86), expenses (87, 88),
//  today's summary (89).
//

import Foundation
import SkipFuse
import Observation
import ApoorvaModels
import ApoorvaRepository
import ApoorvaServices

extension Sale {
    /// Signed amount paid by a mode: returns count against the day.
    func paid(_ mode: PaymentMode) -> Double {
        let amount = payments[mode] ?? 0
        return isReturn ? -amount : amount
    }

    var signedTotal: Double { isReturn ? -netPayable : netPayable }
}

extension CashflowTransaction {
    /// A transfer between two of the organization's accounts, saved as one entry with both account ids.
    var isTransfer: Bool { category == .internalTransfer && !fromAccountId.isEmpty && !toAccountId.isEmpty }

    /// Effect on the cash drawer: positive when money enters cash, negative when it leaves, zero otherwise.
    /// Transfers (and older single-sided transfer entries that carry an account id) are judged by whether their
    /// account is a cash account; every other entry by its payment mode and direction.
    func cashEffect(cashAccountIds: Set<String>) -> Double {
        if category == .internalTransfer && (!fromAccountId.isEmpty || !toAccountId.isEmpty) {
            return (cashAccountIds.contains(toAccountId) ? amount : 0) - (cashAccountIds.contains(fromAccountId) ? amount : 0)
        }
        guard paymentMode == .cash else { return 0 }
        switch transactionType {
        case .credit: return amount
        case .debit: return -amount
        case .unknown: return 0
        }
    }
}

/// A day's bill sales for one mode that nobody has verified yet, so it isn't saved as an entry.
public struct PendingSales: Sendable, Identifiable {
    public let date: Date
    public let mode: CashflowTransaction.PaymentMode
    /// What the day's bills add up to for this mode; the person can change it when verifying.
    public let amount: Double
    public let title: String
    public var id: String { CashDay.salesEntryId(on: date, mode: mode) }
}

/// Cash drawer maths for one day, shared by the day screen, close and summary.
public struct CashDay: Sendable {
    public let date: Date
    public let opening: Double
    public let cashSales: Double
    public let cashIn: Double
    public let cashOut: Double
    /// All money in and out across every mode (cash, UPI, card), for the day screen's tiles. `cashIn`/`cashOut` stay
    /// drawer-only because expected closing is compared with the cash counted.
    public let totalIn: Double
    public let totalOut: Double
    public let byMode: [PaymentMode: Double]
    public let entries: [CashflowTransaction]
    /// True once the day's cash sales exist as a normal cash-in entry, so the automatic bill row is no longer shown.
    public let hasCashSalesEntry: Bool
    /// Bill sales not yet saved as an entry, one per mode (cash, UPI/bank). A person verifies each before it is saved.
    public let pendingSales: [PendingSales]

    /// Fixed id of the entry that carries a day's bill sales for one payment mode, so it is created at most once.
    public static func salesEntryId(on date: Date, mode: CashflowTransaction.PaymentMode) -> String {
        "sales-\(date.dayKey)-\(mode == .cash ? "cash" : "upi")"
    }

    /// Whether `entry` is the automatic bill-sales entry for this mode and day: judged by id prefix and mode plus the
    /// day it is stamped on, so it is found even if its id carries another day's key.
    static func isSalesEntry(_ entry: CashflowTransaction, mode: CashflowTransaction.PaymentMode, on date: Date) -> Bool {
        entry.id.hasPrefix("sales-") && entry.id.hasSuffix(mode == .cash ? "-cash" : "-upi")
            && Calendar.current.isDate(entry.timestamp, inSameDayAs: date)
    }

    /// Whether the day's sales for this mode are already entered: the automatic entry (even if deleted), or any live
    /// Sales Revenue cash-in for that mode added by hand or by the Admin app. Either one replaces the bill total, so
    /// the same sales aren't suggested again or counted twice.
    static func coversSales(_ entry: CashflowTransaction, mode: CashflowTransaction.PaymentMode, on date: Date) -> Bool {
        if isSalesEntry(entry, mode: mode, on: date) { return true }
        let bank = mode != .cash
        return !entry.isDeleted && entry.category == .salesRevenue && entry.transactionType == .credit
            && (bank ? entry.paymentMode != .cash : entry.paymentMode == .cash)
            && Calendar.current.isDate(entry.timestamp, inSameDayAs: date)
    }

    public init(date: Date, summaries: [DailyCashflowSummary], sales: [Sale], transactions: [CashflowTransaction],
                cashAccountIds: Set<String> = [CashflowTransaction.PaymentMode.cash.accountId]) {
        let calendar = Calendar.current
        self.date = calendar.startOfDay(for: date)
        let cashAccount = CashflowTransaction.PaymentMode.cash.accountId
        let today = summaries.first { $0.id == date.dayKey }
        let previous = summaries.filter { $0.date < calendar.startOfDay(for: date) }.sorted { $0.date > $1.date }.first
        // Opening: today's recorded opening, else yesterday's closing cash.
        if let opening = today?.openingBalances.first(where: { $0.id == cashAccount })?.balance {
            self.opening = opening
        } else {
            self.opening = previous?.closingBalances.first(where: { $0.id == cashAccount })?.balance ?? 0
        }
        let daySales = sales.filter { !$0.isCancelled && calendar.isDate($0.timestamp, inSameDayAs: date) }
        cashSales = daySales.reduce(0) { $0 + $1.paid(.cash) }
        var modes: [PaymentMode: Double] = [:]
        for sale in daySales {
            for mode in PaymentMode.allCases where mode != .credit {
                modes[mode, default: 0] += sale.paid(mode)
            }
        }
        byMode = modes
        entries = transactions.filter { !$0.isDeleted && calendar.isDate($0.timestamp, inSameDayAs: date) && $0.category != .shopSetup }
            .sorted { $0.timestamp > $1.timestamp }
        let effects = entries.map { $0.cashEffect(cashAccountIds: cashAccountIds) }
        // Once the day's cash sales are saved as a normal entry (even if later deleted), the entry replaces the bill total.
        let cashSalesSaved = transactions.contains { Self.coversSales($0, mode: .cash, on: date) }
        hasCashSalesEntry = cashSalesSaved
        cashIn = (cashSalesSaved ? 0 : cashSales) + effects.filter { $0 > 0 }.reduce(0, +)
        let bankSales = daySales.reduce(0) { total, sale in
            total + PaymentMode.allCases.filter { $0 != .cash && $0 != .credit }.reduce(0) { $0 + sale.paid($1) }
        }
        // Cashflow in the accounting sense: every mode counts (cash, UPI, card), transfers move money but aren't in or out.
        let bankSalesSaved = transactions.contains { Self.coversSales($0, mode: .upi, on: date) }
        let moving = entries.filter { !$0.isTransfer }
        totalIn = (cashSalesSaved ? 0 : cashSales) + (bankSalesSaved ? 0 : bankSales)
            + moving.filter { $0.transactionType == .credit }.reduce(0) { $0 + $1.amount }
        totalOut = moving.filter { $0.transactionType == .debit }.reduce(0) { $0 + $1.amount }
        let day = calendar.startOfDay(for: date)
        let candidates: [(CashflowTransaction.PaymentMode, Double, String)] = [
            (.cash, cashSales, "Bill sales (cash)"), (.upi, bankSales, "Bill sales (UPI)")
        ]
        pendingSales = candidates.compactMap { mode, amount, title in
            amount > 0 && !transactions.contains { Self.coversSales($0, mode: mode, on: day) }
                ? PendingSales(date: day, mode: mode, amount: amount, title: title) : nil
        }
        cashOut = effects.filter { $0 < 0 }.reduce(0) { $0 - $1 }
    }

    public var expectedClosing: Double { opening + cashIn - cashOut }
}

// MARK: - Day (83)

@MainActor
@Observable
public final class CashDayViewModel {
    public var date: Date
    public private(set) var day: CashDay?
    public private(set) var close: DayClose?
    /// `dayKey`s of days whose closing balance is saved: a day close from this app, or a legacy daily summary that
    /// has closing balances. The calendar marks these green.
    public private(set) var closedDayKeys: Set<String> = []
    /// `dayKey`s of days that have bills or entries but aren't closed. The calendar marks these amber.
    public private(set) var openDayKeys: Set<String> = []
    /// The organization's accounts, so entry rows can name the account they touched.
    public private(set) var accounts: [Account] = []
    /// Set when the accounts couldn't be read. The day's totals are left out (`day` stays nil) rather than worked out
    /// without knowing which accounts are cash.
    public private(set) var errorMessage: String?

    private let summaries: DailyCashflowSummaryRepositoryProtocol
    private let saleRepository: SaleRepositoryProtocol
    private let cashflowRepository: CashflowTransactionRepositoryProtocol
    private let dayCloses: any OrgCollectionRepositoryProtocol<DayClose>
    private let loadAccounts: @Sendable () async throws -> [Account]

    public init(date: Date = Date(), summaries: DailyCashflowSummaryRepositoryProtocol, saleRepository: SaleRepositoryProtocol,
                cashflowRepository: CashflowTransactionRepositoryProtocol, dayCloses: any OrgCollectionRepositoryProtocol<DayClose>,
                loadAccounts: @escaping @Sendable () async throws -> [Account] = { [] }) {
        self.date = date
        self.summaries = summaries
        self.saleRepository = saleRepository
        self.cashflowRepository = cashflowRepository
        self.dayCloses = dayCloses
        self.loadAccounts = loadAccounts
    }

    public func load() async {
        let loadDate = date
        let allSummaries = (try? await summaries.getDailyCashflowSummaries()) ?? []
        let closes = ((try? await dayCloses.all()) ?? []).filter { !$0.isDeleted }
        close = closes.first { $0.id == loadDate.dayKey }
        closedDayKeys = Set(closes.map(\.id))
            // Legacy summaries carry closing balances every day (even with locked false), so only locked ones count.
            .union(allSummaries.filter { $0.locked && !$0.closingBalances.isEmpty }.map(\.id))
        // Transfers move money by account id, so the day needs to know which accounts are cash. Without the
        // accounts a transfer from a cash account would count as zero, so show no totals instead of wrong ones.
        let allAccounts: [Account]
        do {
            allAccounts = try await loadAccounts()
            errorMessage = nil
        } catch {
            day = nil
            errorMessage = "Couldn't load the accounts, so the cash totals can't be worked out. Try again."
            return
        }
        accounts = allAccounts.filter { !$0.isDeleted }
        // Deleted cash accounts still count, so their past transfers keep their effect. The fixed legacy cash id
        // stays included for organizations whose accounts use it.
        let cashAccountIds = Set(allAccounts.filter { $0.type == .cash }.map(\.id))
            .union([CashflowTransaction.PaymentMode.cash.accountId])
        let daySales = (try? await saleRepository.getSales()) ?? []
        let dayTransactions = (try? await cashflowRepository.getCashflowTransactions()) ?? []
        // The user moved to another day while this load ran; a newer load owns the screen.
        guard date == loadDate else { return }
        // Days with bills or entries that aren't closed yet; the calendar marks these amber.
        openDayKeys = Set(daySales.filter { !$0.isCancelled }.map { $0.timestamp.dayKey })
            .union(dayTransactions.filter { !$0.isDeleted && $0.category != .shopSetup }.map { $0.timestamp.dayKey })
            .subtracting(closedDayKeys)
        day = CashDay(date: loadDate, summaries: allSummaries, sales: daySales, transactions: dayTransactions,
                      cashAccountIds: cashAccountIds)
    }

    /// Saves a day's bill sales for one mode as a normal cash-in entry (Sales Revenue), after a person has checked the
    /// amount. Nothing is saved until this is called, so the auto-populated rows stay suggestions. The fixed id means
    /// verifying twice rewrites the same entry instead of adding another. Returns whether it was saved.
    public func verifySales(_ pending: PendingSales, amount: Double) async -> Bool {
        guard amount > 0, !isClosed else { return false }
        let calendar = Calendar.current
        let day = pending.date
        let stamp = calendar.isDateInToday(day) ? Date() : (calendar.date(byAdding: .hour, value: 12, to: calendar.startOfDay(for: day)) ?? day)
        let accountId = pending.mode == .cash
            ? accounts.first { $0.type == .cash }?.id ?? CashflowTransaction.PaymentMode.cash.accountId
            : accounts.first { $0.type != .cash }?.id ?? CashflowTransaction.PaymentMode.upi.accountId
        let entry = CashflowTransaction(
            id: CashDay.salesEntryId(on: day, mode: pending.mode), timestamp: stamp, particulars: pending.title, amount: amount,
            transactionType: .credit, paymentMode: pending.mode, category: .salesRevenue, subCategory: .salesRevenue,
            fromAccountId: "", toAccountId: accountId, timestampInMs: stamp.timeIntervalSince1970,
            updatedAtInMs: Date().timeIntervalSince1970)
        do {
            try await cashflowRepository.saveCashflowTransaction(transaction: entry)
        } catch {
            errorMessage = "Couldn't save the sales entry. Try again."
            return false
        }
        await load()
        return true
    }

    public var isClosed: Bool { close != nil }
    public var isToday: Bool { Calendar.current.isDateInToday(date) }

    /// Jumps to a day picked in the calendar. Future days are ignored.
    public func go(to target: Date) async {
        let calendar = Calendar.current
        guard calendar.startOfDay(for: target) <= calendar.startOfDay(for: Date()) else { return }
        date = target
        await load()
    }

    public func step(_ days: Int) async {
        guard let next = Calendar.current.date(byAdding: .day, value: days, to: date), next <= Date() else { return }
        date = next
        await load()
    }
}

// MARK: - Cash entry (84)

@MainActor
@Observable
public final class CashEntryViewModel {
    /// What the entry is: money in, money out, or a transfer between two of the organization's accounts.
    public enum Kind: String, CaseIterable, Sendable {
        case cashIn, cashOut, transfer

        public var title: String {
            switch self {
            case .cashIn: "Cash in"
            case .cashOut: "Cash out"
            case .transfer: "Internal transfer"
            }
        }
    }

    public private(set) var kind: Kind = .cashOut
    public var isIn: Bool { kind == .cashIn }
    public var isTransfer: Bool { kind == .transfer }
    public var amountText = ""
    public private(set) var category: CashflowCategory = .miscellaneous
    public private(set) var subCategory: CashflowSubCategory = .general
    public var note = ""
    /// The day the entry belongs to. Defaults to today.
    public var date = Date()
    public var errorMessage: String?
    /// The organization's accounts. Empty until loaded, or if they can't be read (the cash account is used then).
    public private(set) var accounts: [Account] = []
    public private(set) var selectedAccountId: String?
    /// For a transfer: the account the money leaves and the account it goes to. Always different.
    public private(set) var fromAccountId: String?
    public private(set) var toAccountId: String?

    private let money: MoneyRepositoryProtocol
    private let actorId: String
    private let loadAccounts: @Sendable () async throws -> [Account]
    private let analyticsService: AnalyticsServicing
    /// The id the next transfer is saved with. Kept after a failed save so a retry rewrites the same entry instead of
    /// adding a second one when the first write already reached the server.
    private var pendingTransferId = UUID().uuidString

    public init(money: MoneyRepositoryProtocol, actorId: String, loadAccounts: @escaping @Sendable () async throws -> [Account] = { [] },
                analyticsService: AnalyticsServicing = NoOpAnalyticsService()) {
        self.money = money
        self.actorId = actorId
        self.loadAccounts = loadAccounts
        self.analyticsService = analyticsService
    }

    /// Cash in goes to an account, cash out comes from one.
    public var accountTitle: String { isIn ? "To account" : "From account" }
    public var selectedAccount: Account? { accounts.first { $0.id == selectedAccountId } }
    public var fromAccount: Account? { accounts.first { $0.id == fromAccountId } }
    public var toAccount: Account? { accounts.first { $0.id == toAccountId } }
    /// A transfer needs two accounts to move money between.
    public var transferNeedsMoreAccounts: Bool { isTransfer && accounts.count < 2 }

    public func load() async {
        accounts = ((try? await loadAccounts()) ?? []).filter { !$0.isDeleted }
        if selectedAccount == nil {
            selectedAccountId = (accounts.first { $0.type == .cash } ?? accounts.first)?.id
        }
        if fromAccount == nil { fromAccountId = selectedAccountId }
        if toAccount == nil || toAccountId == fromAccountId { toAccountId = accounts.first { $0.id != fromAccountId }?.id }
    }

    public func selectAccount(_ id: String) {
        guard accounts.contains(where: { $0.id == id }) else { return }
        selectedAccountId = id
    }

    public func selectFromAccount(_ id: String) {
        guard accounts.contains(where: { $0.id == id }) else { return }
        fromAccountId = id
        if toAccountId == id { toAccountId = accounts.first { $0.id != id }?.id }
    }

    public func selectToAccount(_ id: String) {
        guard accounts.contains(where: { $0.id == id }) else { return }
        toAccountId = id
        if fromAccountId == id { fromAccountId = accounts.first { $0.id != id }?.id }
    }

    /// Shop setup entries are left off the day screen, so they aren't offered here either.
    public var categories: [CashflowCategory] { CashflowCategory.selectable.filter { $0 != .shopSetup } }
    public var subCategories: [CashflowSubCategory] { category.subCategories }

    public func setKind(_ kind: Kind) {
        self.kind = kind
        switch kind {
        case .cashIn: selectCategory(.salesRevenue)
        case .cashOut: selectCategory(.miscellaneous)
        case .transfer:
            category = .internalTransfer
            subCategory = .internalTransfer
        }
    }

    /// Cash in defaults to Sales Revenue and cash out to Miscellaneous; the person can change either.
    public func setDirection(_ isIn: Bool) {
        setKind(isIn ? .cashIn : .cashOut)
    }

    /// Picking a category selects its first sub-category, so the pair is always valid.
    public func selectCategory(_ category: CashflowCategory) {
        self.category = category
        subCategory = category.subCategories.first ?? .unknown
    }

    public func selectSubCategory(_ subCategory: CashflowSubCategory) {
        guard category.subCategories.contains(subCategory) else { return }
        self.subCategory = subCategory
    }

    public var amount: Double { Double(amountText) ?? 0 }
    public var particulars: String {
        let base: String
        switch kind {
        case .cashIn: base = "Cash in"
        case .cashOut: base = subCategory == .general ? category.rawValue : subCategory.rawValue
        case .transfer: base = "Transfer \(fromAccount?.name ?? "?") → \(toAccount?.name ?? "?")"
        }
        return note.isEmpty ? base : "\(base) · \(note)"
    }

    public var canSave: Bool {
        guard amount > 0 else { return false }
        guard isTransfer else { return true }
        return fromAccount != nil && toAccount != nil && fromAccountId != toAccountId
    }

    public func save() async -> Bool {
        guard canSave else { return false }
        do {
            if isTransfer, let from = fromAccount, let to = toAccount {
                // One entry for the whole transfer, with both account ids.
                try await money.addTransfer(id: pendingTransferId, amount: amount, from: from, to: to,
                                            particulars: particulars, at: date, by: actorId)
                pendingTransferId = UUID().uuidString
            } else {
                try await money.addCashEntry(isIn: isIn, amount: amount, category: category, subCategory: subCategory,
                                             account: selectedAccount, particulars: particulars, at: date, by: actorId)
            }
            analyticsService.log(.cashEntryAdded(kind: kind.rawValue, category: category.rawValue, value: amount))
            return true
        } catch {
            reportFailure("money.saveEntry", error)
            errorMessage = "Couldn't save the entry."
            return false
        }
    }
}

// MARK: - Edit cash entry

/// Edits or soft-deletes one cash book entry from the day screen, including entries made by the legacy app.
/// Keeps the entry's id, date, category and person; only what the user changes is rewritten.
@MainActor
@Observable
public final class CashEntryEditViewModel {
    public var isIn = false
    public var amountText = ""
    public var particulars = ""
    public private(set) var category: CashflowCategory = .unknown
    public private(set) var subCategory: CashflowSubCategory = .unknown
    public private(set) var selectedAccountId: String?
    /// A transfer entry (one entry with both account ids) edits its two accounts instead of a direction.
    public private(set) var isTransfer = false
    public private(set) var fromAccountId: String?
    public private(set) var toAccountId: String?
    public var isSaving = false
    public var errorMessage: String?
    public private(set) var isLoaded = false

    private let entryId: String
    private let cashflowRepository: CashflowTransactionRepositoryProtocol
    private let money: MoneyRepositoryProtocol
    private let actorId: String
    private let loadAccounts: @Sendable () async throws -> [Account]
    private var original: CashflowTransaction?
    private var orgAccounts: [Account] = []
    /// The account the entry had when opened, so an untouched account is never rewritten.
    private var originalAccountId: String?
    private var originalFromId: String?
    private var originalToId: String?

    private let analyticsService: AnalyticsServicing

    public init(entryId: String, cashflowRepository: CashflowTransactionRepositoryProtocol,
                money: MoneyRepositoryProtocol, actorId: String, loadAccounts: @escaping @Sendable () async throws -> [Account] = { [] },
                analyticsService: AnalyticsServicing = NoOpAnalyticsService()) {
        self.entryId = entryId
        self.cashflowRepository = cashflowRepository
        self.money = money
        self.actorId = actorId
        self.loadAccounts = loadAccounts
        self.analyticsService = analyticsService
    }

    /// Cash in goes to an account, cash out comes from one.
    public var accountTitle: String { isIn ? "To account" : "From account" }

    /// The organization's accounts, plus the entry's own account when it isn't one of them (an old or legacy id),
    /// so the current choice stays visible and keepable.
    public var accounts: [Account] {
        let type: AccountType = original?.paymentMode == .cash ? .cash : .bank
        var result = orgAccounts
        for id in [originalAccountId, originalFromId, originalToId].compactMap({ $0 })
        where !result.contains(where: { $0.id == id }) {
            result.append(Account(id: id, name: "Original account", type: type, currentBalance: 0))
        }
        return result
    }

    public func selectAccount(_ id: String) {
        guard accounts.contains(where: { $0.id == id }) else { return }
        selectedAccountId = id
    }

    public func selectFromAccount(_ id: String) {
        guard accounts.contains(where: { $0.id == id }) else { return }
        fromAccountId = id
        if toAccountId == id { toAccountId = accounts.first { $0.id != id }?.id }
    }

    public func selectToAccount(_ id: String) {
        guard accounts.contains(where: { $0.id == id }) else { return }
        toAccountId = id
        if fromAccountId == id { fromAccountId = accounts.first { $0.id != id }?.id }
    }

    public var amount: Double { Double(amountText) ?? 0 }
    public var canSave: Bool {
        guard isLoaded, amount > 0, !isSaving else { return false }
        return !isTransfer || (fromAccountId != nil && toAccountId != nil && fromAccountId != toAccountId)
    }
    public var date: Date? { original?.timestamp }

    public func load() async {
        guard !isLoaded else { return }
        let found = ((try? await cashflowRepository.getCashflowTransactions()) ?? []).first { $0.id == entryId }
        guard let found, !found.isDeleted else {
            errorMessage = "This entry no longer exists."
            return
        }
        original = found
        isIn = found.transactionType == .credit
        amountText = found.amount.rounded() == found.amount ? String(Int(found.amount)) : String(found.amount)
        particulars = found.particulars
        category = found.category
        subCategory = found.subCategory ?? .unknown
        orgAccounts = ((try? await loadAccounts()) ?? []).filter { !$0.isDeleted }
        // Entries made without an account id (older ones) fall back to the account matching their mode.
        let recorded = found.transactionType == .credit ? found.toAccountId : found.fromAccountId
        let derived = orgAccounts.first { $0.type == (found.paymentMode == .cash ? .cash : .bank) }?.id
            ?? orgAccounts.first { $0.type == .upi }?.id
        isTransfer = found.isTransfer
        if isTransfer {
            originalFromId = found.fromAccountId
            originalToId = found.toAccountId
            fromAccountId = originalFromId
            toAccountId = originalToId
        } else {
            originalAccountId = recorded.isEmpty ? derived : recorded
            selectedAccountId = originalAccountId
        }
        isLoaded = true
    }

    /// The categories to offer, plus the entry's own when it isn't normally selectable (an unknown or
    /// internal-transfer entry), so what it has now stays visible and keepable. Shop setup is left out because the
    /// day screen hides those entries.
    public var categories: [CashflowCategory] {
        let selectable = CashflowCategory.selectable.filter { $0 != .shopSetup }
        return selectable.contains(category) ? selectable : selectable + [category]
    }

    public var subCategories: [CashflowSubCategory] {
        let options = category.subCategories
        // The entry's current sub-category stays listed even if this category doesn't normally offer it.
        return options.contains(subCategory) ? options : options + [subCategory]
    }

    public func selectCategory(_ category: CashflowCategory) {
        guard category != self.category else { return }
        self.category = category
        subCategory = category.subCategories.first ?? .unknown
    }

    public func selectSubCategory(_ subCategory: CashflowSubCategory) {
        self.subCategory = subCategory
    }

    /// The entry with the user's changes applied. Account ids are rebuilt only when the direction or account changed.
    func editedEntry() -> CashflowTransaction? {
        guard var edited = original else { return nil }
        edited.amount = amount
        edited.particulars = particulars.trimmingCharacters(in: .whitespacesAndNewlines)
        if isTransfer {
            // A transfer keeps its category and type; only its two accounts (and the mode of the source) can change.
            if fromAccountId != originalFromId || toAccountId != originalToId,
               let from = fromAccountId, let to = toAccountId {
                edited.fromAccountId = from
                edited.toAccountId = to
                if let source = accounts.first(where: { $0.id == from }) { edited.paymentMode = source.type == .cash ? .cash : .upi }
            }
            return edited
        }
        let wasIn = edited.transactionType == .credit
        // Untouched categories keep exactly what the entry had, including values this app doesn't recognise.
        if category != original?.category { edited.category = category }
        if subCategory != (original?.subCategory ?? .unknown) { edited.subCategory = subCategory }
        if isIn != wasIn { edited.transactionType = isIn ? .credit : .debit }
        if isIn != wasIn || selectedAccountId != originalAccountId {
            // Cash in goes TO the account, cash out comes FROM it; the other side stays empty.
            let chosen = accounts.first { $0.id == selectedAccountId }
            if let chosen { edited.paymentMode = chosen.type == .cash ? .cash : .upi }
            let accountId = selectedAccountId ?? edited.paymentMode.accountId
            edited.fromAccountId = isIn ? "" : accountId
            edited.toAccountId = isIn ? accountId : ""
        }
        return edited
    }

    public func save() async -> Bool {
        guard canSave, let edited = editedEntry() else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await money.updateCashEntry(edited, by: actorId)
            analyticsService.log(.cashEntryEdited(category: edited.category.rawValue))
            return true
        } catch {
            reportFailure("money.editEntry", error)
            errorMessage = "Couldn't save the changes."
            return false
        }
    }

    public func delete() async -> Bool {
        guard let original else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await money.deleteCashEntry(original, by: actorId)
            analyticsService.log(.cashEntryDeleted(category: original.category.rawValue))
            return true
        } catch {
            reportFailure("money.deleteEntry", error)
            errorMessage = "Couldn't delete the entry."
            return false
        }
    }
}

// MARK: - Close day (85)

@MainActor
@Observable
public final class DayCloseViewModel {
    public let date: Date
    public private(set) var expected: Double = 0
    public var countedText = ""
    public var note = ""
    public var carryForward = true
    public var isSaving = false
    public var errorMessage: String?

    private let dayViewModel: CashDayViewModel
    private let money: MoneyRepositoryProtocol
    private let actorId: String
    private let actorName: String

    private let analyticsService: AnalyticsServicing

    public init(date: Date, dayViewModel: CashDayViewModel, money: MoneyRepositoryProtocol, actorId: String, actorName: String,
                analyticsService: AnalyticsServicing = NoOpAnalyticsService()) {
        self.date = date
        self.dayViewModel = dayViewModel
        self.money = money
        self.actorId = actorId
        self.actorName = actorName
        self.analyticsService = analyticsService
    }

    public func load() async {
        await dayViewModel.load()
        // Without the day's totals there is no expected closing to save, so closing stays blocked.
        guard let day = dayViewModel.day else {
            errorMessage = dayViewModel.errorMessage ?? "Couldn't work out the expected closing. Try again."
            return
        }
        errorMessage = nil
        expected = day.expectedClosing
        if countedText.isEmpty { countedText = String(Int(expected.rounded())) }
    }

    public var canClose: Bool { dayViewModel.day != nil && !countedText.isEmpty }

    public var counted: Double { Double(countedText) ?? 0 }
    public var difference: Double { counted - expected }
    public var tomorrow: Date { Calendar.current.date(byAdding: .day, value: 1, to: date) ?? date }

    public func close() async -> Bool {
        guard canClose else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await money.closeDay(DayClose(date: date, expectedCash: expected, countedCash: counted, note: note,
                                              carryForward: carryForward, closedBy: actorId, closedByName: actorName))
            analyticsService.log(.dayClosed(expected: expected, counted: counted, carryForward: carryForward))
            return true
        } catch {
            reportFailure("money.closeDay", error)
            errorMessage = "Couldn't close the day. Try again."
            return false
        }
    }
}

// MARK: - History (86)

@MainActor
@Observable
public final class CashHistoryViewModel {
    public struct Row: Identifiable, Sendable {
        public var id: String { date.dayKey }
        public let date: Date
        public let close: DayClose?
        public let hadSales: Bool
    }

    public var month = Date()
    public private(set) var rows: [Row] = []

    private let dayCloses: any OrgCollectionRepositoryProtocol<DayClose>
    private let saleRepository: SaleRepositoryProtocol
    private let money: MoneyRepositoryProtocol
    private let actorId: String

    public init(dayCloses: any OrgCollectionRepositoryProtocol<DayClose>, saleRepository: SaleRepositoryProtocol,
                money: MoneyRepositoryProtocol, actorId: String) {
        self.dayCloses = dayCloses
        self.saleRepository = saleRepository
        self.money = money
        self.actorId = actorId
    }

    /// Every day of the month up to today, newest first.
    public func load() async {
        let calendar = Calendar.current
        let closes = ((try? await dayCloses.all()) ?? []).filter { !$0.isDeleted }
        let saleDays = Set(((try? await saleRepository.getSales()) ?? []).map { $0.timestamp.dayKey })
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return }
        var days: [Row] = []
        var day = interval.start
        let today = calendar.startOfDay(for: Date())
        while day < interval.end && day <= today {
            days.append(Row(date: day, close: closes.first { $0.id == day.dayKey }, hadSales: saleDays.contains(day.dayKey)))
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        rows = days.reversed()
    }

    public var title: String { month.formatted(.dateTime.month(.wide).year()) }

    public func reopen(_ row: Row) async {
        try? await money.reopenDay(row.date, by: actorId)
        await load()
    }

    public func step(_ months: Int) async {
        guard let next = Calendar.current.date(byAdding: .month, value: months, to: month), next <= Date() else { return }
        month = next
        await load()
    }

    public var csv: String {
        var lines = ["Date,Expected,Counted,Difference,Closed by,Note"]
        for row in rows {
            if let close = row.close {
                lines.append("\(row.date.dayKey),\(Int(close.expectedCash)),\(Int(close.countedCash)),\(Int(close.difference)),\(close.closedByName),\"\(close.note)\"")
            } else {
                lines.append("\(row.date.dayKey),,,,\(row.hadSales ? "Not closed" : "Shop closed"),")
            }
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Expenses (87, 88)

@MainActor
@Observable
public final class ExpensesViewModel {
    public var month = Date()
    public private(set) var expenses: [Expense] = []

    private let repository: any OrgCollectionRepositoryProtocol<Expense>

    public init(repository: any OrgCollectionRepositoryProtocol<Expense>) {
        self.repository = repository
    }

    public func load() async {
        let all = ((try? await repository.all()) ?? []).filter { !$0.isDeleted }
        guard let interval = Calendar.current.dateInterval(of: .month, for: month) else { return }
        expenses = all.filter { interval.contains($0.date) }.sorted { $0.date > $1.date }
    }

    public var total: Double { expenses.reduce(0) { $0 + $1.amount } }

    /// Category shares for the split bar, largest first; small ones fold into Other.
    public var byCategory: [(category: ExpenseCategory, amount: Double)] {
        Dictionary(grouping: expenses, by: \.category).map { ($0.key, $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.amount > $1.amount }
    }

    public var title: String { "\(month.formatted(.dateTime.month(.wide))) · \(Money.format(total))" }

    public func step(_ months: Int) async {
        guard let next = Calendar.current.date(byAdding: .month, value: months, to: month), next <= Date() else { return }
        month = next
        await load()
    }
}

@MainActor
@Observable
public final class ExpenseFormViewModel {
    public let expenseId: String?
    public var amountText = ""
    public var title = ""
    public var category: ExpenseCategory = .electricity
    public var mode = "cash"
    public var date = Date()
    public var repeatsMonthly = false
    public var errorMessage: String?

    private var original: Expense?
    private let repository: any OrgCollectionRepositoryProtocol<Expense>
    private let money: MoneyRepositoryProtocol
    private let actorId: String
    private let analyticsService: AnalyticsServicing

    public init(expenseId: String?, repository: any OrgCollectionRepositoryProtocol<Expense>, money: MoneyRepositoryProtocol, actorId: String,
                analyticsService: AnalyticsServicing = NoOpAnalyticsService()) {
        self.expenseId = expenseId
        self.repository = repository
        self.money = money
        self.actorId = actorId
        self.analyticsService = analyticsService
    }

    public func load() async {
        guard let expenseId, let expense = try? await repository.get(id: expenseId) else { return }
        original = expense
        amountText = String(Int(expense.amount))
        title = expense.title
        category = expense.category
        mode = expense.mode
        date = expense.date
        repeatsMonthly = expense.repeatsMonthly
    }

    public var amount: Double { Double(amountText) ?? 0 }
    public var displayTitle: String { title.isEmpty ? "\(category.title) bill" : title }
    public var canSave: Bool { amount > 0 }

    public func save() async -> Bool {
        guard canSave else { return false }
        var expense = original ?? Expense(title: displayTitle, category: category, amount: amount, createdBy: actorId)
        expense.title = displayTitle
        expense.category = category
        expense.amount = amount
        expense.mode = mode
        expense.date = date
        expense.repeatsMonthly = repeatsMonthly
        expense.updatedAt = Date()
        do {
            try await money.saveExpense(expense)
            analyticsService.log(.expenseAdded(category: category.rawValue, value: amount, isNew: original == nil))
            return true
        } catch {
            reportFailure("money.saveExpense", error)
            errorMessage = "Couldn't save the expense."
            return false
        }
    }
}

// MARK: - Today's summary (89)

@MainActor
@Observable
public final class DailySummaryViewModel {
    public enum Preset: String, CaseIterable, Identifiable {
        case today = "Today", yesterday = "Yesterday", last7 = "7 days", last30 = "30 days", custom = "Custom"
        public var id: String { rawValue }
    }

    public var startDate: Date
    public var endDate: Date
    public private(set) var preset: Preset = .today
    public var date: Date { startDate }
    public var isSingleDay: Bool { Calendar.current.isDate(startDate, inSameDayAs: endDate) }
    public private(set) var sales: Double = 0
    public private(set) var bills = 0
    public private(set) var profit: Double = 0
    public private(set) var byMode: [PaymentMode: Double] = [:]
    public private(set) var duesCollected: Double = 0
    public private(set) var newCredit: Double = 0
    public private(set) var expenses: Double = 0
    public private(set) var topItem: String?
    public private(set) var isClosed = false

    private let saleRepository: SaleRepositoryProtocol
    private let inventoryRepository: InventoryItemRepositoryProtocol
    private let ledger: any OrgCollectionRepositoryProtocol<CustomerLedgerEntry>
    private let expenseRepository: any OrgCollectionRepositoryProtocol<Expense>
    private let dayCloses: any OrgCollectionRepositoryProtocol<DayClose>
    private let shopName: String

    public init(date: Date = Date(), saleRepository: SaleRepositoryProtocol, inventoryRepository: InventoryItemRepositoryProtocol,
                ledger: any OrgCollectionRepositoryProtocol<CustomerLedgerEntry>, expenseRepository: any OrgCollectionRepositoryProtocol<Expense>,
                dayCloses: any OrgCollectionRepositoryProtocol<DayClose>, shopName: String) {
        self.startDate = date
        self.endDate = date
        self.saleRepository = saleRepository
        self.inventoryRepository = inventoryRepository
        self.ledger = ledger
        self.expenseRepository = expenseRepository
        self.dayCloses = dayCloses
        self.shopName = shopName
    }

    public var rangeTitle: String {
        let format = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
        return isSingleDay ? startDate.formatted(format) : "\(startDate.formatted(format)) – \(endDate.formatted(format))"
    }

    public func select(_ preset: Preset) async {
        let calendar = Calendar.current
        let today = Date()
        self.preset = preset
        switch preset {
        case .today: startDate = today; endDate = today
        case .yesterday:
            let day = calendar.date(byAdding: .day, value: -1, to: today) ?? today
            startDate = day; endDate = day
        case .last7: startDate = calendar.date(byAdding: .day, value: -6, to: today) ?? today; endDate = today
        case .last30: startDate = calendar.date(byAdding: .day, value: -29, to: today) ?? today; endDate = today
        case .custom: break
        }
        await load()
    }

    public func load() async {
        let calendar = Calendar.current
        let from = calendar.startOfDay(for: startDate)
        let to = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: endDate)) ?? endDate
        func inRange(_ day: Date) -> Bool { day >= from && day < to }
        let daySales = ((try? await saleRepository.getSales()) ?? []).filter { !$0.isCancelled && inRange($0.timestamp) }
        let items = (try? await inventoryRepository.getInventoryItems()) ?? []
        let dayExpenses = ((try? await expenseRepository.all()) ?? []).filter { !$0.isDeleted && inRange($0.date) }
        let entries = ((try? await ledger.all()) ?? []).filter { !$0.isDeleted && inRange($0.createdAt) }
        let metrics = ShopMetrics(sales: daySales, items: items, expenses: dayExpenses)
        sales = metrics.revenue
        bills = metrics.billCount
        expenses = metrics.expenseTotal
        profit = metrics.netProfit
        byMode = metrics.byMode
        topItem = metrics.topItems.first?.name
        duesCollected = entries.filter { $0.kind == .payment }.reduce(0) { $0 - $1.amount }
        newCredit = entries.filter { $0.kind == .sale }.reduce(0) { $0 + $1.amount }
        let close = (try? await dayCloses.get(id: startDate.dayKey)) ?? nil
        isClosed = isSingleDay && close?.isDeleted == false
    }

    public var shareText: String {
        var lines = ["*\(shopName)* · \(rangeTitle)",
                     "Sales: \(Money.format(sales)) (\(bills) bills)",
                     "Profit (est.): \(Money.format(profit  ))"]
        for mode in [PaymentMode.cash, .upi, .card] where (byMode[mode] ?? 0) != 0 {
            lines.append("\(mode.title): \(Money.format(byMode[mode] ?? 0))")
        }
        lines.append("Dues collected: \(Money.format(duesCollected))")
        lines.append("New credit: \(Money.format(newCredit))")
        lines.append("Expenses: \(Money.format(expenses))")
        if let topItem { lines.append("Top item: \(topItem)") }
        return lines.joined(separator: "\n")
    }
}
