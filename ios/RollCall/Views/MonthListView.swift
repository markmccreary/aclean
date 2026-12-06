import Photos
import SwiftUI

/// Two tabs, like Photos: the whole library by month, and albums.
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
        .tint(Theme.accent)
        #if DEBUG
        .onAppear { if UserDefaults.standard.bool(forKey: "rcAlbums") { tab = .albums } }
        #endif
    }
}

/// Library tab: lifetime stats, then every month of the camera roll.
struct LibraryTab: View {
    @Environment(LibraryModel.self) private var library
    @State private var path: [Route] = []
    @State private var showSettings = false

    var body: some View {
        NavigationStack(path: $path) {
            MonthList(model: library.everything, path: $path) {
                StatsCard(model: library.everything)
            }
            .navigationTitle("Alpha Clean")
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
            .withRoutes(path: $path)
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
        #if DEBUG
        // Screenshot hooks for CI: `-rcOpenFirst YES` opens the newest month,
        // `-rcSettings YES` opens Settings. Debug builds only.
        .onChange(of: library.everything.hasLoaded, initial: true) { _, loaded in
            guard loaded else { return }
            let defaults = UserDefaults.standard
            if defaults.bool(forKey: "rcOpenFirst"), let first = library.everything.months.first {
                path = [.month(.library, first.key)]
            }
            if defaults.bool(forKey: "rcSettings") { showSettings = true }
        }
        #endif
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

private struct RouteView: View {
    let route: Route
    @Binding var path: [Route]
    @Environment(LibraryModel.self) private var library

    var body: some View {
        switch route {
        case .source(let source, let title):
            MonthList(model: library.model(for: source), path: $path) {
                Text("Deleting here removes items from your whole library, not just this album.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            }
            .navigationTitle(title)
        case .month(let source, let key):
            MonthSessionView(model: library.model(for: source), key: key, path: $path)
        }
    }
}

/// The months of one source, grouped by year, newest first.
struct MonthList<Header: View>: View {
    let model: SourceModel
    @Binding var path: [Route]
    @ViewBuilder let header: () -> Header

    @Environment(LibraryModel.self) private var library
    @Environment(\.openURL) private var openURL
    /// Years showing their months. Starts with the current year only (or the
    /// newest year, if nothing was taken this year yet).
    @State private var expanded: Set<Int> = []
    @State private var didSetExpanded = false

    var body: some View {
        List {
            Section { header() }

            if library.status == .limited && model.source == .library {
                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        Label("Alpha Clean can only see the photos you picked. Allow full access in Settings to clean everything.",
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
