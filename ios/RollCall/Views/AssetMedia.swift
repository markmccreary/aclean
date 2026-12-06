import AVFoundation
import Photos
import SwiftUI
import UIKit

/// Shared image requests, with a cache warmed ahead of the swipe deck.
@MainActor
final class PhotoImages {
    static let shared = PhotoImages()
    nonisolated static let allowICloudKey = "allowICloud"

    let manager = PHCachingImageManager()

    private var allowNetwork: Bool {
        UserDefaults.standard.bool(forKey: Self.allowICloudKey)
    }

    private func options() -> PHImageRequestOptions {
        let o = PHImageRequestOptions()
        o.deliveryMode = .opportunistic
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = allowNetwork
        return o
    }

    /// The handler may run twice: a quick low-quality image, then the real one.
    @discardableResult
    func request(_ asset: PHAsset, pixels: CGSize, handler: @escaping (UIImage?) -> Void) -> PHImageRequestID {
        manager.requestImage(for: asset, targetSize: pixels, contentMode: .aspectFit, options: options()) { image, _ in
            handler(image)
        }
    }

    func cancel(_ id: PHImageRequestID) {
        manager.cancelImageRequest(id)
    }

    func preheat(_ assets: [PHAsset], pixels: CGSize) {
        guard !assets.isEmpty else { return }
        manager.startCachingImages(for: assets, targetSize: pixels, contentMode: .aspectFit, options: options())
    }

    func playerItem(for asset: PHAsset) async -> AVPlayerItem? {
        let o = PHVideoRequestOptions()
        o.isNetworkAccessAllowed = allowNetwork
        o.deliveryMode = .automatic
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestPlayerItem(forVideo: asset, options: o) { item, _ in
                continuation.resume(returning: item)
            }
        }
    }
}

/// Loads one asset's image and hands it to `content`.
struct AssetImage<Content: View>: View {
    let asset: PHAsset
    let pixels: CGSize
    @ViewBuilder let content: (UIImage?) -> Content

    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID?

    var body: some View {
        content(image)
            .onAppear {
                guard requestID == nil else { return }
                requestID = PhotoImages.shared.request(asset, pixels: pixels) { loaded in
                    if let loaded { image = loaded }
                }
            }
            .onDisappear {
                if let requestID { PhotoImages.shared.cancel(requestID) }
                requestID = nil
            }
    }
}

/// A square thumbnail for grids.
struct Thumbnail: View {
    let asset: PHAsset
    @Environment(\.displayScale) private var scale

    var body: some View {
        Color(.secondarySystemFill)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                AssetImage(asset: asset, pixels: CGSize(width: 130 * scale, height: 130 * scale)) { image in
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    }
                }
            }
            .clipped()
    }
}

/// Plays a video without system controls, so the card's swipe gesture keeps working.
struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: PlayerUIView, context: Context) {
        uiView.playerLayer.player = player
    }

    final class PlayerUIView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

extension PHAsset {
    var isScreenshot: Bool { mediaSubtypes.contains(.photoScreenshot) }
    var isLivePhoto: Bool { mediaSubtypes.contains(.photoLive) }

    var durationText: String {
        let total = Int(duration.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
