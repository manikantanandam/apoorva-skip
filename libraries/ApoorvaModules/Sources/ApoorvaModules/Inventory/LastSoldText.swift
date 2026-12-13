import Foundation
import ApoorvaModels

enum LastSoldText {
    /// "Sold today", "Sold 3 days ago", "Sold 2 weeks ago"… or "Never sold" when there is no sale yet.
    static func text(for item: InventoryItem, now: Date = Date()) -> String {
        guard let date = item.lastSoldDate else { return "Never sold" }
        return "Sold " + relative(from: date, to: now)
    }

    static func relative(from date: Date, to now: Date) -> String {
        let days = max(0, Int(now.timeIntervalSince(date) / 86_400))
        if days < 1 { return "today" }
        if days < 7 { return unit(days, "day") }
        if days < 30 { return unit(days / 7, "week") }
        if days < 365 { return unit(days / 30, "month") }
        return unit(days / 365, "year")
    }

    private static func unit(_ count: Int, _ name: String) -> String {
        "\(count) \(name)\(count == 1 ? "" : "s") ago"
    }
}
