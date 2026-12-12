//
//  POSEdgeCaseTests.swift
//  ApoorvaModules
//

import Testing
import Foundation
import ApoorvaModels
import ApoorvaServices
import ApoorvaRepository
@testable import ApoorvaModules

private struct TestFailure: Error {}

private final class ThrowingSaleRepository: SaleRepositoryProtocol, @unchecked Sendable {
    var failConfirm = true
    var sales: [Sale] = []
    var confirmedHeldBillIds: [String?] = []
    func getSales() async throws -> [Sale] { sales }
    func getSale(id: String) async throws -> Sale? { sales.first { $0.id == id } }
    func saveSale(sale: Sale) async throws { sales.append(sale) }
    func updateSale(_ sale: Sale) async throws {}
    func deleteSale(id: String) async throws {}
    func markAsDeleted(id: String) async throws {}
    func confirmSale(_ sale: Sale, heldBillId: String?) async throws {
        if failConfirm { throw TestFailure() }
        confirmedHeldBillIds.append(heldBillId)
        sales.append(sale)
    }
    func cancelSale(id: String, reason: String, by staffId: String) async throws -> Sale? { nil }
    func editSale(_ sale: Sale, reason: String) async throws {}
    func sync(force: Bool) async throws {}
}

private final class ThrowingLifecycle: SaleLifecycleRepositoryProtocol, @unchecked Sendable {
    func recordEffects(of sale: Sale, by actorId: String) async throws -> [String] { throw TestFailure() }
    func cancel(saleId: String, reason: String, by actorId: String) async throws -> Sale { throw TestFailure() }
    func edit(_ edited: Sale, reason: String, by actorId: String) async throws {}
}

private final class ThrowingHeldBillRepository: HeldBillRepositoryProtocol, @unchecked Sendable {
    func getHeldBills() async throws -> [HeldBill] { [] }
    func saveHeldBill(_ heldBill: HeldBill) async throws { throw TestFailure() }
    func updateHeldBill(_ heldBill: HeldBill) async throws { throw TestFailure() }
    func deleteHeldBill(id: String) async throws {}
    func markAsDeleted(id: String) async throws {}
    func sync(force: Bool) async throws {}
}

private final class OfflineInventoryRepository: InventoryItemRepositoryProtocol, @unchecked Sendable {
    func getInventoryItems() async throws -> [InventoryItem] { throw TestFailure() }
    func saveInventoryItem(item: InventoryItem) async throws {}
    func updateInventoryItem(_ item: InventoryItem) async throws {}
    func deleteInventoryItem(id: String) async throws {}
    func markAsDeleted(id: String) async throws {}
    func sync(force: Bool) async throws { throw TestFailure() }
    func lastSyncedAt() async throws -> Date? { nil }
}

private func penItem() -> InventoryItem {
    var item = InventoryItem(id: "pen", name: "Pen", currentStock: 10)
    item.sellPrice = 100
    return item
}

@MainActor
struct CheckoutEdgeCaseTests {
    private func makeSUT(total: Double, customer: String? = nil, heldBillId: String? = nil,
                         sales: ThrowingSaleRepository = ThrowingSaleRepository(),
                         lifecycle: SaleLifecycleRepositoryProtocol = RecordingLifecycle()) -> (CheckoutViewModel, ThrowingSaleRepository) {
        let cart = PosCart(items: [CartItem(category: penItem(), mrp: total, quantity: 1)],
                           customerPhone: customer, customerName: customer == nil ? nil : "Asha")
        let users = MockUserRepository()
        users.currentUser = try? makeModuleUser()
        return (CheckoutViewModel(cart: cart, heldBillId: heldBillId, saleRepository: sales, userRepository: users, lifecycle: lifecycle),
                sales)
    }

    @Test func saveFailureSetsErrorReturnsNilAndResetsProcessing() async {
        let (vm, sales) = makeSUT(total: 100)
        #expect(await vm.confirmSale() == nil)
        #expect(vm.errorMessage != nil)
        #expect(!vm.isProcessing)
        #expect(sales.sales.isEmpty)
    }

    @Test func effectsFailureStillKeepsTheSavedSale() async {
        let sales = ThrowingSaleRepository()
        sales.failConfirm = false
        let (vm, _) = makeSUT(total: 100, sales: sales, lifecycle: ThrowingLifecycle())
        let sale = await vm.confirmSale()
        #expect(sale != nil)
        #expect(sales.sales.count == 1)
        #expect(vm.errorMessage == nil)
    }

    @Test func underpaymentIsNotSettledAndCannotConfirm() async {
        let (vm, sales) = makeSUT(total: 100)
        vm.amountTexts[.cash] = "40"
        #expect(vm.remaining == 60)
        #expect(!vm.isSettled)
        #expect(await vm.confirmSale() == nil)
        #expect(sales.sales.isEmpty)
    }

    @Test func nonCashOverpaymentIsNotSettled() {
        let (vm, _) = makeSUT(total: 100)
        vm.amountTexts[.upi] = "150"
        #expect(vm.overpaid == 50)
        #expect(!vm.isSettled)
    }

