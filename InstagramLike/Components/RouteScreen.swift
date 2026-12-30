import SwiftUI

struct RouteScreen: View {
    let route: PreviewRoute
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var accounts: AccountStore
    @ViewBuilder var body: some View {
        switch route {
        case .chat(let username): ChatScreen(username: username)
        case .chatDetails(let username): ChatDetailsScreen(username: username).nativeSwipeBack()
        case .profile(let username): PublicProfileScreen(username: username).nativeSwipeBack()
        case .activity: ActivityScreen().nativeSwipeBack()
        case .editProfile: StudioAccountEditor(profile: accounts.current, isOwn: true, profilePage: true)
        case .connections(let tab): ConnectionsScreen(selection: tab).nativeSwipeBack()
        case .editPost(let id):
            if let post = PreviewStudio.shared.post(id) {
                StudioPostEditor(post: post, username: post.username, onClose: { dismiss() })
                    .navigationBarBackButtonHidden()
                    .toolbar(.visible, for: .navigationBar)
            } else {
                ContentUnavailableView("Post unavailable", systemImage: "photo")
            }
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
    private var post: DemoPost? { studio.visiblePost(id).map(studio.demo) }
    var body: some View {
        VStack(spacing: 0) {
            PreviewBackHeader(title: "Post") { EmptyView() }
            if let post { ScrollView { PostCard(post: post) }.localFeedRefresh() }
            else { ContentUnavailableView("Post unavailable", systemImage: "photo", description: Text("This post is missing or unavailable to this profile.")) }
        }.background(Palette.background).toolbar(.hidden, for: .navigationBar)
    }
}
