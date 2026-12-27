import SwiftUI
import AVFoundation
import UIKit
import ImageIO

struct MediaView: View {
    let content: MediaContent
    var isActive = false
    var isPlaying = true
    var isMuted = true
    var fit = false
    var seekRequest: MediaSeek?
    var onProgress: ((Double) -> Void)?
    var onFinish: (() -> Void)?
    var body: some View {
        GeometryReader { geometry in
            Group {
                switch content {
                case .localImage(let url):
                    ManagedFileImage(url: url, fit: fit)
                case .imageAsset(let name):
                    Image(name).resizable().aspectRatio(contentMode: fit ? .fit : .fill)
                case .localVideo(let url):
                    LocalVideoView(url: url, isActive: isActive, isPlaying: isPlaying, isMuted: isMuted, fit: fit, seekRequest: seekRequest, onProgress: onProgress, onFinish: onFinish)
                case .placeholder(let title):
                    Palette.surface.overlay { Label(title, systemImage: "photo").font(.caption).foregroundStyle(Palette.muted) }
                }
            }.frame(width: geometry.size.width, height: geometry.size.height)
                .background(.black).clipped()
        }
    }
}
struct MediaThumbnail: View {
    let content: MediaContent
    var body: some View {
        switch content {
        case .localVideo(let url): VideoPoster(url: url)
        default: MediaView(content: content)
        }
    }
}
// Prepare only the adjacent local movie. AVPlayerItem reuses the loaded asset;
// no second player, audio session or decoder runs while scrolling.
@MainActor final class ReelPreloader: ObservableObject {
    private var assets: [AVURLAsset] = []

    func prepare(_ url: URL?) async {
        guard let url else { assets.removeAll(); return }
        if assets.last?.url == url { return }
        let asset = AVURLAsset(url: url)
        // The previous candidate can still be entering the viewport on this frame.
        assets = Array(assets.suffix(1)) + [asset]
        do {
            _ = try await asset.load(.isPlayable, .duration, .tracks)
        } catch {
            assets.removeAll { $0 === asset }
        }
    }

    func item(for url: URL) -> AVPlayerItem? {
        guard let asset = assets.last(where: { $0.url == url }) else { return nil }
        return AVPlayerItem(asset: asset)
    }
}

private struct ReelPreloaderKey: EnvironmentKey {
    static let defaultValue: ReelPreloader? = nil
}
extension EnvironmentValues {
    var reelPreloader: ReelPreloader? {
        get { self[ReelPreloaderKey.self] }
        set { self[ReelPreloaderKey.self] = newValue }
    }
}