    @Test func cashOverTenderWithOtherModesRecordsOnlyTheDuePart() {
        let (vm, _) = makeSUT(total: 100)
        vm.amountTexts[.upi] = "60"
        vm.amountTexts[.cash] = "100"
        #expect(vm.payments == [.upi: 60, .cash: 40])
        #expect(vm.changeDue == 60)
        #expect(vm.isSettled)
    }

    @Test func invalidNegativeAndZeroAmountsAreIgnored() {
        let (vm, _) = makeSUT(total: 100)
        vm.amountTexts[.upi] = "abc"
        vm.amountTexts[.card] = "-5"
        vm.amountTexts[.credit] = "0"
        #expect(vm.payments == [.cash: 100])
        #expect(vm.isSettled)
    }

    @Test func withoutASessionEveryModeIsEnabled() {
        let (vm, _) = makeSUT(total: 100)
        #expect(Set(vm.enabledModes) == [.cash, .upi, .card, .credit])
    }

    @Test func creditWithACustomerSettles() async {
        let sales = ThrowingSaleRepository()
        sales.failConfirm = false
        let (vm, _) = makeSUT(total: 100, customer: "9", sales: sales)
        vm.amountTexts[.credit] = "100"
        #expect(!vm.creditNeedsCustomer)
        let sale = await vm.confirmSale()
        #expect(sale?.payments == [.credit: 100])
        #expect(sales.sales.isEmpty == false)
    }

    @Test func confirmPassesTheHeldBillIdSoItIsCleared() async {
        let sales = ThrowingSaleRepository()
        sales.failConfirm = false
        let (vm, _) = makeSUT(total: 100, heldBillId: "held-1", sales: sales)
        _ = await vm.confirmSale()
        #expect(sales.confirmedHeldBillIds == ["held-1"])
    }

    @Test func walkInNameAndStaffFallbackWithoutASession() async {
        let sales = ThrowingSaleRepository()
        sales.failConfirm = false
        let (vm, _) = makeSUT(total: 100, sales: sales)
        let sale = await vm.confirmSale()
        #expect(sale?.customerName == "Walk-in")
        #expect(sale?.billNumber == nil)
        #expect(sale?.staffId.isEmpty == false)
    }
}

@MainActor
struct POSCartEdgeCaseTests {
    private func makeSUT(held: HeldBillRepositoryProtocol = MockPOSHeldBillRepository(),
                         inventory: InventoryItemRepositoryProtocol = MockPOSInventoryRepository()) -> POSViewModel {
        POSViewModel(inventoryRepository: inventory, heldBillRepository: held)
    }

    @Test func holdingAnEmptyCartDoesNothing() async {
        let held = MockPOSHeldBillRepository()
        let vm = makeSUT(held: held)
        await vm.holdCurrentBill()
        #expect(held.calls.isEmpty)
    }

    @Test func holdSavesThenClearsTheCart() async {
        let held = MockPOSHeldBillRepository()
        let vm = makeSUT(held: held)
        vm.addOrUpdate(makeCartItem())
        await vm.holdCurrentBill()
        #expect(held.calls == ["save"])
        #expect(vm.cart.items.isEmpty)
    }

    @Test func holdingAResumedBillUpdatesInsteadOfSaving() async {
        let held = MockPOSHeldBillRepository()
        let vm = makeSUT(held: held)
        let bill = HeldBill(id: "h1", customerName: "", customerPhone: "", items: [makeCartItem()], total: 180)
        vm.resume(heldBill: bill)
        #expect(vm.activeHeldBillId == "h1")
        #expect(vm.cart.customerPhone == nil)
        await vm.holdCurrentBill()
        #expect(held.calls == ["update"])
    }

    @Test func holdFailureKeepsTheCartAndShowsAnError() async {
        let vm = makeSUT(held: ThrowingHeldBillRepository())
        vm.addOrUpdate(makeCartItem())
        await vm.holdCurrentBill()
        #expect(vm.errorMessage != nil)
        #expect(vm.cart.items.count == 1)
        #expect(!vm.isHolding)
    }

    @Test func decrementReducesThenRemovesTheLine() {
        let vm = makeSUT()
        let pen = penItem()
        vm.addOne(pen)
        vm.addOne(pen)
        vm.decrement(pen)
        #expect(vm.quantity(of: pen) == 1)
        vm.decrement(pen)
        #expect(vm.cart.items.isEmpty)
    }

    @Test func decrementOnAnItemNotInTheCartIsANoOp() {
        let vm = makeSUT()
        vm.decrement(penItem())
        #expect(vm.cart.items.isEmpty)
    }

    @Test func clearCartEmptiesItemsAndTotal() {
        let vm = makeSUT()
        vm.addOne(penItem())
        vm.clearCart()
        #expect(vm.cart.items.isEmpty)
        #expect(vm.totalPayable == 0)
    }

    @Test func prepareDataFailureLeavesTheListEmptyWithoutCrashing() async {
        let vm = makeSUT(inventory: OfflineInventoryRepository())
        await vm.prepareData()
        #expect(vm.visibleItems.isEmpty)
    }
}
