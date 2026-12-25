import SwiftUI

struct ExploreScreen: View {
    var headerInset: CGFloat = 0
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var router: PreviewRouter
    @EnvironmentObject private var social: PreviewSocialStore
    @EnvironmentObject private var feed: FeedScrollState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var query = ""
    @State private var topic: Topic = .all
    @State private var order: Order = .defaultOrder
    @State private var category: SearchCategory = .top
    @State private var mode: Mode = .explore
    @State private var showSaved = false
    @State private var showMap = false
    @State private var showAll = false
    @FocusState private var searchFocused: Bool

    private enum Mode { case explore, editing, submitted }
    private enum Topic: String, CaseIterable {
        case all = "For you"
        case music = "Music"
        case chess = "Chess"
        case comedy = "Absurdist Humor"
        case following = "Following"
        case reels = "Reels"
        case photos = "Photos"
        case carousel = "Carousels"
    }
    private enum Order: String, CaseIterable {
        case defaultOrder = "Default"
        case recent = "Newest"
        case likes = "Most liked"
        case views = "Most viewed"
    }
    private enum SearchCategory: String, CaseIterable {
        case top = "For you", profiles = "Profiles", audio = "Audio", tags = "Tags", places = "Places"
    }
    private var owner: String { accounts.current.username }
    private var history: [String] { studio.preferences(owner).recentSearches ?? [] }
    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var searchText: String {
        AccountStore.normalized(term)
    }
    private var searchMotion: Animation? { reduceMotion ? nil : Motion.search }
    private var matchedAccounts: [PublicProfile] {
        guard !term.hasPrefix("#"), !searchText.isEmpty else { return [] }
        let value = searchText
        return accounts.savedProfiles.filter {
            ($0.username + " " + $0.name).localizedCaseInsensitiveContains(value)
        }.sorted { a, b in
            let left = a.username.hasPrefix(value.lowercased())
            let right = b.username.hasPrefix(value.lowercased())
            return left != right ? left : a.username < b.username
        }
    }
    private var explorePosts: [StudioPost] {
        let posts = studio.posts(at: "explore")
        let matches = posts.filter { post in
            switch topic {
            case .all: return true
            case .music, .chess, .comedy:
                let words = post.username + " " + post.caption + " " + (post.tags ?? "")
                let searchTerms = topic == .music ? ["music", "song"] :
                    (topic == .chess ? ["chess"] : ["absurd", "humor", "comedy", "sketch", "meme", "funny"])
                return searchTerms.contains { words.localizedCaseInsensitiveContains($0) }
            case .following: return studio.follows(post.username, owner: owner)
            case .photos: return post.type != "reel" && post.mediaIDs.first.map { studio.media($0)?.kind == "image" } == true
            case .reels: return post.type == "reel"
            case .carousel: return post.mediaIDs.count > 1
            }
        }
        switch order {
        case .defaultOrder: return matches
        case .recent: return GalleryOrder.newestFirst(matches, by: \.publishedAt)
        case .likes: return matches.sorted { $0.likes > $1.likes }
        case .views: return matches.sorted { ($0.views ?? 0) > ($1.views ?? 0) }
        }
    }
    private var matchingPosts: [StudioPost] {
        let text = searchText
        let handles = Set(matchedAccounts.map(\.username))
        let candidates = studio.posts(at: "explore") + studio.posts(at: "profile") + studio.posts(at: "reels")
        var seen = Set<Int>()
        return candidates.filter { post in
            guard seen.insert(post.id).inserted else { return false }
            let fields = [post.username, post.caption, post.tags ?? ""]
            return handles.contains(post.username) || fields.contains { $0.localizedCaseInsensitiveContains(text) }
        }
    }
    private var tagMatches: [String] {
        let values = matchingPosts.flatMap { post in
            (post.caption + " " + (post.tags ?? "")).split(whereSeparator: { $0.isWhitespace }).compactMap { token -> String? in
                guard token.hasPrefix("#"), token.localizedCaseInsensitiveContains(term) else { return nil }
                let name = token.dropFirst().prefix { $0.isLetter || $0.isNumber || $0 == "_" }
                return name.isEmpty ? nil : "#" + name
            }
        }
        return Array(Set(values)).sorted()
    }

