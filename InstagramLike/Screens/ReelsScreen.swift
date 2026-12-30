import SwiftUI

struct ReelsScreen: View {
    var isActive = true
    var headerInset: CGFloat = 0
    private let galleryIDs: [Int]?
    private let onClose: (() -> Void)?

    init(isActive: Bool = true, headerInset: CGFloat = 0,
         galleryIDs: [Int]? = nil, initialID: Int? = nil, onClose: (() -> Void)? = nil) {
        self.isActive = isActive
        self.headerInset = headerInset
        self.galleryIDs = galleryIDs
        self.onClose = onClose
        _reelID = State(initialValue: initialID)
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showHeader = true
    @State private var creating = false
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var feed: FeedScrollState
    @EnvironmentObject private var comments: CommentPresenter
    @ObservedObject private var studio = PreviewStudio.shared
    @StateObject private var preloader = ReelPreloader()
    @Environment(\.scrollOwner) private var scrollOwner
    @Environment(\.scenePhase) private var scenePhase
    @State private var reelID: Int?
    @State private var muted = true
    @State private var friends = false
    @AppStorage("instagramlike.reels.fit") private var fit = false
    @AppStorage("instagramlike.reels.autoplay") private var autoplay = true

    private var items: [StudioPost] {
        if let galleryIDs { return studio.galleryPosts(in: galleryIDs).filter { $0.type == "reel" } }
        let values = studio.posts(at: "reels")
        let owner = accounts.current.username
        return friends ? values.filter { studio.follows($0.username, owner: owner) || studio.isCloseFriend($0.username, owner: owner) } : values
    }

    var body: some View {
        let reels = items
        let ids = reels.map(\.id)
        let nextMovie: URL? = {
            guard isActive, !creating, autoplay, scenePhase == .active,
                  let index = ids.firstIndex(of: reelID ?? ids.first ?? -1),
                  reels.indices.contains(index + 1),
                  let key = reels[index + 1].mediaIDs.first,
                  case .localVideo(let url) = studio.content(key) else { return nil }
            return url
        }()
        ZStack(alignment: .top) {
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(reels) { value in
                        ReelPage(post: studio.demo(value), value: value,
                                 isCurrent: (reelID ?? ids.first) == value.id,
                                 isActive: isActive && !creating && (comments.post == nil || comments.post == value.id),
                                 fit: fit, autoplay: autoplay, muted: $muted, topInset: headerInset,
                                 bottomInset: galleryIDs == nil ? 90 : 48)
                            .containerRelativeFrame([.horizontal, .vertical])
                            .id(value.id)
                    }
                }.scrollTargetLayout().dockScrollSource(enabled: galleryIDs == nil)
            }
            // Use the same viewport for native paging and page sizing.
            // iOS can interrupt deceleration when another flick starts.
            .environment(\.reelPreloader, preloader)
            .task(id: nextMovie) { await preloader.prepare(nextMovie) }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $reelID, anchor: .center)
            .scrollIndicators(.hidden)
            .localFeedRefresh()
            .trackDock(galleryIDs == nil ? .reels : nil)
            .onChange(of: galleryIDs == nil ? feed.reelsReset : 0) { _, _ in
                reelID = ids.first
                showHeader = true
            }
            if reels.isEmpty {
                ContentUnavailableView {
                    Label("No reels yet", systemImage: "play.rectangle")
                } description: {
                    Text(friends ? "Reels from people you follow will appear here." : "Choose + on Home to create a reel.")
                } actions: {
                    if friends { Button("Show all reels") { friends = false } }
                }.frame(maxHeight: .infinity)
            }
            header.padding(.top, headerInset)
                .onChange(of: reels.isEmpty) { _, empty in if empty { onClose?() } }
                .opacity(showHeader ? 1 - comments.reelFraction : 0).allowsHitTesting(showHeader).accessibilityHidden(!showHeader)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: showHeader)
        }.clipped().background(.black)

            .onChange(of: ids, initial: true) { _, newIDs in
                if galleryIDs == nil, reelID == nil, !friends, let saved = feed.reels[scrollOwner], newIDs.contains(saved) {
                    reelID = saved
                } else if !newIDs.contains(reelID ?? -1) {
                    reelID = newIDs.first
                }
            }
            .onChange(of: friends) { _, _ in reelID = ids.first; showHeader = true }
            .onChange(of: reelID) { old, new in
                if galleryIDs == nil, !friends, let new, scrollOwner == accounts.current.username {
                    feed.reels[scrollOwner] = new
                }
                guard let old, let new, let a = ids.firstIndex(of: old), let b = ids.firstIndex(of: new) else { return }
                showHeader = galleryIDs != nil || b < a
            }
            .onChange(of: isActive) { _, active in if active { showHeader = true } }
            .selectionFeedback(trigger: friends)
    }

    private var header: some View {
        ZStack {
            if onClose == nil {
                HStack(spacing: 14) {
                    Button { friends = false } label: { Text("Reels").foregroundStyle(friends ? .white.opacity(0.6) : .white) }
                        .accessibilityAddTraits(friends ? [] : .isSelected)
                    Button { friends = true } label: { Text("Friends").foregroundStyle(friends ? .white : .white.opacity(0.6)) }
                        .accessibilityAddTraits(friends ? .isSelected : [])
                }.font(.system(size: 20, weight: .semibold))
            } else {
                Text("Reels").font(.system(size: 17, weight: .semibold))
            }
            HStack {
                if let onClose {
                    IconButton(symbol: "chevron.left", label: "Back to grid", action: onClose)
                } else {
                    CreateContentMenu { creating = $0 }
                }
                Spacer()
                Menu {
                    Toggle("Mute reels", isOn: $muted)
                    Toggle("Autoplay", isOn: $autoplay)
                    Toggle("Fit entire video", isOn: $fit)
                } label: {
                    InstagramIcon(symbol: "algorithm", size: 24).frame(width: 44, height: 44)
                }.accessibilityLabel("Reels preferences")
            }
        }
        .buttonStyle(.plain).frame(height: 44).padding(.horizontal, 16).padding(.top, 3)
        .shadow(color: .black.opacity(0.65), radius: 5, y: 1)
    }
}

