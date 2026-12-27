import SwiftUI

extension StudioPost {
    enum Format { case post, reel, story }

    @MainActor static func draft(_ format: Format, author: String) -> Self {
        var post = StudioPost(id: PreviewStudio.shared.nextPostID(), username: author, mediaIDs: [], publishedAt: .now)
        switch format {
        case .post: break
        case .story:
            post.placements = ["story"]
            post.aspectRatio = 0.5625
        case .reel:
            post.placements = ["home", "profile", "reels", "explore"]
            post.aspectRatio = 0.5625
            post.contentType = "reel"
        }
        return post
    }
}

struct CreateContentMenu: View {
    @EnvironmentObject private var feed: FeedScrollState
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @State private var draft: StudioPost?
    @State private var note: NoteSelection?
    var onPresent: (Bool) -> Void = { _ in }

    var body: some View {
        let username = accounts.current.username
        Button { feed.creating = true } label: {
            InstagramIcon(symbol: "plus", size: 24).frame(width: 40, height: 44).contentShape(Rectangle())
        }.buttonStyle(SubtlePressStyle()).accessibilityLabel("Create")
        .contextMenu {
            Button("Post", systemImage: "photo.on.rectangle") { draft = .draft(.post, author: username) }
            Button("Reel", systemImage: "play.rectangle") { draft = .draft(.reel, author: username) }
            Button("Story", systemImage: "plus.circle") { draft = .draft(.story, author: username) }
            Button("Note", systemImage: "text.bubble") { note = social.selectNote(username) }
        }
        .onChange(of: draft != nil || note != nil) { _, active in onPresent(active) }
        .sheet(item: $draft) { post in
            NavigationStack { StudioPostEditor(post: post, username: post.username) }
        }
        .sheet(item: $note) { InboxNoteEditor(selection: $0) }
    }
}

// The gallery sits to the left of the main stack. Keep that stack alive
// while it slides aside so a return lands on the exact same reel or post.
struct CreationPresentation: ViewModifier {
    @Binding var presented: Bool
    let canSwipe: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var travel: CGFloat = 0
    @State private var importing = false
    private var transition: Animation? {
        reduceMotion ? nil : .timingCurve(0.23, 0.79, 0.22, 1, duration: 0.29)
    }
    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let progress = min(1, max(0, (presented ? 1 : 0) + travel / width))
            ZStack {
                if presented || travel > 0 {
                    CreationGallery(busy: $importing) { presented = false }
                        .offset(x: width * (progress - 1) * 0.27)
                        .overlay(Color.black.opacity((1 - progress) * 0.32).ignoresSafeArea().allowsHitTesting(false))
                        .transition(reduceMotion ? .identity : .offset(x: -width * 0.27))
                        .accessibilityHidden(!presented)
                }
                content
                    .background(Palette.background.ignoresSafeArea())
                    .offset(x: progress * width)
                    .allowsHitTesting(!presented).accessibilityHidden(presented)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .animation(transition, value: presented)
            .simultaneousGesture(DragGesture(minimumDistance: 18, coordinateSpace: .global)
                .onChanged { value in
                    guard !importing && !reduceMotion && (presented || (canSwipe && value.startLocation.x < 24)),
                          abs(value.translation.width) > abs(value.translation.height) * 1.45 else { return }
                    travel = presented ? min(0, value.translation.width) : max(0, value.translation.width)
                }
                .onEnded { value in
                    guard travel != 0 else { return }
                    let projected = value.predictedEndTranslation.width * (presented ? -1 : 1)
                    let threshold = projected > width * 0.38 || (projected > 0 && abs(travel) > width * 0.36)
                    withAnimation(transition) {
                        if threshold { presented = travel > 0 }
                        travel = 0
                    }
                })
        }
        .onChange(of: presented) { _, _ in travel = 0 }
    }
}