    var body: some View {
        ZStack(alignment: .top) {
            gallery.opacity(mode == .explore ? 1 : 0)
                .accessibilityHidden(mode != .explore).allowsHitTesting(mode == .explore)
            if mode != .explore {
                VStack(spacing: 0) {
                    if mode == .submitted { categories }
                    Divider()
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            if mode == .editing {
                                if term.isEmpty { recent } else { suggestions }
                            } else { submittedResults }
                        }.padding(.bottom, 40)
                    }.id(mode == .editing ? "suggestions" : category.rawValue)
                        .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                }.padding(.top, headerInset + 59).background(Palette.background)
                    .transition(.opacity)
            }
            VStack(spacing: 0) {
                searchBar
                if mode == .explore {
                    filters.padding(.top, 12).padding(.bottom, 14).transition(.opacity)
                }
            }
            .padding(.top, headerInset + (mode == .explore ? 2 : 7))
            .background(Palette.background)
            .offset(y: mode == .explore && feed.isCompact(.explore) ? -headerInset - 108 : 0)
            .animation(reduceMotion ? nil : Motion.chrome, value: feed.isCompact(.explore))
        }
        .background(Palette.background)
        .fullScreenCover(isPresented: $showSaved) { SavedPostsScreen() }
        .fullScreenCover(isPresented: $showMap) { NotesMapScreen() }
        .onChange(of: accounts.current.username) { _, _ in
            dismissSearch(); topic = .all; order = .defaultOrder; showSaved = false
        }
        .onChange(of: searchFocused) { _, focused in
            if focused { withAnimation(searchMotion) { mode = .editing; feed.searchPresented = true } }
        }
        .onDisappear { searchFocused = false }
        .onAppear { feed.searchPresented = mode != .explore }
        .accessibilityAction(.escape) { dismissSearch() }
        .selectionFeedback(trigger: topic)
    }
    private var gallery: some View {
        let posts = explorePosts
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 0).id("explore-top")
                    if posts.isEmpty {
                        ContentUnavailableView {
                            Label("No matching posts", systemImage: "square.grid.3x3")
                        } description: {
                            Text("Choose a different topic or add posts to Explore.")
                        } actions: {
                            if topic != .all { Button("For you") { topic = .all } }
                        }.padding(.top, 44)
                    } else {
                        PostGallery(posts: posts, presentation: .explore)
                    }
                }.padding(.bottom, 90).dockScrollSource()
            }

            .scrollIndicators(.hidden)
            .contentMargins(.top, headerInset + 104, for: .scrollContent)
            .localFeedRefresh()
            .trackDock(.explore)
            .onChange(of: feed.exploreReset) { _, _ in
                dismissSearch()
                withAnimation(reduceMotion ? nil : Motion.chrome) { reader.scrollTo("explore-top", anchor: .top) }
            }
            .onChange(of: topic) { _, _ in reader.scrollTo("explore-top", anchor: .top) }
            .onChange(of: order) { _, _ in reader.scrollTo("explore-top", anchor: .top) }
        }
    }
    private var searchBar: some View {
        HStack(spacing: 13) {
            if mode == .submitted {
                GlassCircleButton(symbol: "chevron.left", label: "Back", action: dismissSearch)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            HStack(spacing: 8) {
                InstagramIcon(symbol: "magnifyingglass", size: 15).foregroundStyle(Palette.muted)
                TextField("", text: $query, prompt: Text("Search").foregroundColor(Palette.muted))
                    .font(.system(size: 17)).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($searchFocused).submitLabel(.search).onSubmit { submit(term) }
                    .accessibilityLabel("Search")
                if !query.isEmpty {
                    Button { query = ""; searchFocused = true } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted)
                    }.buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }.padding(.horizontal, 16).frame(height: 44).background(Palette.field, in: Capsule())
                .contentShape(Capsule()).onTapGesture { searchFocused = true }
            if mode == .editing {
                Button("Cancel", action: dismissSearch).font(.system(size: 17))
                    .frame(width: 82, height: 44).background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.14))).buttonStyle(.plain)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
            } else if mode == .explore {
                Button { showSaved = true } label: {
                    InstagramIcon(symbol: "bookmark", size: 22).frame(width: 30, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Saved posts").transition(.opacity)
            }
        }.padding(.horizontal, 16)
    }
    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Sort posts", selection: $order) {
                        ForEach(Order.allCases, id: \.self) { value in Text(value.rawValue).tag(value) }
                    }
                } label: {
                    InstagramIcon(symbol: "preferences", size: 16).frame(width: 40, height: 32)
                        .background(order == .defaultOrder ? .clear : Palette.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(Palette.surface))
                }.buttonStyle(.plain).accessibilityLabel("Sort posts").accessibilityValue(order.rawValue)
                ForEach(Topic.allCases, id: \.self) { item in
                    Button { topic = item } label: {
                        Text(item.rawValue).font(.system(size: 12.5, weight: .semibold)).padding(.horizontal, 12).frame(height: 32)
                            .background(topic == item ? Palette.surface : .clear, in: Capsule())
                            .overlay(Capsule().strokeBorder(Palette.surface))
                    }.buttonStyle(.plain).accessibilityAddTraits(topic == item ? .isSelected : [])
                }
            }.padding(.horizontal, 16)
        }
    }
    private var recent: some View {
        Group {
            HStack {
                Text("Recent").font(.system(size: 16, weight: .bold))
                Spacer()
                if !history.isEmpty {
                    Button(showAll ? "Clear all" : "See all") {
                        if showAll { storeHistory([]) }
                        else { searchFocused = false; withAnimation(searchMotion) { showAll = true } }
                    }.foregroundStyle(Palette.linkBlue).font(.system(size: 14, weight: .semibold))
                }
            }.padding(.horizontal, 16).padding(.top, 21).padding(.bottom, 15)
            if history.isEmpty {
                Text("No recent searches").foregroundStyle(Palette.muted).font(.system(size: 14))
                    .frame(maxWidth: .infinity).padding(.top, 16)
            }
            ForEach(Array(history.prefix(showAll ? 40 : 5)), id: \.self) { entry in
                HStack(spacing: 8) {
                    if entry.hasPrefix("@"), let profile = accounts.profile(for: String(entry.dropFirst())) {
                        account(profile)
                    } else { queryRow(entry, icon: "clock") }
                    Button { withAnimation(searchMotion) { storeHistory(history.filter { $0 != entry }) } } label: {
                        Image(systemName: "xmark").font(.system(size: 14)).foregroundStyle(Palette.muted)
                            .frame(width: 30, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Remove \(entry) from recent searches")
                }.padding(.trailing, 7)
            }
        }
    }
    private var suggestions: some View {
        Group {
            queryRow(term, icon: history.contains(term) ? "clock" : "magnifyingglass")
            ForEach(Array(history.filter { $0 != term && !$0.hasPrefix("@") && $0.localizedCaseInsensitiveContains(term) }.prefix(3)), id: \.self) { value in
                queryRow(value, icon: "clock")
            }
            ForEach(Array(matchedAccounts.prefix(16))) { profile in account(profile) }
            if term.hasPrefix("#") {
                ForEach(Array(tagMatches.filter { $0 != term }.prefix(6)), id: \.self) { value in queryRow(value, icon: "number") }
            }
        }
    }
    private func queryRow(_ value: String, icon: String) -> some View {
        Button { submit(value) } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 19, weight: .medium))
                    .frame(width: 44, height: 44).overlay(Circle().strokeBorder(Palette.surface, lineWidth: 0.65))
                Text(value).font(.system(size: 14)).lineLimit(1)
                Spacer(minLength: 0)
            }.padding(.leading, 16).frame(height: 58).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func account(_ profile: PublicProfile, follow: Bool = false) -> some View {
        let following = studio.follows(profile.username, owner: owner)
        let caption = [profile.name, following ? "Following" : FeedNumber.engagement(studio.counts(profile).followers) + " followers"]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return HStack(spacing: 12) {
            Button {
                remember("@" + profile.username)
                searchFocused = false
                router.open(.profile(profile.username))
            } label: {
                HStack(spacing: 14) {
                    AccountAvatar(profile: profile, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(profile.username).font(.system(size: 14, weight: .semibold))
                            if profile.verified { VerificationBadge(size: 10) }
                        }
                        Text(caption).font(.system(size: 12)).foregroundStyle(Palette.muted)
                    }.lineLimit(1)
                    Spacer(minLength: 0)
                }.frame(minHeight: 58).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if follow && profile.username != owner {
                Button { studio.setFollowing(!following, username: profile.username, owner: owner) } label: {
                    Text(following ? "Following" : studio.followButtonTitle(profile.username, owner: owner))
                        .font(.system(size: 13, weight: .semibold)).frame(width: 97, height: 32)
                        .background(following ? Palette.surface : Palette.actionBlue, in: RoundedRectangle(cornerRadius: 8))
                }.buttonStyle(.plain).padding(.trailing, 16)
            }
        }.padding(.leading, 16)
    }
    private var categories: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(SearchCategory.allCases, id: \.self) { item in
                    Button { withAnimation(searchMotion) { category = item } } label: {
                        Text(item.rawValue).font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(category == item ? .white : Palette.muted)
                            .frame(width: 106, height: 44)
                            .overlay(alignment: .bottom) {
                                if category == item { Rectangle().frame(width: 82, height: 2) }
                            }
                    }.buttonStyle(.plain)
                }
            }
        }
    }
    @ViewBuilder private var submittedResults: some View {
        switch category {
        case .top:
            let posts = matchingPosts
            if let first = matchedAccounts.first { account(first, follow: true).padding(.top, 10) }
            if !posts.isEmpty {
                Text("Posts").font(.system(size: 16, weight: .bold)).padding(16)
                PostGallery(posts: posts, presentation: .explore)
            } else if matchedAccounts.isEmpty { unavailable("results") }
        case .profiles:
            ForEach(matchedAccounts) { profile in account(profile, follow: true) }
            if matchedAccounts.isEmpty { unavailable("profiles") }
        case .tags:
            let values = tagMatches
            if values.isEmpty { unavailable("tags") }
            ForEach(values, id: \.self) { value in queryRow(value, icon: "number") }
        case .audio:
            let matches = social.noteUsernames.filter {
                let note = social.note(for: $0)
                return note.details.isMusic && note.summary.localizedCaseInsensitiveContains(term)
            }
            if matches.isEmpty { unavailable("audio notes") }
            ForEach(matches, id: \.self) { username in
                Button { router.open(.profile(username)) } label: {
                    Label(social.note(for: username).summary, systemImage: "waveform").padding(16)
                }.buttonStyle(.plain)
            }
        case .places:
            let places = social.noteUsernames.compactMap { social.note(for: $0).details.place?.label }
                .filter { $0.localizedCaseInsensitiveContains(term) }
            if places.isEmpty { unavailable("places") }
            ForEach(Array(Set(places)).sorted(), id: \.self) { place in
                Button { showMap = true } label: { Label(place, systemImage: "mappin").padding(16) }.buttonStyle(.plain)
            }
        }
    }
    private func unavailable(_ label: String) -> some View {
        Text("No matching \(label)").font(.system(size: 15)).foregroundStyle(Palette.muted)
            .frame(maxWidth: .infinity).padding(.vertical, 40)
    }
    private func remember(_ value: String) {
        storeHistory([value] + history.filter { $0.caseInsensitiveCompare(value) != .orderedSame })
    }
    private func storeHistory(_ values: [String]) { studio.setSearchHistory(values, owner: owner) }
    private func submit(_ value: String) {
        guard !value.isEmpty else { return }
        query = value
        remember(value)
        searchFocused = false
        category = .top
        withAnimation(searchMotion) { mode = .submitted; feed.searchPresented = true }
    }
    private func dismissSearch() {
        searchFocused = false
        showAll = false
        query = ""
        withAnimation(searchMotion) { mode = .explore; feed.searchPresented = false }
    }
}
#Preview("Explore") { ExploreScreen().environmentObject(AccountStore()).environmentObject(PreviewSocialStore()).environmentObject(PreviewRouter()).environmentObject(FeedScrollState()).preferredColorScheme(.dark) }

