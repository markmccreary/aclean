import Foundation

/// A calendar month, the unit the camera roll is sorted into.
struct MonthKey: Hashable, Codable, Comparable, Identifiable {
    let year: Int
    let month: Int

    var id: String { String(format: "%04d-%02d", year, month) }

    static func < (lhs: MonthKey, rhs: MonthKey) -> Bool {
        (lhs.year, lhs.month) < (rhs.year, rhs.month)
    }

    /// "March", or "Undated" for photos with no creation date.
    var monthName: String {
        guard year > 0, (1...12).contains(month) else { return "Undated" }
        return Self.formatter.standaloneMonthSymbols[month - 1]
    }

    /// "March 2026".
    var title: String {
        guard year > 0 else { return "Undated" }
        return "\(monthName) \(year)"
    }

    private static let formatter = DateFormatter()
}

extension MonthKey {
    /// The month a photo was taken in; "Undated" when it has no date.
    init(date: Date?) {
        guard let date else { self.init(year: 0, month: 0); return }
        let c = Calendar.current.dateComponents([.year, .month], from: date)
        self.init(year: c.year ?? 0, month: c.month ?? 0)
    }
}

/// What the user decided about one photo or video.
enum Decision: String, Codable {
    case keep
    case delete
}

/// Where a month list's photos come from: the whole library, one of iOS's
/// built-in collections (Screenshots, Videos, Favorites...), or a user album.
enum PhotoSource: Hashable {
    case library
    case smart(Int)       // PHAssetCollectionSubtype raw value
    case album(String)    // PHAssetCollection local identifier
}

/// A screen in a navigation stack.
enum Route: Hashable {
    case source(PhotoSource, title: String)
    case month(PhotoSource, MonthKey)
}

/// One month of the library: the identifiers of its assets, oldest first.
struct MonthBucket: Identifiable, Hashable {
    let key: MonthKey
    let ids: [String]
    var id: MonthKey { key }
}

/// How far the user has got through a month.
struct MonthProgress {
    var total = 0
    var decided = 0
    var pendingDelete = 0

    var remaining: Int { total - decided }
    var fraction: Double { total == 0 ? 0 : Double(decided) / Double(total) }
    /// Every item decided and nothing waiting to be deleted.
    var isDone: Bool { total > 0 && decided == total && pendingDelete == 0 }
}
