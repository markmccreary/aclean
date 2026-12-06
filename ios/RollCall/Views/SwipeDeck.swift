import AVFoundation
import Photos
import SwiftUI

/// A request from the buttons under the deck to throw the top card.
struct SwipeCommand: Equatable {
    let decision: Decision
    let token = UUID()
}

/// The stack of cards. The top card follows the finger; past the threshold a
/// release throws it right (keep) or left (delete).
struct SwipeDeck: View {
    /// The top card first, then the next one or two underneath.
    let assets: [PHAsset]
    @Binding var command: SwipeCommand?
    let onDecide: (PHAsset, Decision) -> Void

    @State private var offset: CGSize = .zero
    @State private var isFlying = false
    @State private var armed: Decision?
    /// Width of the deck, kept current through folds and rotations so a
    /// thrown card always clears the screen.
    @State private var deckWidth: CGFloat = 400

    private let threshold: CGFloat = 110

    var body: some View {
        GeometryReader { geo in
            // Photo-card proportions on any screen: on a wide one (iPhone Duo
            // open, or turned sideways) the card doesn't stretch to fill it.
            let cardHeight = geo.size.height - 36
            let cardSize = CGSize(width: min(geo.size.width - 32, cardHeight * 0.8), height: cardHeight)
            ZStack {
                ForEach(layers, id: \.asset.localIdentifier) { layer in
                    let index = layer.index
                    let asset = layer.asset
                    let isTop = index == 0
                    AssetCard(asset: asset, size: cardSize, isTop: isTop)
                        .overlay { if isTop { StampOverlay(dx: offset.width, threshold: threshold) } }
                        .scaleEffect(scale(for: index))
                        // Tilt first, around the card's own bottom edge, then move it.
                        // The other order swings the card in an arc around the spot
                        // it started from, so it dips and rises as it flies off.
                        .rotationEffect(.degrees(isTop ? tilt : 0), anchor: .bottom)
                        .offset(y: lift(for: index))
                        .offset(isTop ? offset : .zero)
                        .gesture(drag, including: isTop ? .all : .subviews)
                        .allowsHitTesting(isTop)
                        .zIndex(Double(assets.count - index))
                        .accessibilityElement(children: .contain)
                        .accessibilityHidden(!isTop)   // only the top card is there to act on
                        .accessibilityAddTraits(isTop ? .isSelected : [])
                        .accessibilityAction(named: "Keep") { if isTop { fly(.keep) } }
                        .accessibilityAction(named: "Delete") { if isTop { fly(.delete) } }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .onChange(of: geo.size.width, initial: true) { _, width in deckWidth = width }
        }
        .sensoryFeedback(trigger: armed) { _, new in
            new == nil ? nil : SensoryFeedback.impact(weight: .light)
        }
        #if DEBUG
        // Screenshot hook for CI: `-rcDrag left` or `-rcDrag right` shows the
        // top card mid-drag. (A value starting with "-" would read as a flag.)
        .onAppear {
            switch UserDefaults.standard.string(forKey: "rcDrag") {
            case "left": offset = CGSize(width: -130, height: 8)
            case "right": offset = CGSize(width: 130, height: 8)
            default: break
            }
        }
        #endif
        .onChange(of: command) { _, new in
            guard let new else { return }
            command = nil
            fly(new.decision)
        }
    }

    private struct Layer {
        let index: Int
        let asset: PHAsset
    }

    /// Bottom card first, so the top card is drawn last.
    private var layers: [Layer] {
        assets.enumerated().map { Layer(index: $0.offset, asset: $0.element) }.reversed()
    }

    /// How far the top card is toward a decision, 0 to 1.
    private var pull: CGFloat {
        min(1, abs(offset.width) / threshold)
    }

    /// Up to 15 degrees, so a card thrown off the screen doesn't spin.
    private var tilt: Double {
        Double(max(-15, min(15, offset.width / 20)))
    }

    private func scale(for index: Int) -> CGFloat {
        switch index {
        case 0: 1
        case 1: 0.94 + 0.06 * pull
        default: 0.88 + 0.06 * pull
        }
    }

    private func lift(for index: Int) -> CGFloat {
        switch index {
        case 0: 0
        case 1: 18 - 18 * pull
        default: 36 - 18 * pull
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard !isFlying else { return }
                offset = value.translation
                let w = value.translation.width
                let next: Decision? = w > threshold ? .keep : (w < -threshold ? .delete : nil)
                if next != armed { armed = next }
            }
            .onEnded { value in
                guard !isFlying else { return }
                let w = value.translation.width
                let flung = value.predictedEndTranslation.width
                if w > threshold || flung > threshold * 2.5 {
                    fly(.keep)
                } else if w < -threshold || flung < -threshold * 2.5 {
                    fly(.delete)
                } else {
                    armed = nil
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { offset = .zero }
                }
            }
    }

    private func fly(_ decision: Decision) {
        guard let top = assets.first, !isFlying else { return }
        isFlying = true
        // Far enough to clear the screen even tilted, and no further, so the
        // throw is over (and the next card ready) as soon as it's out of sight.
        let reach = max(520, deckWidth)
        let x: CGFloat = decision == .keep ? reach : -reach
        // Carry on in the direction the finger was going, at full speed from
        // the start: an ease-in would stall the card for a moment on release.
        let travel = abs(offset.width) > 1 ? x / offset.width : 0
        let y = max(-300, min(300, offset.height * max(1, travel)))
        withAnimation(.easeOut(duration: 0.2)) {
            offset = CGSize(width: x, height: y)
        } completion: {
            // One step, no animation. Once the card is off screen the cards
            // underneath already sit where they belong (they rose with the
            // drag), so moving them up the stack changes nothing on screen.
            // Resetting the drag on its own first would drop the next card
            // back a size for a frame, and it would then grow back: a bounce.
            var settle = Transaction()
            settle.disablesAnimations = true
            withTransaction(settle) {
                offset = .zero
                armed = nil
                onDecide(top, decision)
            }
            isFlying = false
        }
    }
}

/// "KEEP" and "DELETE" stamps that fade in as the card is dragged.
private struct StampOverlay: View {
    let dx: CGFloat
    let threshold: CGFloat

    var body: some View {
        let amount = min(1, abs(dx) / threshold)
        ZStack {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .fill((dx > 0 ? Theme.keep : Theme.delete).opacity(0.22 * amount))
            VStack {
                HStack {
                    if dx > 0 {
                        Stamp(text: "KEEP", color: Theme.keep, angle: -12)
                        Spacer()
                    } else if dx < 0 {
                        Spacer()
                        Stamp(text: "DELETE", color: Theme.delete, angle: 12)
                    }
                }
                Spacer()
            }
            .padding(28)
            .opacity(amount)
        }
        .allowsHitTesting(false)
    }
}

private struct Stamp: View {
    let text: String
    let color: Color
    let angle: Double

    var body: some View {
        Text(text)
            .font(.system(size: 34, weight: .heavy, design: .rounded))
            .tracking(2)
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(color, lineWidth: 4))
            .rotationEffect(.degrees(angle))
    }
}

/// One photo or video on a card: the picture fitted whole over a blurred copy of itself.
struct AssetCard: View {
    let asset: PHAsset
    let size: CGSize
    let isTop: Bool