// Only the visible reel updates its playback progress. The feed and its neighbors
// keep their stable post identity when another reel is inserted or removed.
private struct ReelPage: View {
    let post: DemoPost
    let value: StudioPost
    let isCurrent: Bool
    let isActive: Bool
    let fit: Bool
    let autoplay: Bool
    @Binding var muted: Bool
    let topInset: CGFloat
    let bottomInset: CGFloat
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @EnvironmentObject private var comments: CommentPresenter
    @EnvironmentObject private var router: PreviewRouter
    @State private var sharing = false
    @State private var paused: Bool?
    @State private var captionExpanded = false
    @State private var seekRequest: MediaSeek?
    @State private var timeline = ReelTimeline()
    @State private var clip = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var heartCenter: CGPoint?
    private var space: String { "reel-" + String(post.id) }
    @State private var options = false
    @State private var editWhenClosed: Int?
    @State private var showThought = false
    @ObservedObject private var studio = PreviewStudio.shared
    private var owner: String { accounts.current.username }
    private var liked: Bool { value.likedBy?.contains(owner) == true }
    private var reposted: Bool { value.repostedBy?.contains(owner) == true }
    private var saved: Bool { studio.isSaved(post.id, by: owner) }
    private var playing: Bool { !(paused ?? !autoplay) }
    private var hasClips: Bool { value.mediaIDs.count > 1 }
    private var media: MediaContent {
        guard clip > 0, value.mediaIDs.indices.contains(clip) else { return post.media }
        return studio.content(value.mediaIDs[clip])
    }
    private var video: Bool { if case .localVideo = media { return true }; return false }
    private var advancing: Bool { hasClips && !reduceMotion && !voiceOver }
    private var timedImage: Int? {
        advancing && playing && !video && visible && scenePhase == .active ? clip : nil
    }
    private func move(to index: Int) {
        guard value.mediaIDs.indices.contains(index) else { return }
        seekRequest = nil
        timeline.progress = 0
        clip = index
    }
    private func nextClip() {
        move(to: clip + 1 < value.mediaIDs.count ? clip + 1 : 0)
    }
    private var visible: Bool { isCurrent && isActive && !sharing && !options && !showThought }

