import SwiftUI

struct PreviewStoryGroup: Identifiable {
    var id: String { username }
    let username: String
    let profile: PublicProfile?
    var count = 5
    var insetMedia = false
    var subtitle = "Original audio · Preview"
    var mediaIDs: [String] = []
    var closeFriends = false
    var audiences: [Bool] = []
}
struct StoryViewerScreen: View {
    let groups: [PreviewStoryGroup]
    @State private var groupIndex: Int
    @State private var page = 0
    @State private var progress: Double = 0
    @State private var holding = false
    @State private var seek: MediaSeek?
    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.22, bounce: 0.08))) private var pull: CGFloat = 0
    @State private var muted = true
    @State private var drafts: [String: String] = [:]
    @State private var liked: Set<String> = []
    @State private var panel: String?
    @State private var shared = false
    @State private var showProfile = false
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var feedback: String?
    @FocusState private var replying: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @EnvironmentObject private var social: PreviewSocialStore
    @EnvironmentObject private var accounts: AccountStore
    private let clock = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()
    private var story: PreviewStoryGroup {
        let group = groups[min(groupIndex, groups.count - 1)]
        return PreviewStoryGroup(username: group.username, profile: accounts.profile(for: group.username) ?? group.profile,
            count: group.count, insetMedia: group.insetMedia, subtitle: group.subtitle, mediaIDs: group.mediaIDs, closeFriends: group.audiences.indices.contains(page) ? group.audiences[page] : group.closeFriends, audiences: group.audiences)
    }
    private var content: MediaContent {
        if !story.mediaIDs.isEmpty { return studio.content(story.mediaIDs[min(page, story.mediaIDs.count - 1)]) }
        if !studio.state.showSamples { return .placeholder("Add story media in Settings") }
        return SampleMedia.story(username: story.username + story.subtitle, page: page)
    }
    private var storyKey: String { "\(story.id):\(page)" }
    private var draftKey: String { "\(accounts.current.username):\(storyKey)" }
    private var video: Bool { if case .localVideo = content { return true }; return false }
    private var canAdvance: Bool {
        scenePhase == .active && !holding && !replying && pull == 0 && panel == nil && !shared && !showProfile
    }
    private var storyPost: StudioPost? {
        guard !story.insetMedia, story.mediaIDs.indices.contains(page) else { return nil }
        return studio.posts(at: "story", username: story.username).first {
            $0.mediaIDs.contains(story.mediaIDs[page]) && ($0.closeFriendsOnly ?? false) == story.closeFriends
        }
    }
    private var storyTime: String {
        guard let post = storyPost else {
            return story.insetMedia ? "October 13" : "22h"
        }
        if let date = post.publishedAt, (post.dateStyle == nil || post.dateStyle == "relative"), date.timeIntervalSinceNow <= 0 {
            let elapsed = Int(min(86400 * 3650, -date.timeIntervalSinceNow))
            if elapsed < 60 { return "now" }
            if elapsed < 3600 { return String(elapsed / 60) + "m" }
            if elapsed < 86400 { return String(elapsed / 3600) + "h" }
        }
        return PostDateLabel.text(date: post.publishedAt, style: post.dateStyle, custom: post.customDateLabel, now: .now)
    }
    init(groups: [PreviewStoryGroup], initialIndex: Int) {
        self.groups = groups.isEmpty ? [PreviewStoryGroup(username: "_.wp1", profile: .owner, count: 1)] : groups
        _groupIndex = State(initialValue: min(max(0, initialIndex), max(0, self.groups.count - 1)))
    }
    var body: some View {
        VStack(spacing: 14) {
            storyCanvas
            replyBar.padding(.horizontal, 16).padding(.bottom, 8)
        }.padding(.top, 4).background(Palette.background.ignoresSafeArea())
            .offset(y: pull)
            .background(Color.black.opacity(1 - min(0.38, pull / 600)).ignoresSafeArea())
            .presentationBackground(.clear)
            .preferredColorScheme(.dark).foregroundStyle(.white)

            .onDisappear { replying = false; KeyboardDismissal.dismiss() }
            .onChange(of: panel) { _, value in if value != nil { replying = false; KeyboardDismissal.dismiss() } }
            .lightFeedback(trigger: liked.count)
            .onReceive(clock) { _ in
                guard canAdvance, !voiceOver, !reduceMotion, !video else { return }
                if progress >= 1 { advance() } else { progress += 0.05 / SampleMedia.duration(of: content) }
            }
            .fullScreenCover(isPresented: $shared) {
                PreviewShareSheet(post: DemoPost(id: storyPost?.id ?? 0, username: story.username, location: story.subtitle, caption: "Story", likes: 0, media: content, closeFriendsOnly: story.closeFriends))
            }
            .fullScreenCover(isPresented: $showProfile) { LocalProfileHost(username: story.username) }
            .sheet(isPresented: Binding(get: { panel != nil }, set: { if !$0 { panel = nil } })) {
                DemoSheet(title: panel ?? "", message: "This is a local story preview. No Instagram story is fetched or changed.")
            }
            .task(id: feedback) {
                guard feedback != nil else { return }
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { feedback = nil }
            }
    }
    private var storyCanvas: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                LinearGradient(colors: [Color(white: 0.13), Color(white: 0.20), Color(white: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)
                MediaView(content: content, isActive: scenePhase == .active, isPlaying: canAdvance,
                          isMuted: muted, fit: story.insetMedia, seekRequest: seek,
                          onProgress: { value in progress = value },
                          onFinish: voiceOver || reduceMotion ? nil : advance)
                    .id(storyKey)
                    .padding(.horizontal, story.insetMedia ? 42 : 0)
                    .padding(.vertical, story.insetMedia ? 78 : 0)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                // Tap regions and long press are restricted to the media, not the controls.
                Color.clear.contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { tap in
                        guard !replying else { replying = false; return }
                        if tap.location.x < geometry.size.width * 0.32 { previous() } else { advance() }
                    })
                    .onLongPressGesture(minimumDuration: 0.15, pressing: { holding = $0 }, perform: {})
                    .simultaneousGesture(DragGesture(minimumDistance: 12, coordinateSpace: .global)
                        .updating($pull) { value, distance, transaction in
                            guard !reduceMotion, !replying, value.translation.height > abs(value.translation.width) else { return }
                            transaction.animation = nil
                            distance = min(geometry.size.height * 0.55, value.translation.height)
                        }
                        .onEnded { value in
                            guard !replying else { return }
                            let delta = value.translation
                            if delta.height > abs(delta.width) {
                                if delta.height > 88 || value.predictedEndTranslation.height > 200 { dismiss() }
                            } else if abs(delta.width) > abs(delta.height) && abs(delta.width) > 70 {
                                if delta.width < 0 { nextGroup() } else { previousGroup() }
                            }
                        })
                if replying {
                    Color.black.opacity(0.45).onTapGesture { replying = false }
                    reactionGrid.frame(maxHeight: .infinity)
                }
                VStack(spacing: 9) {
                    HStack(spacing: 3) {
                        ForEach(0..<story.count, id: \.self) { index in
                            GeometryReader { bar in
                                Capsule().fill(.white.opacity(0.3)).overlay(alignment: .leading) {
                                    Capsule().fill(.white.opacity(0.9)).frame(width: bar.size.width * (index < page ? 1 : index == page ? min(progress, 1) : 0))
                                }
                            }.frame(height: 2)
                        }
                    }
                    HStack(alignment: .top, spacing: 9) {
                        Button { replying = false; showProfile = true } label: {
                            HStack(alignment: .top, spacing: 9) {
                        AccountAvatar(profile: story.profile, size: 32)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(story.username).fontWeight(.semibold)
                                if story.profile?.verified == true { InstagramIcon(symbol: "checkmark.seal.fill", size: 11) }
                                Text(storyTime).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                            }.font(.system(size: 13))
                            HStack(spacing: 4) { InstagramIcon(symbol: story.insetMedia ? "play.rectangle" : "music.note", size: 11); Text(story.subtitle).lineLimit(1); InstagramIcon(symbol: "chevron.right", size: 9) }.font(.system(size: 11))
                        }
                            }
                        }.buttonStyle(.plain).accessibilityLabel("Open story account")
                        Spacer(minLength: 0)
                        if story.closeFriends {
                            Button { panel = "Close Friends" } label: {
                                HStack(spacing: 3) { Image(systemName: "star.fill"); Image(systemName: "chevron.down").font(.system(size: 9)) }
                                    .font(.system(size: 12)).padding(.horizontal, 10).frame(height: 27).background(Palette.closeFriends, in: Capsule())
                            }.buttonStyle(.plain).accessibilityLabel("Close Friends story")
                        }
                        if case .localVideo = content {
                            Button { muted.toggle() } label: { Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 30, height: 40) }
                                .buttonStyle(.plain).accessibilityLabel(muted ? "Unmute story" : "Mute story")
                        }
                        if !replying { IconButton(symbol: "line.3.horizontal.decrease", label: "Story options") { panel = "Story options" } }
                        IconButton(symbol: "xmark", label: "Close story") { dismiss() }
                    }.opacity(replying ? 0.65 : 1)
                }.padding(.horizontal, 9).padding(.top, 8)
                if let feedback {
                    Text(feedback).font(.system(size: 13, weight: .semibold)).padding(12)
                        .background(.ultraThinMaterial, in: Capsule()).padding(.top, 82)
                }
            }.clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityAction(named: "Next story") { advance() }
                .accessibilityAction(named: "Previous story") { previous() }
        }
    }
    private var reactionGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 22) {
            ForEach(["😂", "😮", "😍", "😢", "👏", "🔥"], id: \.self) { emoji in
                Button { sendReply(emoji) } label: { Text(emoji).font(.system(size: 47)) }.buttonStyle(.plain).accessibilityLabel("React locally with " + emoji)
            }
        }.padding(.horizontal, 62)
    }
    private var replyBar: some View {
        let key = draftKey
        let text = Binding(get: { drafts[key] ?? "" }, set: { drafts[key] = $0 })
        let empty = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 13) {
            HStack {
                TextField("Send message…", text: text).id(key).font(.system(size: 16)).focused($replying).submitLabel(.send).onSubmit { sendDraft(key) }
                if replying {
                    Button { if empty { panel = "Voice reply" } else { sendDraft(key) } } label: {
                        InstagramIcon(symbol: empty ? "mic" : "paperplane.fill", size: 24)
                    }.buttonStyle(.plain).accessibilityLabel(empty ? "Voice reply preview" : "Send story reply locally")
                }
            }.padding(.horizontal, 19).frame(minHeight: 44).overlay(Capsule().stroke(.white.opacity(0.4), lineWidth: 1))
            if !replying {
                Button { if liked.contains(storyKey) { liked.remove(storyKey) } else { liked.insert(storyKey) } } label: {
                    InstagramIcon(symbol: liked.contains(storyKey) ? "heart.fill" : "heart", size: 25).foregroundStyle(liked.contains(storyKey) ? .red : .white)
                }.buttonStyle(.plain).frame(minWidth: 32, minHeight: 44).accessibilityLabel("Like story locally")
                Button { shared = true } label: { InstagramIcon(symbol: "paperplane", size: 25) }.buttonStyle(.plain).frame(minWidth: 32, minHeight: 44).accessibilityLabel("Share story locally")
            }
        }
    }
    private func sendDraft(_ key: String) {
        guard key == draftKey, let text = drafts[key], !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        sendReply(text)
        drafts[key] = nil
    }
    private func sendReply(_ text: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        social.send(value, to: story.username, replyTo: "Story preview · \(story.username)")
        replying = false; feedback = "Reply saved locally"
    }
    private func advance() {
        if page + 1 < story.count { page += 1; progress = 0 }
        else { nextGroup() }
    }
    private func previous() {
        if progress > 0.2 { progress = 0; seek = MediaSeek(fraction: 0) }
        else if page > 0 { page -= 1; progress = 0 }
        else { previousGroup() }
    }
    private func nextGroup() {
        if groupIndex + 1 < groups.count { groupIndex += 1; page = 0; progress = 0 }
        else { dismiss() }
    }
    private func previousGroup() {
        if groupIndex > 0 { groupIndex = min(groupIndex - 1, groups.count - 1); page = max(0, groups[groupIndex].count - 1) }
        else { seek = MediaSeek(fraction: 0) }
        progress = 0
    }
}
