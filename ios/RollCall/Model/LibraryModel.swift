import Photos
import SwiftUI
import Observation

/// The photo library, read through PhotoKit. Everything happens on the device;
/// PhotoKit is only asked for what's already on the phone unless the user turns
/// on iCloud downloads in Settings.
@MainActor
@Observable
final class LibraryModel {
    private(set) var status: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    /// Goes up whenever Photos reports a change, so album lists can refresh.
    private(set) var revision = 0

    @ObservationIgnored private var observer: LibraryObserver?
    @ObservationIgnored private var changeTask: Task<Void, Never>?
    @ObservationIgnored private var sources: [PhotoSource: SourceModel] = [:]

    var canRead: Bool { status == .authorized || status == .limited }

    /// The whole camera roll, sorted into months. The Library tab shows it,
    /// and the stats count against it.
    var everything: SourceModel { model(for: .library) }

    func start() async {
        refreshStatus()
        guard canRead else { return }
        registerObserverIfNeeded()
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "rcSeedAlbums") { await DebugSeed.run() }
        #endif
        await everything.reload()
    }

    func requestAccess() async {
        status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        if canRead {
            registerObserverIfNeeded()
            await everything.reload()
        }
    }

    func refreshStatus() {
        let wasReadable = canRead
        status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if canRead && !wasReadable {
            registerObserverIfNeeded()
            libraryChanged()
        }
    }

    /// One month index per source, kept so going back and forth is instant.
    func model(for source: PhotoSource) -> SourceModel {
        if let existing = sources[source] { return existing }
        let created = SourceModel(source: source)
        sources[source] = created
        return created
    }

    /// Assets for these identifiers, in the same order.
    func assets(for ids: [String]) -> [PHAsset] {
        guard !ids.isEmpty else { return [] }
        let result = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        var byID: [String: PHAsset] = [:]
        byID.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in byID[asset.localIdentifier] = asset }
        return ids.compactMap { byID[$0] }
    }

    /// Moves these assets to Recently Deleted. iOS asks the user to confirm.
    func delete(_ assets: [PHAsset]) async throws {
        let targets = assets as NSArray
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(targets)
        }
    }

    private func libraryChanged() {
        changeTask?.cancel()
        changeTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard let self, !Task.isCancelled else { return }
            self.revision += 1
            for model in self.sources.values where model.hasLoaded || model.source == .library {
                await model.reload()
            }
        }
    }

    private func registerObserverIfNeeded() {
        guard observer == nil else { return }
        let observer = LibraryObserver { [weak self] in
            Task { @MainActor in self?.libraryChanged() }
        }
        PHPhotoLibrary.shared().register(observer)
        self.observer = observer
    }
}

/// The months of one source: the library, a built-in collection or an album.
@MainActor
@Observable
final class SourceModel {
    let source: PhotoSource
    /// Newest month first.
    private(set) var months: [MonthBucket] = []
    private(set) var isLoading = false
    private(set) var hasLoaded = false

    init(source: PhotoSource) {
        self.source = source
    }

    var total: Int { months.reduce(0) { $0 + $1.ids.count } }

    func bucket(for key: MonthKey) -> MonthBucket? {
        months.first { $0.key == key }
    }

    /// The month after this one in the list, which is the next older month.
    func month(after key: MonthKey) -> MonthBucket? {
        guard let i = months.firstIndex(where: { $0.key == key }), i + 1 < months.count else { return nil }
        return months[i + 1]
    }

    func loadIfNeeded() async {
        if !hasLoaded && !isLoading { await reload() }
    }

    func reload() async {
        isLoading = true
        let source = self.source
        months = await Task.detached(priority: .userInitiated) {
            PhotoQueries.buckets(for: source)
        }.value
        hasLoaded = true
        isLoading = false
    }
}