    var body: some View {
        GeometryReader { geometry in
            let short = geometry.size.height < 660
            let fraction = isCurrent && comments.post == post.id ? comments.reelFraction : 0
            let previewHeight = max(1, geometry.size.height * (1 - CommentPresenter.sheetFraction) - topInset - 12)
            ZStack(alignment: .bottomLeading) {
                MediaView(content: media, isActive: visible, isPlaying: playing,
                          isMuted: muted, fit: fit, seekRequest: seekRequest,
                          onProgress: { timeline.progress = $0 }, onFinish: advancing ? nextClip : nil)
                    .id(clip)
                    // Keep one player, one video gravity and a stable full-size
                    // surface. Only its transform changes with the sheet.
                    .scaleEffect(1 - fraction * (1 - previewHeight / max(1, geometry.size.height)), anchor: .top)
                    .offset(y: fraction * (topInset + 5))
                    .overlay {
                        if !playing && (video || hasClips) {
                            Image(systemName: "play.fill").font(.system(size: 46)).foregroundStyle(.white.opacity(0.86))
                                .shadow(radius: 8)
                        }
                    }
                    .doubleTapLike(target: .reel, destination: heartCenter, onSingleTap: { if video || hasClips { paused = playing } }) {
                        studio.setEngagement(.like, active: true, postID: post.id, by: owner)
                    }
                    .accessibilityAction(named: playing ? "Pause reel" : "Resume reel") { paused = playing }
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(stops: [
                        .init(color: .black.opacity(0.38), location: 0),
                        .init(color: .clear, location: 0.16),
                        .init(color: .clear, location: 0.51),
                        .init(color: .black.opacity(0.48), location: 1)
                    ], startPoint: .top, endPoint: .bottom).allowsHitTesting(false)
                    Rectangle().fill(.ultraThinMaterial).frame(height: 132)
                        .mask(LinearGradient(colors: [.clear, .black.opacity(0.84)], startPoint: .top, endPoint: .bottom))
                        .allowsHitTesting(false)
                    details(short: short)
                        .padding(.leading, 16).padding(.trailing, 66).padding(.bottom, bottomInset + 29)
                    if hasClips {
                        clipStrip.padding(.horizontal, 16).padding(.bottom, bottomInset - 6)
                    } else if video {
                        ReelScrubber(timeline: timeline, seek: seek).padding(.horizontal, 16).padding(.bottom, bottomInset)
                    }
                    controls(short: short)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 7).padding(.bottom, bottomInset + 22)
                }
                .opacity(1 - fraction)
                .allowsHitTesting(comments.post == nil)
            }.coordinateSpace(name: space).clipped()
        }
        .task(id: timedImage) {
            guard let current = timedImage else { return }
            while timeline.progress < 1 {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                guard !Task.isCancelled, current == timedImage else { return }
                timeline.progress = min(1, timeline.progress + 1.0 / 35)
            }
            nextClip()
        }
        .onChange(of: value.mediaIDs) { _, _ in move(to: 0) }
        .onChange(of: isCurrent) { _, current in
            if !current { clip = 0; timeline.progress = 0; paused = nil; seekRequest = nil; captionExpanded = false }
        }
        .onChange(of: autoplay) { _, _ in paused = nil }
        .lightFeedback(trigger: liked).lightFeedback(trigger: saved).lightFeedback(trigger: reposted)
        .sheet(isPresented: $showThought) { RepostThoughtSheet(postID: post.id, owner: owner) }
        .fullScreenCover(isPresented: $options, onDismiss: {
            if let id = editWhenClosed {
                editWhenClosed = nil
                router.open(.editPost(id))
            }
        }) {
            PostOptionsSheet(authorUsername: post.username, postID: post.id, editPost: { editWhenClosed = $0.id })
        }
        .fullScreenCover(isPresented: $sharing) { PreviewShareSheet(post: post) }
    }

    private func details(short: Bool) -> some View {
        let profile = accounts.profile(for: post.username)
        return VStack(alignment: .leading, spacing: short ? 6 : 10) {
            HStack(alignment: .bottom, spacing: 9) {
                if reposted {
                    RepostBadge(profile: accounts.current, thought: value.repostThoughts?[owner] ?? "") { showThought = true }
                }
                PostEngagementBubbles(postID: post.id, excluding: owner)
            }
            HStack(spacing: 9) {
                Button { router.open(.profile(post.username)) } label: {
                    HStack(spacing: 7) {
                        AccountAvatar(profile: profile, size: 36).padding(studio.storyEnabled(post.username) ? 3 : 0).overlay {
                            if studio.storyEnabled(post.username) {
                                let close = studio.posts(at: "story", username: post.username).first?.closeFriendsOnly == true
                                Circle().stroke(close ? AnyShapeStyle(Palette.closeFriends) : AnyShapeStyle(Palette.story), lineWidth: 1.8)
                            }
                        }
                        Text(post.username).font(.system(size: 14, weight: .semibold))
                            .lineLimit(1).minimumScaleFactor(0.8)
                        if profile?.verified == true { VerificationBadge(size: 13) }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                if studio.showsFollowAction(post.username, owner: owner) {
                    Button(studio.followButtonTitle(post.username, owner: owner)) { studio.toggleFollowing(post.username, owner: owner) }
                        .font(.system(size: 14, weight: .semibold)).padding(.horizontal, 8).padding(.vertical, 3)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.6))).fixedSize()
                }
            }
            if post.closeFriendsOnly { Label("Close Friends", systemImage: "star.fill").font(.system(size: 11)).foregroundStyle(Palette.closeFriends) }
            if !post.caption.isEmpty {
                LinkedText(value: post.caption).font(.system(size: 14)).lineLimit(captionExpanded ? (short ? 4 : 8) : 1)
                    .fixedSize(horizontal: false, vertical: true)
                    .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { captionExpanded.toggle() } }
            }
            if captionExpanded && post.views > 0 {
                Text(FeedNumber.compact(post.views) + " views").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8))
            }
        }.shadow(color: .black.opacity(0.35), radius: 3, y: 1)
    }

    private func controls(short: Bool) -> some View {
        VStack(spacing: short ? 0 : 8) {
            action(liked ? "heart.fill" : "heart", short: short, count: post.likes, label: liked ? "Unlike" : "Like", color: liked ? .red : .white) {
                studio.setEngagement(.like, active: !liked, postID: post.id, by: owner)
            }
            action("bubble", short: short, count: social.commentTotal(post.id, configured: post.commentCount), label: "Comments") {
                comments.show(post.id, overReel: true)
            }
            action(reposted ? "repost.checked" : "arrow.2.squarepath", short: short, count: post.reposts, label: reposted ? "Remove repost" : "Repost") {
                studio.setEngagement(.repost, active: !reposted, postID: post.id, by: owner)
            }
            action("paperplane", short: short, count: post.shares, label: "Share reel") { sharing = true }
            action(saved ? "bookmark.fill" : "bookmark", short: short, count: saved ? min(post.saves, Int.max - 1) + 1 : post.saves,
                   label: saved ? "Unsave" : "Save") { studio.toggleSaved(post.id, by: owner) }
            IconButton(symbol: "line.3.horizontal.decrease", label: "Reel options") { options = true }
        }.frame(width: 48).shadow(color: .black.opacity(0.5), radius: 4, y: 1)
    }

    private var clipStrip: some View {
        GeometryReader { bounds in
            let count = max(1, value.mediaIDs.count)
            let gap = min(3, bounds.size.width / CGFloat(count * 3))
            HStack(spacing: gap) {
                ForEach(value.mediaIDs.indices, id: \.self) { index in
                    GeometryReader { part in
                        let fill: CGFloat = index < clip ? 1 : (index == clip ? max(0.035, timeline.progress) : 0)
                        Capsule().fill(.white.opacity(0.32)).overlay(alignment: .leading) {
                            Capsule().fill(.white).frame(width: max(0, part.size.width * fill))
                        }
                    }
                }
            }.frame(height: 2).frame(maxHeight: .infinity).contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { touch in
                    let position = max(0, min(0.99999, touch.location.x / max(1, bounds.size.width))) * CGFloat(count)
                    let index = Int(position)
                    if index != clip { move(to: index) }
                    else if video { seek(position - CGFloat(index)) }
                    else { timeline.progress = position - CGFloat(index) }
                })
        }.frame(height: 28)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Reel clip")
            .accessibilityValue("\(clip + 1) of \(value.mediaIDs.count)")
            .accessibilityAdjustableAction { direction in move(to: clip + (direction == .increment ? 1 : -1)) }
    }

    private func seek(_ value: Double) {
        timeline.progress = min(1, max(0, value))
        seekRequest = MediaSeek(fraction: timeline.progress)
    }
    private func action(_ symbol: String, short: Bool, count: Int, label: String, color: Color = .white, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 6) {
                InstagramIcon(symbol: symbol, size: 26).frame(width: 44, height: 33).foregroundStyle(color)
                    .onGeometryChange(for: CGPoint?.self) { proxy in
                        guard symbol == "heart" || symbol == "heart.fill" else { return nil }
                        let frame = proxy.frame(in: .named(space))
                        return CGPoint(x: frame.midX, y: frame.midY)
                    } action: { center in if let center { heartCenter = center } }
                if count > 0 {
                    Text(FeedNumber.engagement(count)).font(.system(size: 12, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.75).contentTransition(.numericText())
                }
            }
            // Collapse the label and its gap together. Keep a full tap target
            // and let the bottom-anchored stack place the icons above this one.
            .frame(width: 44, height: count > 0 ? 54 : 44)
            .contentShape(Rectangle())
        }.buttonStyle(SubtlePressStyle()).accessibilityLabel(label).accessibilityValue(String(count))
            .padding(.bottom, count > 0 ? (short ? 4 : 9) : 0)
    }
}