struct ExplorePostDetail: View {
    let post: DemoPost
    var galleryIDs: [Int]? = nil
    var opensReels: Bool? = nil
    var profileSource: (username: String, section: Int)?
    @ObservedObject private var studio = PreviewStudio.shared
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var router = PreviewRouter()
    @StateObject private var comments = CommentPresenter()
    var body: some View {
        // A publication-date edit can move a tile while the viewer stays open.
        let ids = profileSource.map { studio.profilePosts($0.username, section: $0.section).map(\.id) }
            ?? galleryIDs ?? [post.id]
        NavigationStack(path: $router.path) {
            Group {
                if opensReels ?? (studio.post(post.id)?.type == "reel") {
                    GeometryReader { viewport in
                        ReelsScreen(isActive: router.path.isEmpty, headerInset: viewport.safeAreaInsets.top,
                                    galleryIDs: ids,
                                    initialID: post.id, onClose: { dismiss() })
                            .ignoresSafeArea(.container, edges: .vertical)
                    }
                } else {
                    VStack(spacing: 0) {
                        ZStack {
                            VStack(spacing: 2) {
                                Text("Posts").font(.system(size: 16, weight: .semibold))
                                Text(post.username).font(.system(size: 12)).foregroundStyle(Palette.muted).lineLimit(1)
                            }.padding(.horizontal, 60)
                            HStack {
                                IconButton(symbol: "chevron.left", label: "Back to previous screen") { dismiss() }
                                Spacer()
                                IconButton(symbol: "xmark", label: "Close post") { dismiss() }
                            }
                        }.padding(.horizontal, 12).frame(height: 54)
                        GalleryFeed(ids: ids, initialID: post.id,
                                    isActive: router.path.isEmpty && comments.post == nil,
                                    onEmpty: { dismiss() })
                    }
                }
            }.background(Palette.background).toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: PreviewRoute.self) { route in RouteScreen(route: route) }
                .simultaneousGesture(DragGesture(minimumDistance: 25).onEnded { value in
                    guard router.path.isEmpty, comments.post == nil,
                          value.startLocation.x < 24, value.translation.width > 80,
                          value.translation.width > abs(value.translation.height) * 1.5 else { return }
                    dismiss()
                })
                .accessibilityAction(.escape) { dismiss() }
        }.fullWidthComments(comments).environmentObject(comments).environmentObject(accounts).environmentObject(social).environmentObject(router)
            .foregroundStyle(.white).preferredColorScheme(.dark)
    }
}

// Resolve the current grid IDs against live data, including edits and deletions.
private struct GalleryFeed: View {
    let ids: [Int]
    let initialID: Int
    let isActive: Bool
    let onEmpty: () -> Void
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var positioned = false

    var body: some View {
        let posts = studio.galleryPosts(in: ids)
        GeometryReader { viewport in
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(posts) { item in
                            PostCard(post: studio.demo(item), isActive: isActive)
                                .frame(minHeight: item.id == posts.last?.id ? viewport.size.height : nil, alignment: .top)
                                .id(item.id)
                        }
                    }
                }
                .localFeedRefresh()
                .onAppear {
                    // Anchor once after layout. A persistent scroll binding can
                    // retarget a neighboring row when caption heights change.
                    guard !positioned else { return }
                    positioned = true
                    reader.scrollTo(initialID, anchor: .top)
                }
            }
        }
        .onChange(of: posts.isEmpty, initial: true) { _, empty in
            if empty { onEmpty() }
        }
    }
}
