import SwiftUI

struct PublicProfileScreen: View {
    let username: String
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var router: PreviewRouter
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var section = 0
    @State private var panel: String?
    @State private var highlight: PreviewStoryGroup?
    @State private var showingStory: PreviewStoryGroup?
    @State private var selectedNote: NoteSelection?
    private var following: Bool { studio.follows(username, owner: accounts.current.username) }
    private var locked: Bool { !studio.canSeeProfileContent(username, as: accounts.current.username) }
    private var hasStory: Bool { studio.storyEnabled(username) }
    private var profile: PublicProfile {
        accounts.profile(for: username) ?? PublicProfile(username: username, name: PreviewContact.find(username).name, source: "Local preview")
    }
    private var tabs: [Int] {
        studio.profilePosts(username, section: 1).isEmpty ? [0, 2, 3] : [0, 1, 2, 3]
    }
    @Namespace private var storySpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var options: ProfileDisplayOptions { studio.preferences(username).display ?? ProfileDisplayOptions() }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                IconButton(symbol: "chevron.left", label: "Back") { dismiss() }
                Spacer(minLength: 0)
                if following { IconButton(symbol: "bell", label: "Notifications") { panel = "Notifications" } }
                IconButton(symbol: "ellipsis", label: "Profile options") { panel = "Profile options" }
            }.padding(.horizontal, 18).frame(height: 50)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ProfileIdentity(profile: profile) { index in
                            guard !locked else { return }
                            if index == 0 {
                                section = 0
                                withAnimation(reduceMotion ? nil : Motion.chrome) { reader.scrollTo("public-tabs", anchor: .top) }
                            } else { router.open(.accountConnections(username, index - 1)) }
                        } portrait: {
                            let note = social.note(for: username)
                            let picture = avatar.frame(width: 86, height: 86)
                                .previewZoomSource(username, in: storySpace, disabled: reduceMotion)
                            if note.isEmpty || !studio.showsProfileNote(username) {
                                picture.frame(height: 98, alignment: .bottom)
                            } else {
                                picture.profileNote(note: note, isOwn: false) { selectedNote = social.selectNote(username) }
                            }
                        }
                        ProfileBiography(profile: profile, options: options)
                        if !studio.profileBubbles(username).isEmpty {
                            ProfileBubblesRow(username: username).padding(.bottom, 12).padding(.horizontal, 16)
                        }
                        MutualFollowersRow(username: username).padding(.horizontal, 16)
                        actions
                        if locked {
                            ContentUnavailableView("This account is private", systemImage: "lock",
                                description: Text("Follow this account to see their photos and videos."))
                                .padding(.top, 32)
                        } else {
                            if studio.showsHighlights(username), !studio.highlights(username).isEmpty {
                                SampleHighlights(username: username, inset: 12) { highlight = $0 }
                                    .padding(.top, 13).padding(.bottom, 8)
                            }
                            ProfileTabs(section: $section, tabs: tabs).padding(.top, 9).id("public-tabs")
                            StudioProfileGrid(username: profile.username, section: section)
                        }
                    }
                }.scrollIndicators(.hidden).localFeedRefresh()
            }
        }.background(Palette.background).toolbar(.hidden, for: .navigationBar)

            .onChange(of: tabs) { _, values in if !values.contains(section) { section = 0 } }
            .fullScreenCover(item: $highlight) { StoryViewerScreen(groups: [$0], initialIndex: 0) }
            .fullScreenCover(item: $showingStory) { group in
                StoryViewerScreen(groups: [group], initialIndex: 0)
                    .previewZoom(from: username, in: storySpace, disabled: reduceMotion)
            }
            .sheet(item: $selectedNote) { InboxNoteEditor(selection: $0) }
            .sheet(isPresented: Binding(get: { panel != nil }, set: { if !$0 { panel = nil } })) {
                if panel == "Related people" {
                    NavigationStack {
                        ScrollView { AccountSearchResults(query: "") { profile in panel = nil; router.open(.profile(profile.username)) } }
                            .navigationTitle("Discover people").navigationBarTitleDisplayMode(.inline)
                    }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
                } else {
                    DemoSheet(title: panel ?? "", message: "This control is a local preview.")
                }
            }
    }
    private var actions: some View {
        HStack(spacing: 5) {
            Button { studio.toggleFollowing(username, owner: accounts.current.username) } label: {
                HStack(spacing: 4) {
                    Text(following ? "Following" : studio.followButtonTitle(username, owner: accounts.current.username))
                    if following { InstagramIcon(symbol: "chevron.down", size: 11) }
                }.font(.system(size: 14, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 32)
                    .foregroundStyle(studio.isCloseFriend(username, owner: accounts.current.username) ? Palette.closeFriends : .white)
                    .background(following || studio.isCloseFriend(username, owner: accounts.current.username) ? Palette.surface : Palette.actionBlue, in: RoundedRectangle(cornerRadius: 8))
            }
            Button { router.open(.chat(username)) } label: {
                Text("Message").font(.system(size: 14, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 32)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 8))
            }
            Button { panel = "Related people" } label: {
                InstagramIcon(symbol: "person.badge.plus", size: 16).frame(width: 32, height: 32)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 8))
            }.accessibilityLabel("Related people")
        }.buttonStyle(.plain).padding(.horizontal, 16)
    }
    @ViewBuilder private var avatar: some View {
        if hasStory {
            Button {
                let posts = studio.posts(at: "story", username: username)
                let media = posts.flatMap(\.mediaIDs)
                showingStory = PreviewStoryGroup(username: username, profile: profile, count: max(1, media.count), mediaIDs: media,
                    closeFriends: posts.first?.closeFriendsOnly ?? studio.preferences(username).closeStory,
                    audiences: posts.flatMap { post in post.mediaIDs.map { _ in post.closeFriendsOnly ?? false } })
            } label: {
                AccountAvatar(profile: profile, size: 78).padding(3)
                    .overlay(Circle().stroke(studio.posts(at: "story", username: username).first?.closeFriendsOnly == true ? AnyShapeStyle(Palette.closeFriends) : AnyShapeStyle(Palette.story), lineWidth: 2.5))
            }.buttonStyle(.plain).accessibilityLabel("View story")
        } else { AccountAvatar(profile: profile, size: 86) }
    }
}