// Only the progress indicator needs to redraw on each playback tick.
@Observable private final class ReelTimeline {
    var progress: Double = 0
}

private struct ReelScrubber: View {
    let timeline: ReelTimeline
    let seek: (Double) -> Void

    var body: some View {
        GeometryReader { track in
            Rectangle().fill(.white.opacity(0.32)).frame(height: 2).overlay(alignment: .leading) {
                Rectangle().fill(.white).frame(width: track.size.width * timeline.progress, height: 2)
            }.frame(maxHeight: .infinity).contentShape(Rectangle())
                .onTapGesture { point in seek(point.x / max(1, track.size.width)) }
                .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { drag in
                    guard abs(drag.translation.width) > abs(drag.translation.height) * 1.5 else { return }
                    seek(drag.location.x / max(1, track.size.width))
                })
        }.frame(height: 16).accessibilityElement(children: .ignore)
            .accessibilityLabel("Reel progress").accessibilityValue("\(Int(timeline.progress * 100)) percent")
            .accessibilityAdjustableAction { direction in seek(timeline.progress + (direction == .increment ? 0.1 : -0.1)) }
    }
}
#Preview("Reels") { NavigationStack { ReelsScreen() }.environmentObject(AccountStore()).environmentObject(PreviewSocialStore()).environmentObject(PreviewRouter()).environmentObject(CommentPresenter()).environmentObject(FeedScrollState()).preferredColorScheme(.dark) }