private struct LocalVideoView: View {
    let url: URL
    let isActive: Bool
    let isPlaying: Bool
    let isMuted: Bool
    let fit: Bool
    let seekRequest: MediaSeek?
    let onProgress: ((Double) -> Void)?
    let onFinish: (() -> Void)?
    @Environment(\.reelPreloader) private var preloader
    @StateObject private var playback = LocalPlayback()
    @Environment(\.localRefresh) private var refresh
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        ZStack {
            VideoPoster(url: url, fit: fit)
            if let player = playback.player { PlayerSurface(player: player, fit: fit) }
        }.clipped()
            .onAppear { update() }
            .onChange(of: isActive) { _, _ in update() }
            .onChange(of: isPlaying) { _, _ in update() }
            .onChange(of: onFinish != nil) { _, _ in update() }
            .onChange(of: isMuted) { _, _ in update() }
            .onChange(of: seekRequest) { _, request in if let request { playback.seek(request.fraction) } }
            .onChange(of: url) { _, _ in update() }
            .onChange(of: scenePhase) { _, _ in update() }
            .onChange(of: refresh) { _, _ in
                if playback.player?.status == .failed || playback.player?.currentItem?.status == .failed {
                    playback.stop()
                    update()
                }
            }
            .onDisappear { playback.stop() }
    }
    private func update() { playback.update(url: url, preloader: preloader, active: isActive && scenePhase == .active, playing: isPlaying, muted: isMuted, onProgress: onProgress, onFinish: onFinish) }
}
@MainActor private final class LocalPlayback: ObservableObject {
    @Published private(set) var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var currentURL: URL?
    private var cancelObservations: (() -> Void)?
    private var onProgress: ((Double) -> Void)?
    private var onFinish: (() -> Void)?
    func update(url: URL, preloader: ReelPreloader?, active: Bool, playing: Bool, muted: Bool,
                onProgress: ((Double) -> Void)?, onFinish: (() -> Void)?) {
        guard active else { stop(); return }
        if currentURL != url || player == nil || (self.onFinish != nil) != (onFinish != nil) {
            stop()
            let queue = AVQueuePlayer()
            queue.isMuted = muted
            let item = preloader?.item(for: url) ?? AVPlayerItem(url: url)
            let endObserver: NSObjectProtocol?
            if onFinish != nil {
                // Story and multi-clip playback advance on the actual end of this item.
                queue.actionAtItemEnd = .pause
                queue.insert(item, after: nil)
                endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self, weak queue] _ in
                    Task { @MainActor in
                        guard let self, let queue, self.player === queue else { return }
                        self.onFinish?()
                    }
                }
            } else {
                endObserver = nil
                looper = AVPlayerLooper(player: queue, templateItem: item)
            }
            currentURL = url; player = queue
            let timeObserver = queue.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main) { [weak self, weak queue] time in
                Task { @MainActor in
                    guard let self, let queue, self.player === queue,
                          let duration = queue.currentItem?.duration.seconds, duration.isFinite, duration > 0 else { return }
                    self.onProgress?(min(1, max(0, time.seconds / duration)))
                }
            }
            cancelObservations = {
                if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
                queue.removeTimeObserver(timeObserver)
            }
        }
        self.onProgress = onProgress
        self.onFinish = onFinish
        if !muted {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        player?.isMuted = muted
        if playing { player?.play() } else { player?.pause() }
    }
    func seek(_ fraction: Double) {
        guard let duration = player?.currentItem?.duration.seconds, duration.isFinite, duration > 0 else { return }
        player?.seek(to: CMTime(seconds: duration * min(1, max(0, fraction)), preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
    deinit { cancelObservations?() }
    func stop() {
        cancelObservations?()
        cancelObservations = nil
        onFinish = nil
        onProgress = nil
        player?.pause(); looper?.disableLooping(); player?.removeAllItems()
        looper = nil; player = nil; currentURL = nil
    }
}
private struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    let fit: Bool
    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView(); view.isUserInteractionEnabled = false; return view
    }
    func updateUIView(_ view: PlayerView, context: Context) {
        view.playerLayer.videoGravity = fit ? .resizeAspect : .resizeAspectFill
        view.playerLayer.player = player
    }
    static func dismantleUIView(_ view: PlayerView, coordinator: ()) { view.playerLayer.player = nil }
    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

struct MediaSeek: Equatable { let id = UUID(); let fraction: Double }
extension View {
    func playbackVisibility(_ visible: Binding<Bool>) -> some View { modifier(PlaybackVisibility(visible: visible)) }
}
private struct PlaybackVisibility: ViewModifier {
    @Binding var visible: Bool
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollVisibilityChange(threshold: 0.6) { visible = $0 }.onDisappear { visible = false }
        } else { content.onAppear { visible = true }.onDisappear { visible = false } }
    }
}
struct SampleMediaDetail: View {
    let content: MediaContent
    @State private var muted = true
    @State private var playing = true
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            MediaView(content: content, isActive: true, isPlaying: playing, isMuted: muted, fit: true)
                .onTapGesture { playing.toggle() }
            HStack {
                GlassCircleButton(symbol: "xmark", label: "Close media") { dismiss() }
                Spacer()
                if case .localVideo = content {
                    Button { muted.toggle() } label: { Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 44, height: 44).background(.ultraThinMaterial, in: Circle()) }
                        .accessibilityLabel(muted ? "Unmute video" : "Mute video")
                }
            }.padding(16)
        }.preferredColorScheme(.dark).foregroundStyle(.white)
    }
}
struct SampleHighlights: View {
    let username: String
    var inset: CGFloat = 16
    let open: (PreviewStoryGroup) -> Void
    @ObservedObject private var studio = PreviewStudio.shared
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(studio.highlights(username)) { highlight in
                    Button { open(PreviewStoryGroup(username: username, profile: nil, count: max(1, highlight.mediaIDs.count), insetMedia: false, subtitle: highlight.title, mediaIDs: highlight.mediaIDs)) } label: {
                        VStack(spacing: 7) {
                            MediaThumbnail(content: studio.content(highlight.mediaIDs.first ?? "photo1"))
                                .frame(width: 51, height: 51).clipShape(Circle()).padding(6.5)
                                .overlay(Circle().strokeBorder(Palette.muted.opacity(0.46), lineWidth: 3.25))
                            Text(highlight.title).font(.system(size: 12)).lineLimit(1).frame(width: 68)
                        }
                    }.buttonStyle(.plain)
                }
            }.padding(.vertical, 5).padding(.horizontal, inset)
        }.scrollClipDisabled()
    }
}

private struct VideoPoster: View {
    let url: URL
    var fit = false
    var body: some View {
        GeometryReader { geometry in
            Group {
                if let poster = PreviewStudio.shared.posterURL(for: url) {
                    ManagedFileImage(url: poster, fit: fit)
                } else { Image(SampleMedia.poster(for: url)).resizable().aspectRatio(contentMode: fit ? .fit : .fill) }
            }.frame(width: geometry.size.width, height: geometry.size.height).clipped()
        }
    }
}

private struct ManagedFileImage: View {
    private struct Request: Equatable {
        let url: URL
        let revision: Int
    }
    @Environment(\.localRefresh) private var refresh
    let url: URL
    var fit = false
    @State private var image: UIImage?
    var body: some View {
        GeometryReader { geometry in
            Group {
                if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: fit ? .fit : .fill) }
                else { Palette.surface }
            }.frame(width: geometry.size.width, height: geometry.size.height).clipped()
        }.task(id: Request(url: url, revision: refresh)) {
            let loader = Task.detached(priority: .userInitiated) { [url] () -> CGImage? in
                guard !Task.isCancelled, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 1800
                ] as CFDictionary)
            }
            let thumbnail = await withTaskCancellationHandler { await loader.value } onCancel: { loader.cancel() }
            guard !Task.isCancelled else { return }
            image = thumbnail.map { UIImage(cgImage: $0) }
        }
    }
}
