import Photos
import SwiftUI

/// Swiping through one month, or through a whole album when `albumTitle` is
/// set. In Continuous mode a month's photos are followed by the next older
/// month's without stopping, all the way to the oldest.
struct MonthSessionView: View {
    let model: SourceModel
    let key: MonthKey
    @Binding var path: [Route]
    /// Set for an album: every item in it, no months.
    var albumTitle: String? = nil

    @Environment(LibraryModel.self) private var library
    @Environment(DecisionStore.self) private var store
    @Environment(\.displayScale) private var displayScale
    @AppStorage("continuous") private var continuous = false

    @State private var queue: [PHAsset] = []
    @State private var position = 0
    @State private var history: [Step] = []
    @State private var loaded = false
    @State private var command: SwipeCommand?
    @State private var showReview = false
    @State private var justDeleted = 0
    /// Months whose photos are in the queue, in order. One unless continuous.
    @State private var loadedKeys: [MonthKey] = []

    private struct Step {
        let id: String
        let previous: Decision?
    }

    /// The month of the card on top, which changes as Continuous mode moves on.
    private var currentKey: MonthKey {
        if position < queue.count { return MonthKey(date: queue[position].creationDate) }
        return loadedKeys.last ?? key
    }

    private var isAlbum: Bool { albumTitle != nil }

    /// Every item in the album, newest month first.
    private var albumIDs: [String] { model.months.flatMap(\.ids) }

    private var bucket: MonthBucket? {
        isAlbum ? MonthBucket(key: key, ids: albumIDs) : model.bucket(for: currentKey)
    }

    private var progress: MonthProgress {
        store.progress(for: bucket?.ids ?? [])
    }

    /// Everything this session has gone through, for the Review button.
    private var sessionIDs: [String] {
        if isAlbum { return albumIDs }
        let keys = loadedKeys.isEmpty ? [key] : loadedKeys
        return keys.flatMap { model.bucket(for: $0)?.ids ?? [] }
    }

