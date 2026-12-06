import Photos
import SwiftUI

/// The last look before deleting: everything marked in this month, in a grid.
/// Tapping one saves it. The button sends the rest to Recently Deleted, after
/// iOS's own confirmation.
struct ReviewView: View {
    let title: String
    let ids: [String]
    let onDeleted: (Int) -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(DecisionStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var assets: [PHAsset] = []
    @State private var isDeleting = false
    @State private var failure: String?

    private var marked: [PHAsset] {
        assets.filter { store.decision(for: $0.localIdentifier) == .delete }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if assets.isEmpty {
                    ContentUnavailableView("Nothing marked",
                                           systemImage: "checkmark.circle",
                                           description: Text("Swipe left on anything you want gone."))
                        .padding(.top, 80)
                } else {
                    Text("Tap anything you want to keep after all.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 3)], spacing: 3) {
                        ForEach(assets, id: \.localIdentifier) { asset in
                            tile(asset)
                        }
                    }
                    .padding(.horizontal, 3)
                    .padding(.bottom, 24)
                }
            }
            .safeAreaInset(edge: .bottom) { deleteBar }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Couldn't delete", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
        }
        .onAppear {
            let markedIDs = ids.filter { store.decision(for: $0) == .delete }
            assets = library.assets(for: markedIDs)
        }
    }

    private func tile(_ asset: PHAsset) -> some View {
        let id = asset.localIdentifier
        let isMarked = store.decision(for: id) == .delete
        return Button {
            withAnimation(.snappy) {
                store.set(isMarked ? .keep : .delete, for: id)
            }
        } label: {
            Thumbnail(asset: asset)
                .overlay {
                    if !isMarked {
                        Color.black.opacity(0.45)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: isMarked ? "xmark.circle.fill" : "checkmark.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, isMarked ? Theme.delete : Theme.keep)
                        .padding(6)
                }
                .overlay(alignment: .bottomLeading) {
                    if asset.mediaType == .video {
                        Text(asset.durationText)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(6)
                            .shadow(radius: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isMarked ? "Marked to delete" : "Kept")
        .accessibilityHint(isMarked ? "Tap to keep" : "Tap to delete")
        .sensoryFeedback(.selection, trigger: isMarked)
    }

    private var deleteBar: some View {
        let count = marked.count
        return Button(role: .destructive) {
            Task { await deleteMarked() }
        } label: {
            HStack {
                if isDeleting { ProgressView().tint(.white) }
                Text(count == 0 ? "Nothing to delete" : "Delete \(count) \(count == 1 ? "item" : "items")")
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.delete)
        .controlSize(.large)
        .disabled(count == 0 || isDeleting)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func deleteMarked() async {
        let targets = marked
        guard !targets.isEmpty else { return }
        isDeleting = true
        defer { isDeleting = false }
        // Measure before deleting: afterwards the files are in Recently Deleted
        // and PhotoKit no longer hands them out.
        let bytes = await Task.detached(priority: .userInitiated) {
            PhotoQueries.byteSize(of: targets)
        }.value
        do {
            try await library.delete(targets)
            store.recordDeleted(targets.map(\.localIdentifier), bytes: bytes)
            onDeleted(targets.count)
            dismiss()
        } catch {
            let ns = error as NSError
            // 3072 is PHPhotosError.userCancelled: the user said no in iOS's dialog.
            if ns.code != 3072 {
                failure = ns.localizedDescription
            }
        }
    }
}
