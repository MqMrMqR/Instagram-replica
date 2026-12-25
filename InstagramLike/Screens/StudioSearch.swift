import SwiftUI

struct AccountSearchResults: View {
    let query: String
    let select: (PublicProfile) -> Void
    @EnvironmentObject private var accounts: AccountStore
    private var matches: [PublicProfile] {
        let term = AccountStore.normalized(query)
        return accounts.savedProfiles.filter { term.isEmpty || ($0.username + " " + $0.name).localizedCaseInsensitiveContains(term) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(matches) { profile in
                Button { select(profile) } label: {
                    HStack(spacing: 12) {
                        AccountAvatar(profile: profile, size: 46)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) { Text(profile.username).fontWeight(.semibold); if profile.verified { VerificationBadge(size: 12) } }
                            Text(profile.name).font(.caption).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                    }.frame(maxWidth: .infinity).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            if matches.isEmpty {
                Text("No saved accounts match your search.").font(.caption).foregroundStyle(Palette.muted)
            }
        }.padding(16)
    }
}
struct StudioProfileGrid: View {
    let username: String
    let section: Int
    var isOwn = false
    @State private var creating = false
    @ObservedObject private var studio = PreviewStudio.shared

    var body: some View {
        let posts = studio.profilePosts(username, section: section)
        if posts.isEmpty && section == 0 && isOwn {
            VStack(spacing: 10) {
                FirstPostArt().frame(width: 164, height: 166).accessibilityHidden(true)
                Text("Create your first post").font(.system(size: 22, weight: .bold))
                Text("Share your point of view").font(.system(size: 14)).foregroundStyle(Palette.muted)
                Button { creating = true } label: {
                    Text("Create").font(.system(size: 14, weight: .semibold)).frame(maxWidth: 300).frame(height: 40)
                        .background(Palette.actionBlue, in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain).padding(.horizontal, 24).padding(.top, 5)
            }.frame(maxWidth: .infinity).padding(.top, 38)
                .sheet(isPresented: $creating) {
                    NavigationStack { StudioPostEditor(post: .draft(.post, author: username), username: username) }
                }
        } else if posts.isEmpty {
            let title = switch section {
            case 1: "No reels yet"
            case 2: "No reposts yet"
            case 3: "No tagged posts yet"
            default: "No posts yet"
            }
            let symbol = switch section {
            case 1: "play.rectangle"
            case 2: "arrow.2.squarepath"
            case 3: "person.crop.square"
            default: "camera"
            }
            VStack(spacing: 18) {
                Image(systemName: symbol).font(.system(size: 38, weight: .ultraLight))
                    .frame(width: 86, height: 86).overlay(Circle().stroke(.white, lineWidth: 1.5))
                Text(title).font(.system(size: 23, weight: .bold))
            }.frame(maxWidth: .infinity).frame(minHeight: 286)
        } else {
            PostGallery(posts: posts, presentation: section == 1 ? .reels : .profile,
                pins: section < 2 ? Set(studio.preferences(username).display?.pins ?? []) : [],
                profileSource: (username, section))
        }
    }
}

private struct FirstPostArt: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(.white).frame(width: 103, height: 151)
            VStack(spacing: 6) {
                Capsule().fill(.black).frame(width: 22, height: 3)
                ZStack {
                    Rectangle().fill(Color(red: 1, green: 0.55, blue: 0.79))
                    Circle().fill(.orange).frame(width: 53).offset(x: 30, y: 26)
                    Image(systemName: "paperplane.fill").font(.system(size: 35)).foregroundStyle(.white)
                        .shadow(color: .black, radius: 0, x: 1.5, y: 1.5).rotationEffect(.degrees(18))
                }.frame(width: 88, height: 94).clipped()
                    .overlay(Rectangle().stroke(.black, lineWidth: 2))
                Circle().fill(Color.pink).frame(width: 20).overlay(Circle().stroke(.black, lineWidth: 2))
            }
            ForEach([-1, 1], id: \.self) { direction in
                RoundedRectangle(cornerRadius: 3).fill(Color(red: 0.88, green: 0, blue: 0.69))
                    .frame(width: 27, height: 81).overlay(RoundedRectangle(cornerRadius: 3).stroke(.black, lineWidth: 2))
                    .rotationEffect(.degrees(-27 * Double(direction))).offset(x: 48 * CGFloat(direction), y: -8)
            }
        }
    }
}