private struct CreationGallery: View {
    @Binding var busy: Bool
    let close: () -> Void
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var mode: Format = .post
    @State private var note: NoteSelection?
    @State private var draft: StudioPost?
    @State private var editingID: Int?
    @State private var overrideRatio: Double?
    @State private var closeFriends = false
    private enum Format: String, CaseIterable { case post = "Post", story = "Story", note = "Note", reel = "Reel" }

    var body: some View {
        VStack(spacing: 0) {
            top.disabled(busy)
            MediaLibraryBrowser(purpose: .create, busy: $busy, accept: continueEditing)
            formats.disabled(busy)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background.ignoresSafeArea()).foregroundStyle(.white).buttonStyle(.plain)
        .sheet(item: $note) { InboxNoteEditor(selection: $0) }
        .sheet(item: $draft, onDismiss: {
            if let id = editingID, studio.post(id) != nil { close() }
            editingID = nil
        }) { value in NavigationStack { StudioPostEditor(post: value, username: value.username) } }
        .accessibilityAction(.escape) { if !busy { close() } }
    }
    private var top: some View {
        ZStack {
            Text("New " + mode.rawValue.lowercased()).font(.system(size: 16, weight: .semibold))
            HStack {
                IconButton(symbol: "xmark", label: "Close", action: close)
                Spacer()
                Menu {
                    Toggle("Close Friends only", isOn: $closeFriends)
                    Button("Edit your note", systemImage: "text.bubble") { note = social.selectNote(accounts.current.username) }
                    Menu("Aspect ratio", systemImage: "aspectratio") {
                        Button("Automatic") { overrideRatio = nil }
                        Button("Portrait 9:16") { overrideRatio = 0.5625 }
                        Button("Portrait 4:5") { overrideRatio = 0.8 }
                        Button("Square") { overrideRatio = 1 }
                        Button("Landscape 16:9") { overrideRatio = 16.0 / 9 }
                    }
                } label: { Image(systemName: "gearshape").font(.system(size: 21)).frame(width: 40, height: 44) }
                .accessibilityLabel("Creation options")
            }.padding(.horizontal, 11)
        }.frame(height: 54)
    }
    private var formats: some View {
        HStack(spacing: 19) {
            ForEach(Format.allCases, id: \.self) { item in
                Button {
                    if item == .note { note = social.selectNote(accounts.current.username) }
                    else { mode = item; overrideRatio = nil }
                } label: {
                    Text(item.rawValue.uppercased()).font(.system(size: 12, weight: .semibold))
                        .tracking(0.8).foregroundStyle(mode == item ? .white : Palette.muted)
                }.accessibilityAddTraits(mode == item ? .isSelected : [])
            }
        }.frame(maxWidth: .infinity).frame(height: 52)
            .background(Palette.background.ignoresSafeArea(edges: .bottom)).selectionFeedback(trigger: mode)
    }
    private func continueEditing(_ items: [StudioMedia]) {
        let format: StudioPost.Format = mode == .reel ? .reel : (mode == .story ? .story : .post)
        var value = StudioPost.draft(format, author: accounts.current.username)
        value.mediaIDs = items.map(\.id)
        value.closeFriendsOnly = closeFriends
        if let overrideRatio { value.aspectRatio = overrideRatio }
        editingID = value.id
        draft = value
    }
}

