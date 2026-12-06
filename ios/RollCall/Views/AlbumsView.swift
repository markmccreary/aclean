import Photos
import SwiftUI

/// One album row or tile: where it leads, its name, how many items, and the
/// newest item for a thumbnail.
struct AlbumInfo: Identifiable, Hashable {
    let source: PhotoSource
    let title: String
    let count: Int
    let keyAssetID: String?
    let symbol: String
    var id: PhotoSource { source }
}

/// Albums tab, laid out like Photos: your albums as tiles, then iOS's
/// built-in collections as rows. Empty ones are left out.
struct AlbumsTab: View {
    @Environment(LibraryModel.self) private var library
    @State private var path: [Route] = []
    @State private var mine: [AlbumInfo] = []
    @State private var builtIn: [AlbumInfo] = []
    @State private var loaded = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if !mine.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionTitle("My Albums")
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                                      spacing: 18) {
                                ForEach(mine) { album in
                                    NavigationLink(value: Route.source(album.source, title: album.title)) {
                                        AlbumTile(album: album)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    if !builtIn.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            SectionTitle("Collections")
                            VStack(spacing: 0) {
                                ForEach(builtIn) { album in
                                    NavigationLink(value: Route.source(album.source, title: album.title)) {
                                        AlbumRow(album: album)
                                    }
                                    .buttonStyle(.plain)
                                    if album != builtIn.last { Divider().padding(.leading, 52) }
                                }
                            }
                            .padding(.horizontal, 14)
                            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .overlay { if !loaded { ProgressView() } }
            .navigationTitle("Albums")
            .withRoutes(path: $path)
            .refreshable { await load() }
        }
        .task(id: library.revision) { await load() }
    }

    private func load() async {
        let result = await Task.detached(priority: .userInitiated) { AlbumCatalog.load() }.value
        mine = result.mine
        builtIn = result.builtIn
        loaded = true
    }
}

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(.title2, design: .rounded, weight: .bold))
    }
}

private struct AlbumTile: View {
    let album: AlbumInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            KeyThumbnail(id: album.keyAssetID, symbol: album.symbol)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(album.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Text(album.count.formatted())
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }
}

private struct AlbumRow: View {
    let album: AlbumInfo

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: album.symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 26)
            Text(album.title)
            Spacer()
            Text(album.count.formatted())
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}

/// The album's newest item, or its symbol when it has none we can show.
private struct KeyThumbnail: View {
    let id: String?
    let symbol: String
    @Environment(LibraryModel.self) private var library

    var body: some View {
        if let id, let asset = library.assets(for: [id]).first {
            Thumbnail(asset: asset)
        } else {
            Color(.secondarySystemFill)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    Image(systemName: symbol)
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                }
        }
    }
}

/// Lists albums off the main thread.
enum AlbumCatalog {
    /// iOS's built-in collections worth cleaning, in the order Photos shows them.
    private static let builtIns: [(PHAssetCollectionSubtype, String)] = [
        (.smartAlbumFavorites, "heart"),
        (.smartAlbumRecentlyAdded, "clock"),
        (.smartAlbumScreenshots, "camera.viewfinder"),
        (.smartAlbumScreenRecordings, "record.circle"),
        (.smartAlbumVideos, "video"),
        (.smartAlbumSelfPortraits, "person.crop.square"),
        (.smartAlbumLivePhotos, "livephoto"),
        (.smartAlbumDepthEffect, "cube"),
        (.smartAlbumPanoramas, "pano"),
        (.smartAlbumBursts, "square.stack.3d.down.right"),
        (.smartAlbumSlomoVideos, "slowmo"),
        (.smartAlbumTimelapses, "timelapse"),
        (.smartAlbumLongExposures, "plusminus.circle"),
        (.smartAlbumAnimated, "square.stack.3d.forward.dottedline"),
        (.smartAlbumRAW, "r.square"),
    ]

    static func load() -> (mine: [AlbumInfo], builtIn: [AlbumInfo]) {
        var mine: [AlbumInfo] = []
        let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        albums.enumerateObjects { collection, _, _ in
            if let info = info(for: collection, source: .album(collection.localIdentifier), symbol: "rectangle.stack") {
                mine.append(info)
            }
        }
        mine.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }

        var builtIn: [AlbumInfo] = []
        for (subtype, symbol) in builtIns {
            guard let collection = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: subtype, options: nil).firstObject,
                  let info = info(for: collection, source: .smart(subtype.rawValue), symbol: symbol) else { continue }
            builtIn.append(info)
        }
        return (mine, builtIn)
    }

    private static func info(for collection: PHAssetCollection, source: PhotoSource, symbol: String) -> AlbumInfo? {
        let assets = PHAsset.fetchAssets(in: collection, options: PhotoQueries.options())
        guard assets.count > 0 else { return nil }
        return AlbumInfo(source: source,
                         title: collection.localizedTitle ?? "Album",
                         count: assets.count,
                         keyAssetID: assets.firstObject?.localIdentifier,
                         symbol: symbol)
    }
}
