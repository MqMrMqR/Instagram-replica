import SwiftUI

struct RouteScreen: View {
    let route: PreviewRoute
    @EnvironmentObject private var accounts: AccountStore
    @ViewBuilder var body: some View {
        switch route {
        case .chat(let username): ChatScreen(username: username).nativeSwipeBack()
        case .chatDetails(let username): ChatDetailsScreen(username: username).nativeSwipeBack()
        case .profile(let username): PublicProfileScreen(username: username).nativeSwipeBack()
        case .activity: ActivityScreen().nativeSwipeBack()
        case .editProfile: StudioAccountEditor(profile: accounts.current, isOwn: true, profilePage: true)
        case .connections(let tab): ConnectionsScreen(selection: tab).nativeSwipeBack()
        case .localPost(let id): LocalPostScreen(id: id).nativeSwipeBack()
        case .accountConnections(let username, let tab): ConnectionsScreen(selection: tab, username: username).nativeSwipeBack()
        }
    }
}
struct LocalProfileHost: View {
    let username: String
    @StateObject private var router = PreviewRouter()
    @StateObject private var comments = CommentPresenter()
    var body: some View {
        NavigationStack(path: $router.path) {
            PublicProfileScreen(username: username)
                .navigationDestination(for: PreviewRoute.self) { RouteScreen(route: $0) }
        }.environmentObject(router).environmentObject(comments).fullWidthComments(comments)
            .preferredColorScheme(.dark).foregroundStyle(.white)
    }
}

struct LocalPostScreen: View {
    let id: Int
    @ObservedObject private var studio = PreviewStudio.shared
    private var post: DemoPost? {
        if let custom = studio.post(id) { return studio.demo(custom) }
        if let sample = DemoContent.posts.first(where: { $0.id == id }) { return sample }
        if (10_000..<10_004).contains(id) {
            let index = id - 10_000
            return DemoPost(id: id, username: [DemoIdentity.lens.handle, "_.wp1", DemoIdentity.orbit.handle, DemoIdentity.melody.handle][index], location: "Original audio", caption: "A small moment", likes: 0, media: SampleMedia.reel(index))
        }
        return nil
    }
    var body: some View {
        VStack(spacing: 0) {
            PreviewBackHeader(title: "Post") { EmptyView() }
            if let post { ScrollView { PostCard(post: post) }.localFeedRefresh() }
            else { ContentUnavailableView("Post unavailable", systemImage: "photo", description: Text("Import the save containing this post first.")) }
        }.background(Palette.background).toolbar(.hidden, for: .navigationBar)
    }
}