/// PhotoKit fetches, safe to run off the main thread.
enum PhotoQueries {
    /// Photos and videos, newest first.
    static func options() -> PHFetchOptions {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "mediaType == %d || mediaType == %d",
                                        PHAssetMediaType.image.rawValue,
                                        PHAssetMediaType.video.rawValue)
        return options
    }

    static func collection(for source: PhotoSource) -> PHAssetCollection? {
        switch source {
        case .library:
            return nil
        case .smart(let raw):
            guard let subtype = PHAssetCollectionSubtype(rawValue: raw) else { return nil }
            return PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: subtype, options: nil).firstObject
        case .album(let id):
            return PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
        }
    }

    static func assets(in source: PhotoSource) -> PHFetchResult<PHAsset>? {
        if source == .library { return PHAsset.fetchAssets(with: options()) }
        guard let collection = collection(for: source) else { return nil }
        return PHAsset.fetchAssets(in: collection, options: options())
    }

    /// Bytes these assets take on the device, counted by reading each file
    /// through PhotoKit's public resource API (iOS offers no size property).
    /// Local files only: anything stored only in iCloud counts as zero.
    static func byteSize(of assets: [PHAsset]) async -> Int64 {
        let manager = PHAssetResourceManager.default()
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = false
        var total: Int64 = 0
        for asset in assets {
            for resource in PHAssetResource.assetResources(for: asset) {
                total += await withCheckedContinuation { (done: CheckedContinuation<Int64, Never>) in
                    let counter = ByteCounter()
                    manager.requestData(for: resource, options: options) { chunk in
                        counter.add(chunk.count)
                    } completionHandler: { error in
                        done.resume(returning: error == nil ? counter.total : 0)
                    }
                }
            }
        }
        return total
    }

    static func buckets(for source: PhotoSource) -> [MonthBucket] {
        guard let result = assets(in: source) else { return [] }
        let calendar = Calendar.current
        var order: [MonthKey] = []
        var groups: [MonthKey: [String]] = [:]
        result.enumerateObjects { asset, _, _ in
            var key = MonthKey(year: 0, month: 0)
            if let date = asset.creationDate {
                let c = calendar.dateComponents([.year, .month], from: date)
                key = MonthKey(year: c.year ?? 0, month: c.month ?? 0)
            }
            if groups[key] == nil {
                order.append(key)
                groups[key] = []
            }
            groups[key]!.append(asset.localIdentifier)
        }
        // Newest month first; inside a month, oldest first, the order they were taken.
        return order.map { MonthBucket(key: $0, ids: groups[$0]!.reversed()) }
    }
}

/// Adds up chunk sizes as PhotoKit streams a file.
private final class ByteCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count: Int64 = 0
    func add(_ n: Int) { lock.lock(); count += Int64(n); lock.unlock() }
    var total: Int64 { lock.lock(); defer { lock.unlock() }; return count }
}

private final class LibraryObserver: NSObject, PHPhotoLibraryChangeObserver {
    private let onChange: () -> Void

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
    }

    func photoLibraryDidChange(_ changeInstance: PHChange) {
        onChange()
    }
}

#if DEBUG
/// CI only (`-rcSeedAlbums YES`): makes a "Road trip" album and a few
/// favorites from the sample photos, so the Albums tab has something to show.
enum DebugSeed {
    static func run() async {
        let existing = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        var found = false
        existing.enumerateObjects { c, _, _ in if c.localizedTitle == "Road trip" { found = true } }
        guard !found else { return }
        let recent = PHAsset.fetchAssets(with: PhotoQueries.options())
        var picks: [PHAsset] = []
        recent.enumerateObjects { asset, i, stop in
            picks.append(asset)
            if i >= 7 { stop.pointee = true }
        }
        let album = picks as NSArray
        let favorites = Array(picks.prefix(3))
        try? await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: "Road trip").addAssets(album)
            for asset in favorites { PHAssetChangeRequest(for: asset).isFavorite = true }
        }
    }
}
#endif
