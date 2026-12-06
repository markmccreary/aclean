import Photos
import SwiftUI

/// Two tabs, like Photos: the whole library by month, and albums. On a wide
/// screen (iPhone Duo open) the tabs move into a sidebar.
struct MainTabs: View {
    @State private var tab = Tab.library

    enum Tab: Hashable { case library, albums }

    var body: some View {
        TabView(selection: $tab) {
            LibraryTab()
                .tabItem { Label("Library", systemImage: "photo.on.rectangle") }
                .tag(Tab.library)
            AlbumsTab()
                .tabItem { Label("Albums", systemImage: "rectangle.stack") }
                .tag(Tab.albums)
        }
        .modifier(SidebarTabPlacement())
        .tint(Theme.accent)
        #if DEBUG
        .onAppear { if UserDefaults.standard.bool(forKey: "rcAlbums") { tab = .albums } }
        #endif
    }
}

/// Apple's advice for iPhone Duo: let the tab bar become a sidebar where there's room.
private struct SidebarTabPlacement: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 27.0, *) {
            content.defaultTabBarPlacement(.sidebar)
        } else {
            content
        }
    }
}

/// Library tab: lifetime stats, then every month of the camera roll.
/// Narrow screens push a month onto a stack; wide ones (iPhone Duo open)
/// show the months and the deck side by side. Folding or unfolding keeps
/// whichever month is open.
struct LibraryTab: View {
    @Environment(LibraryModel.self) private var library
    @Environment(\.horizontalSizeClass) private var widthClass
    @State private var path: [Route] = []
    @State private var selection: Route?
    @State private var showSettings = false

    private var isWide: Bool { widthClass == .regular }

    var body: some View {
        Group {
            if isWide { split } else { stack }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .onChange(of: isWide) { _, wide in
            if wide {
                selection = path.last
            } else {
                path = selection.map { [$0] } ?? []
            }
        }
        #if DEBUG
        // Screenshot hooks for CI: `-rcOpenFirst YES` opens the newest month,
        // `-rcSettings YES` opens Settings. Debug builds only.
        .onChange(of: library.everything.hasLoaded, initial: true) { _, loaded in
            guard loaded else { return }
            let defaults = UserDefaults.standard
            if defaults.bool(forKey: "rcOpenFirst"), let first = library.everything.months.first {
                path = [.month(.library, first.key)]
                selection = .month(.library, first.key)
            }
            if defaults.bool(forKey: "rcSettings") { showSettings = true }
        }
        #endif
    }

    private var stack: some View {
        NavigationStack(path: $path) {
            months(selection: nil)
                .withRoutes(path: $path)
        }
    }

    private var split: some View {
        NavigationSplitView {
            months(selection: $selection)
        } detail: {
            if let selection {
                NavigationStack {
                    RouteView(route: selection, path: selectionPath)
                }
                .id(selection)
            } else {
                ContentUnavailableView("Pick a month", systemImage: "calendar",
                                       description: Text("Its photos show up here, ready to swipe."))
            }
        }
    }

    /// The split view's detail as a one-item path, so "On to the next month"
    /// works the same in both layouts.
    private var selectionPath: Binding<[Route]> {
        Binding(get: { selection.map { [$0] } ?? [] }, set: { selection = $0.last })
    }

    private func months(selection: Binding<Route?>?) -> some View {
        MonthList(model: library.everything, path: $path, selection: selection) {
            StatsCard(model: library.everything)
        }
        .navigationTitle("aClean")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
    }
}

extension View {
    /// Where each route in a stack leads.
    func withRoutes(path: Binding<[Route]>) -> some View {
        navigationDestination(for: Route.self) { route in
            RouteView(route: route, path: path)
        }
    }
}

struct RouteView: View {
    let route: Route
    @Binding var path: [Route]
    @Environment(LibraryModel.self) private var library

    var body: some View {
        switch route {
        case .source(let source, let title):
            // An album goes straight to swiping all of it; no months.
            MonthSessionView(model: library.model(for: source), key: MonthKey(year: 0, month: 0),
                             path: $path, albumTitle: title)
        case .month(let source, let key):
            MonthSessionView(model: library.model(for: source), key: key, path: $path)
        }
    }
}

/// The months of one source, grouped by year, newest first.
struct MonthList<Header: View>: View {
    let model: SourceModel
    @Binding var path: [Route]
    /// Set in a split view: tapping a month selects it instead of pushing it.
    var selection: Binding<Route?>? = nil
    @ViewBuilder let header: () -> Header

    @Environment(LibraryModel.self) private var library
    @Environment(\.openURL) private var openURL
    /// Years showing their months. Starts with the current year only (or the
    /// newest year, if nothing was taken this year yet).
    @State private var expanded: Set<Int> = []
    @State private var didSetExpanded = false