    @Environment(\.displayScale) private var displayScale
    @State private var player: AVPlayer?
    @State private var isPlaying = false
    /// Set once the user taps the heart; until then, what Photos says.
    @State private var favorite: Bool?

    private var isFavorite: Bool { favorite ?? asset.isFavorite }

    var body: some View {
        let pixels = CGSize(width: size.width * displayScale, height: size.height * displayScale)
        AssetImage(asset: asset, pixels: pixels) { image in
            ZStack {
                Rectangle().fill(Color(white: 0.08))
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                        .blur(radius: 36, opaque: true)
                        .scaleEffect(1.25)
                        .opacity(0.6)
                        .clipped()
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: size.width, height: size.height)
                        .transition(.opacity)
                } else {
                    ProgressView().tint(.white)
                }
                if let player, isPlaying {
                    PlayerSurface(player: player)
                        .frame(width: size.width, height: size.height)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .bottom) { caption }
        .overlay { if asset.mediaType == .video && !isPlaying { playBadge } }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .shadow(color: .black.opacity(isTop ? 0.28 : 0.12), radius: isTop ? 18 : 8, y: isTop ? 10 : 4)
        .contentShape(Rectangle())
        .onTapGesture { if asset.mediaType == .video { Task { await togglePlay() } } }
        .onChange(of: isTop) { _, top in if !top { stop() } }
        .onDisappear { stop() }
    }

    private var caption: some View {
        HStack(spacing: 8) {
            if let date = asset.creationDate {
                Text(date.formatted(.dateTime.month(.abbreviated).day().year().hour().minute()))
            }
            Spacer(minLength: 4)
            if asset.isScreenshot { Image(systemName: "camera.viewfinder").accessibilityLabel("Screenshot") }
            if asset.isLivePhoto { Image(systemName: "livephoto").accessibilityLabel("Live Photo") }
            if asset.mediaType == .video { Text(asset.durationText).monospacedDigit() }
            favoriteButton
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.top, 36)
        .padding(.bottom, 6)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom))
    }

    /// Bottom right, under the thumb: favorite or unfavorite in Photos.
    /// Favoriting doesn't count as keeping; the swipe still decides.
    private var favoriteButton: some View {
        Button(action: toggleFavorite) {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(isFavorite ? Theme.favorite : .white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .sensoryFeedback(.impact(weight: .medium), trigger: favorite)
        .accessibilityLabel(isFavorite ? "Remove from Favorites" : "Favorite")
    }

    private func toggleFavorite() {
        let new = !isFavorite
        favorite = new
        let target = asset
        Task {
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest(for: target).isFavorite = new
                }
            } catch {
                favorite = !new
            }
        }
    }

    private var playBadge: some View {
        Image(systemName: "play.fill")
            .font(.system(size: 30, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 72, height: 72)
            .background(.ultraThinMaterial, in: Circle())
            .accessibilityLabel("Play video")
    }

    private func togglePlay() async {
        if isPlaying {
            player?.pause()
            isPlaying = false
            return
        }
        if player == nil {
            guard let item = await PhotoImages.shared.playerItem(for: asset) else { return }
            player = AVPlayer(playerItem: item)
        }
        player?.play()
        isPlaying = true
    }

    private func stop() {
        player?.pause()
        isPlaying = false
    }
}