    private var sessionPending: Int {
        store.progress(for: sessionIDs).pendingDelete
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack {
                if !loaded {
                    ProgressView()
                } else if position >= queue.count {
                    finished
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else {
                    SwipeDeck(assets: Array(queue[position..<min(position + 3, queue.count)]),
                              command: $command,
                              onDecide: decide)
                        .padding(.top, 8)
                }
            }
            .frame(maxHeight: .infinity)
            controls
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(albumTitle ?? currentKey.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showReview = true
                } label: {
                    Text(sessionPending > 0 ? "Review \(sessionPending)" : "Review")
                        .monospacedDigit()
                }
                .disabled(sessionPending == 0)
            }
        }
        .sheet(isPresented: $showReview) {
            ReviewView(title: albumTitle ?? (loadedKeys.count > 1 ? "Review" : currentKey.title), ids: sessionIDs) { count in
                justDeleted += count
            }
        }
        .sensoryFeedback(.success, trigger: position >= queue.count && loaded && !queue.isEmpty)
        .task {
            await model.loadIfNeeded()
            if !loaded { load() }
        }
    }

    private var header: some View {
        let p = progress
        return VStack(spacing: 6) {
            ProgressView(value: p.fraction)
                .tint(Theme.accent)
            HStack {
                Text("\(p.remaining) left")
                Spacer()
                if p.pendingDelete > 0 {
                    Text("\(p.pendingDelete) to delete")
                        .foregroundStyle(Theme.delete)
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .monospacedDigit()
            if isAlbum {
                Text("Deletes from your whole library, not just this album.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var controls: some View {
        let active = loaded && position < queue.count
        return HStack(spacing: 28) {
            RoundButton(systemImage: "xmark", color: Theme.delete, size: 68, label: "Delete") {
                command = SwipeCommand(decision: .delete)
            }
            .disabled(!active)
            RoundButton(systemImage: "arrow.uturn.backward", color: .secondary, size: 52, label: "Undo") {
                undo()
            }
            .disabled(history.isEmpty)
            RoundButton(systemImage: "checkmark", color: Theme.keep, size: 68, label: "Keep") {
                command = SwipeCommand(decision: .keep)
            }
            .disabled(!active)
        }
        .padding(.vertical, 18)
    }

    @ViewBuilder private var finished: some View {
        if continuous && !isAlbum { allDone } else { monthDone }
    }

    /// Continuous mode ran out of photos: the whole camera roll is sorted.
    private var allDone: some View {
        let pending = sessionPending
        return VStack(spacing: 18) {
            Image(systemName: pending > 0 ? "tray.full" : "checkmark.seal.fill")
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(pending > 0 ? Theme.accent : Theme.keep)
            Text(pending > 0 ? "All sorted" : "All clean")
                .font(.system(.title, design: .rounded, weight: .bold))
            if pending > 0 {
                Button {
                    showReview = true
                } label: {
                    Text("Review and delete \(pending)")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.delete)
                .controlSize(.large)
                .padding(.horizontal, 32)
                .padding(.top, 8)
            }
        }
    }

    private var monthDone: some View {
        let p = progress
        let next = isAlbum ? nil : model.month(after: key)
        let name = albumTitle ?? key.monthName
        return VStack(spacing: 18) {
            Image(systemName: p.pendingDelete > 0 ? "tray.full" : "checkmark.seal.fill")
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(p.pendingDelete > 0 ? Theme.accent : Theme.keep)
                .symbolEffect(.bounce, value: p.isDone)
            Text(p.pendingDelete > 0 ? "\(name), sorted" : "\(name) is clean")
                .font(.system(.title, design: .rounded, weight: .bold))
            Text(summary(p))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 32)

            VStack(spacing: 12) {
                if p.pendingDelete > 0 {
                    Button {
                        showReview = true
                    } label: {
                        Text("Review and delete \(p.pendingDelete)")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.delete)
                } else if let next {
                    Button {
                        if !path.isEmpty { path[path.count - 1] = .month(model.source, next.key) }
                    } label: {
                        Text("On to \(next.key.title)")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button("Go through \(name) again") {
                    store.reset(bucket?.ids ?? [])
                    load()
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
            .padding(.horizontal, 32)
            .padding(.top, 8)
        }
    }

    private func summary(_ p: MonthProgress) -> String {
        if p.pendingDelete > 0 {
            return "You kept \(p.decided - p.pendingDelete) and marked \(p.pendingDelete) to delete. Nothing is gone until you review them."
        }
        if justDeleted > 0 {
            return "\(justDeleted) moved to Recently Deleted. You can still get them back there for 30 days."
        }
        return "Every photo here is one you chose to keep."
    }

    private func load() {
        let ids = isAlbum ? albumIDs : (model.bucket(for: key)?.ids ?? [])
        let undecided = ids.filter { store.decision(for: $0) == nil }
        queue = library.assets(for: undecided)
        loadedKeys = isAlbum ? [] : [key]
        position = 0
        history = []
        loaded = true
        topUp()
        preheat()
    }

    /// Continuous mode: keep at least a few cards ready by adding the next
    /// older months' undecided photos behind the current ones.
    private func topUp() {
        guard continuous && !isAlbum else { return }
        var last = loadedKeys.last ?? key
        while queue.count - position < 4, let next = model.month(after: last) {
            last = next.key
            loadedKeys.append(next.key)
            let undecided = next.ids.filter { store.decision(for: $0) == nil }
            if !undecided.isEmpty { queue.append(contentsOf: library.assets(for: undecided)) }
        }
    }

    private func decide(_ asset: PHAsset, _ decision: Decision) {
        let id = asset.localIdentifier
        history.append(Step(id: id, previous: store.decision(for: id)))
        store.set(decision, for: id)
        position += 1
        topUp()
        preheat()
    }

    private func undo() {
        guard let last = history.popLast() else { return }
        store.set(last.previous, for: last.id)
        withAnimation(.smooth(duration: 0.28)) {
            position = max(0, position - 1)
        }
    }

    private func preheat() {
        let upcoming = Array(queue.dropFirst(position).prefix(6))
        let screen = CGSize(width: 400 * displayScale, height: 700 * displayScale)
        PhotoImages.shared.preheat(upcoming, pixels: screen)
    }
}

struct RoundButton: View {
    let systemImage: String
    let color: Color
    let size: CGFloat
    let label: String
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(color)
                .frame(width: size, height: size)
                .background(Theme.raised, in: Circle())
                .shadow(color: .black.opacity(0.10), radius: 10, y: 4)
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(label)
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
