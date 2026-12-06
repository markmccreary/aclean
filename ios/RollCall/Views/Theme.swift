import SwiftUI

enum Theme {
    /// Warm amber, from the asset catalog so the app icon and controls agree.
    static let accent = Color("AccentColor")
    static let keep = Color(red: 0.18, green: 0.72, blue: 0.47)
    static let delete = Color(red: 0.93, green: 0.30, blue: 0.30)
    static let favorite = Color(red: 1.0, green: 0.27, blue: 0.45)
    static let background = Color(.systemGroupedBackground)
    static let raised = Color(.secondarySystemGroupedBackground)
    static let cardRadius: CGFloat = 30

    /// "0 MB", "312 MB", "2.4 GB": never "Zero KB".
    static func bytes(_ count: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = count < 1_000_000_000 ? [.useMB] : [.useGB]
        f.allowsNonnumericFormatting = false
        return f.string(fromByteCount: count)
    }
}