    var body: some View {
        Group {
            if let selection {
                List(selection: selection) { rows }
            } else {
                List { rows }
            }
        }
        .overlay { emptyState }
        .refreshable { await model.reload() }
        .task { await model.loadIfNeeded() }
        .onChange(of: model.hasLoaded, initial: true) { _, loaded in
            guard loaded, !didSetExpanded else { return }
            didSetExpanded = true
            let thisYear = Calendar.current.component(.year, from: .now)
            if years.contains(thisYear) {
                expanded = [thisYear]
            } else if let newest = years.first {
                expanded = [newest]
            }
        }
    }

    @ViewBuilder private var rows: some View {
            Section { header() }

            if library.status == .limited && model.source == .library {
                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        Label("aClean can only see the photos you picked. Allow full access in Settings to clean everything.",
                              systemImage: "exclamationmark.triangle")
                            .font(.subheadline)
                    }
                }
            }

            ForEach(years, id: \.self) { year in
                let months = model.months.filter { $0.key.year == year }
                let isOpen = expanded.contains(year)
                Section {
                    if isOpen {
                        ForEach(months) { bucket in
                            NavigationLink(value: Route.month(model.source, bucket.key)) {
                                MonthRow(bucket: bucket)
                            }
                        }
                    }
                } header: {
                    YearHeader(year: year, months: months, isOpen: isOpen) {
                        withAnimation(.snappy) {
                            if isOpen { expanded.remove(year) } else { expanded.insert(year) }
                        }
                    }
                }
            }
    }

    private var years: [Int] {
        var seen = Set<Int>()
        return model.months.map(\.key.year).filter { seen.insert($0).inserted }
    }

    @ViewBuilder private var emptyState: some View {
        if !model.hasLoaded {
            ProgressView()
        } else if model.months.isEmpty {
            ContentUnavailableView("Nothing here", systemImage: "photo.on.rectangle.angled")
        }
    }
}

/// A year's header: tap to fold or unfold its months.
private struct YearHeader: View {
    let year: Int
    let months: [MonthBucket]
    let isOpen: Bool
    let toggle: () -> Void
    @Environment(DecisionStore.self) private var store

    var body: some View {
        let done = months.filter { store.progress(for: $0.ids).isDone }.count
        Button(action: toggle) {
            HStack(alignment: .firstTextBaseline) {
                Text(year == 0 ? "Undated" : String(year))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
                Spacer()
                Text(done == months.count ? "All done" : "\(done) of \(months.count) done")
                    .font(.subheadline)
                    .foregroundStyle(done == months.count ? Theme.keep : .secondary)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .textCase(nil)
        .accessibilityLabel("\(year == 0 ? "Undated" : String(year)), \(done) of \(months.count) months done")
        .accessibilityHint(isOpen ? "Collapses the year" : "Shows the months")
    }
}

/// Lifetime numbers: space freed, items deleted, how much of the camera roll
/// has been gone through, and how many months are finished.
struct StatsCard: View {
    let model: SourceModel
    @Environment(DecisionStore.self) private var store

    var body: some View {
        let total = model.total
        let decided = model.months.reduce(0) { $0 + store.decidedCount(in: $1.ids) }
        let monthsDone = model.months.filter { store.progress(for: $0.ids).isDone }.count
        let fraction = total == 0 ? 0 : Double(decided) / Double(total)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(fraction, format: .percent.precision(.fractionLength(0)))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text("of your camera roll reviewed")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: fraction)
                .tint(Theme.accent)
            HStack(spacing: 0) {
                Stat(value: Theme.bytes(store.bytesFreed),
                     label: "freed")
                Stat(value: store.totalDeleted.formatted(), label: "deleted")
                Stat(value: "\(monthsDone) of \(model.months.count)", label: "months done")
            }
        }
        .padding(.vertical, 6)
        .animation(.smooth, value: decided)
        .accessibilityElement(children: .combine)
    }

    private struct Stat: View {
        let value: String
        let label: String

        var body: some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(.headline, design: .rounded))
                    .monospacedDigit()
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MonthRow: View {
    let bucket: MonthBucket
    @Environment(DecisionStore.self) private var store

    var body: some View {
        let p = store.progress(for: bucket.ids)
        HStack(spacing: 14) {
            ProgressRing(fraction: p.fraction, done: p.isDone)
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(bucket.key.monthName)
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .foregroundStyle(p.isDone ? .secondary : .primary)
                Text(subtitle(p))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer()
            if p.pendingDelete > 0 {
                Text("\(p.pendingDelete)")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Theme.delete, in: Capsule())
                    .accessibilityLabel("\(p.pendingDelete) to delete")
            }
        }
        .padding(.vertical, 4)
    }

    private func subtitle(_ p: MonthProgress) -> String {
        let items = "\(p.total.formatted()) \(p.total == 1 ? "item" : "items")"
        if p.isDone { return "\(items) · done" }
        if p.decided == 0 { return items }
        return "\(items) · \(p.remaining.formatted()) left"
    }
}

struct ProgressRing: View {
    let fraction: Double
    let done: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color(.tertiarySystemFill), lineWidth: 4)
            Circle()
                .trim(from: 0, to: done ? 1 : fraction)
                .stroke(done ? Theme.keep : Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if done {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(Theme.keep)
            }
        }
        .animation(.snappy, value: fraction)
        .accessibilityHidden(true)
    }
}