struct PostGallery: View {
    enum Presentation { case profile, reels, explore, saved }
    private struct Selection: Identifiable {
        let post: DemoPost
        let ids: [Int]
        let opensReels: Bool
        var id: Int { post.id }
    }
    let posts: [StudioPost]
    var presentation: Presentation = .saved
    var pins: Set<Int> = []
    var profileSource: (username: String, section: Int)?
    var onOpen: () -> Void = {}
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var selected: Selection?
    @Namespace private var tiles
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 1), spacing: 1), count: 3), spacing: 1) {
            ForEach(posts) { post in
                Button {
                    onOpen()
                    selected = Selection(post: studio.demo(post), ids: posts.map(\.id),
                                         opensReels: presentation != .profile && post.type == "reel")
                } label: { tile(post) }.buttonStyle(.plain)
                    .previewZoomSource(post.id, in: tiles, disabled: reduceMotion)
                    .accessibilityLabel((post.type == "reel" ? "Reel by " : "Post by ") + post.username)
                    .accessibilityValue(post.caption)
            }
        }.fullScreenCover(item: $selected) { selection in
            ExplorePostDetail(post: selection.post, galleryIDs: selection.ids, opensReels: selection.opensReels, profileSource: profileSource)
                .previewZoom(from: selection.id, in: tiles, disabled: reduceMotion)
        }
    }
    private func tile(_ post: StudioPost) -> some View {
        Rectangle().fill(.black).aspectRatio(presentation == .reels ? 9.0 / 16 : 0.75, contentMode: .fit)
            .overlay {
                if let id = post.mediaIDs.first { MediaThumbnail(content: studio.content(id)) }
            }.clipped()
            .overlay(alignment: .topTrailing) {
                Group {
                    if pins.contains(post.id) {
                        Image(systemName: "pin.fill").font(.system(size: 15, weight: .semibold)).rotationEffect(.degrees(40))
                    } else if post.type == "reel" {
                        if presentation == .profile || presentation == .saved { InstagramIcon(symbol: "play.rectangle.fill", size: 17) }
                    } else if post.mediaIDs.count > 1 && presentation != .explore {
                        Image(systemName: "square.fill.on.square.fill").font(.system(size: 14, weight: .semibold))
                    }
                }.padding(8).shadow(radius: 3)
            }
            .overlay(alignment: .bottomLeading) {
                if let views = post.views, views > 0, post.type == "reel" || presentation == .explore {
                    LinearGradient(colors: [.clear, .black.opacity(0.28)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 32)
                        .overlay(alignment: .bottomLeading) {
                            HStack(spacing: 4) {
                                InstagramIcon(symbol: "views", size: 12)
                                Text(FeedNumber.compact(views)).lineLimit(1)
                            }.font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, presentation == .explore ? 6 : 8)
                                .padding(.bottom, presentation == .explore ? 6 : 9).shadow(radius: 2)
                        }
                }
            }.foregroundStyle(.white).contentShape(Rectangle())
    }
}

struct SavedPostsScreen: View {
    @EnvironmentObject private var accounts: AccountStore
    @ObservedObject private var studio = PreviewStudio.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let posts = studio.savedPosts(for: accounts.current.username)
        VStack(spacing: 0) {
            HStack {
                GlassCircleButton(symbol: "chevron.left", label: "Back") { dismiss() }
                Spacer()
                VStack(spacing: 2) {
                    Text("Saved").font(.system(size: 17, weight: .semibold))
                    Text("@" + accounts.current.username).font(.system(size: 12)).lineLimit(1).foregroundStyle(Palette.muted)
                }
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }.padding(.horizontal, 14).padding(.vertical, 8)
            if posts.isEmpty {
                ContentUnavailableView("No saved posts yet", systemImage: "bookmark",
                    description: Text("Tap the bookmark on a post or reel to find it here."))
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView { PostGallery(posts: posts) }.scrollIndicators(.hidden).localFeedRefresh()
            }
        }
        .background(Palette.background.ignoresSafeArea())
        .foregroundStyle(.white).preferredColorScheme(.dark)
        .accessibilityAction(.escape) { dismiss() }
    }
}