struct HomeScreen: View {
    var isActive = true
    var headerInset: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var raised = false
    @EnvironmentObject private var feed: FeedScrollState
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var creating = false
    @State private var filter: Filter = .all
    private enum Filter: String, CaseIterable {
        case all = "For you"
        case following = "Following"
        case close = "Favorites"
    }
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var router: PreviewRouter
    private var displayed: [StudioPost] {
        let owner = accounts.current.username
        return studio.posts(at: "home").filter { post in
            switch filter {
            case .all: return true
            case .following: return studio.follows(post.username, owner: owner)
            case .close: return studio.isCloseFriend(post.username, owner: owner)
                || (post.username == owner && post.closeFriendsOnly == true)
            }
        }
    }
    var body: some View {
        let posts = displayed
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 0) {
                    Color.clear.frame(height: 0).id("home-top")
                    StoryRow()
                    ForEach(posts) { post in
                        PostCard(post: studio.demo(post), isActive: isActive && !creating)
                    }
                    if posts.isEmpty {
                        ContentUnavailableView {
                            Label("No posts yet", systemImage: "photo.on.rectangle")
                        } description: {
                            Text(filter == .all ? "Tap + to add a post." : "There aren’t any posts in this feed yet.")
                        } actions: {
                            if filter != .all { Button("Show all posts") { filter = .all } }
                        }.padding(.top, 32)
                    }
                }
                .padding(.bottom, 91).dockScrollSource()
            }
            .scrollIndicators(.hidden)
            .contentMargins(.top, headerInset + 52, for: .scrollContent)
            .localFeedRefresh()
            .trackDock(.home, raised: $raised)
            .overlay(alignment: .top) {
                header.padding(.top, headerInset)
                    .background {
                        if raised {
                            Rectangle().fill(.ultraThinMaterial)
                                .overlay(LinearGradient(colors: [.black.opacity(0.43), .clear], startPoint: .top, endPoint: .bottom))
                                .mask(LinearGradient(stops: [.init(color: .black, location: 0.58), .init(color: .clear, location: 1)],
                                                     startPoint: .top, endPoint: .bottom))
                                .padding(.bottom, -23)
                        } else { Palette.background }
                    }
                    .offset(y: feed.isCompact(.home) ? -headerInset - 56 : 0)
                    .allowsHitTesting(!feed.isCompact(.home)).accessibilityHidden(feed.isCompact(.home))
                    .animation(reduceMotion ? nil : Motion.chrome, value: feed.isCompact(.home))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: raised)
            }
            .onChange(of: feed.homeReset) { _, _ in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.29)) { scroll.scrollTo("home-top", anchor: .top) }
            }
        }.background(Palette.background)
            .onChange(of: accounts.current.username) { _, _ in filter = .all }
            .selectionFeedback(trigger: filter)
    }
    private var header: some View {
        HStack {
            CreateContentMenu { creating = $0 }
                .background(raised ? .black.opacity(0.47) : .clear, in: Circle())
            Spacer(minLength: 0)
            Menu {
                if filter != .all { Button("For you", systemImage: "house") { filter = .all } }
                Button("Following", systemImage: "person.2") { filter = .following }
                Button("Favorites", systemImage: "star") { filter = .close }
            } label: {
                HStack(spacing: 5) {
                    if filter == .all { InstagramWordmark() }
                    else { Text(filter.rawValue).font(.system(size: 21, weight: .bold)).lineLimit(1) }
                    if raised || filter != .all { InstagramIcon(symbol: "chevron.down", size: 12) }
                }.frame(minHeight: 44)
            }.buttonStyle(.plain).accessibilityLabel("Choose feed").accessibilityValue(filter.rawValue)
            Spacer(minLength: 0)
            Button { router.open(.activity) } label: {
                InstagramIcon(symbol: "heart", size: 24).frame(width: 40, height: 44)
                    .background(raised ? .black.opacity(0.47) : .clear, in: Circle())
                    .overlay(alignment: .topTrailing) {
                        if studio.unreadActivityCount(for: accounts.current.username) > 0 {
                            Circle().fill(Color(red: 1, green: 0, blue: 0.2)).frame(width: 7, height: 7)
                                .overlay(Circle().stroke(Palette.background, lineWidth: 2)).offset(x: -5, y: 8)
                        }
                    }
            }.buttonStyle(.plain).accessibilityLabel("Activity")
        }.padding(.horizontal, 18).frame(height: 52)
    }
}
#Preview("Home") { RootView() }
