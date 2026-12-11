//
//  BillingConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `billing` group's decoded JSON object.
public struct BillingConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var create: Bool
    public var edit: Bool
    public var scanBarcode: Bool
    public var quickItem: Bool
    public var creditSales: Bool
    public var returns: Bool
    public var holdBills: Bool
    public var splitPayment: Bool
    public var staffCommission: Bool
    public var calculatorMode: Bool
    public var wholesalePrice: Bool
    public var warranty: Bool

    enum CodingKeys: String, CodingKey {
        case create
        case edit
        case scanBarcode = "scan_barcode"
        case quickItem = "quick_item"
        case creditSales = "credit_sales"
        case returns
        case holdBills = "hold_bills"
        case splitPayment = "split_payment"
        case staffCommission = "staff_commission"
        case calculatorMode = "calculator_mode"
        case wholesalePrice = "wholesale_price"
        case warranty
    }

    public static let defaultValue = BillingConfig(create: true, edit: true, scanBarcode: true, quickItem: true,
                                                     creditSales: true, returns: true, holdBills: true,
                                                     splitPayment: true, staffCommission: true, calculatorMode: true,
                                                     wholesalePrice: true, warranty: false)
}
