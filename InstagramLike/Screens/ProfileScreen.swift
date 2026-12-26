import SwiftUI

struct ProfileScreen: View {
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var router: PreviewRouter
    @EnvironmentObject private var social: PreviewSocialStore
    @State private var section = 0
    @State private var panel: String?
    @State private var noteSelection: NoteSelection?
    @State private var showSaved = false
    @State private var showAccounts = false
    @State private var showDashboard = false
    @State private var highlight: PreviewStoryGroup?
    @ObservedObject private var studio = PreviewStudio.shared
    private var profile: PublicProfile { accounts.current }
    private var dashboardCaption: String {
        guard let settings = studio.preferences(profile.username).dashboard else {
            return "Tools and resources just for creators."
        }
        return "\(FeedNumber.compact(settings.views)) views in the last \(settings.periodDays) days"
    }
    private var profileText: String {
        (["@" + profile.username] + [profile.bio, profile.website].compactMap { $0 })
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }
    @EnvironmentObject private var feed: FeedScrollState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var storySpace
    @State private var currentStory: PreviewStoryGroup?
    private var options: ProfileDisplayOptions { studio.preferences(profile.username).display ?? ProfileDisplayOptions() }
    private var creator: Bool {
        options.showDashboard ?? (studio.preferences(profile.username).dashboard != nil || !accounts.isPrivateProfile(profile.username))
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    topBar.id("profile-start")
                    ProfileIdentity(profile: profile, switchAccount: { showAccounts = true },
                                    otherUnread: social.hasOtherUnread(accounts.profiles, excluding: profile.username)) { index in
                        if index == 0 {
                            section = 0
                            withAnimation(reduceMotion ? nil : Motion.chrome) { reader.scrollTo("profile-tabs", anchor: .top) }
                        } else { router.open(.connections(index - 1)) }
                    } portrait: { portrait }
                    ProfileBiography(profile: profile, options: options)
                    ProfileBubblesRow(username: profile.username, isOwn: true).padding(.horizontal, 16).padding(.bottom, 12)
                    if creator { dashboard }
                    actions
                    if studio.showsHighlights(profile.username), !studio.highlights(profile.username).isEmpty {
                        SampleHighlights(username: profile.username, inset: 12) { highlight = $0 }
                            .padding(.top, 12).padding(.bottom, 5)
                    }
                    ProfileTabs(section: $section).padding(.top, 9).id("profile-tabs")
                    StudioProfileGrid(username: profile.username, section: section, isOwn: true)
                }.padding(.bottom, 92).dockScrollSource()
            }
            .localFeedRefresh()
            .trackDock(.profile)
            .scrollIndicators(.hidden)
            .onChange(of: feed.profileReset) { _, _ in
                withAnimation(reduceMotion ? nil : Motion.chrome) { reader.scrollTo("profile-start", anchor: .top) }
            }
        }
        .background(Palette.background)
        .onChange(of: profile.username) { _, _ in section = 0 }
        .sheet(item: $noteSelection) { InboxNoteEditor(selection: $0) }
        .fullScreenCover(isPresented: $showSaved) { SavedPostsScreen() }
        .fullScreenCover(isPresented: $showDashboard) { NavigationStack { DashboardScreen(username: profile.username) }.preferredColorScheme(.dark) }
        .fullScreenCover(item: $highlight) { StoryViewerScreen(groups: [$0], initialIndex: 0) }
        .fullScreenCover(item: $currentStory) { group in
            StoryViewerScreen(groups: [group], initialIndex: 0)
                .previewZoom(from: profile.username, in: storySpace, disabled: reduceMotion)
        }
        .accountSwitcher(isPresented: $showAccounts)
        .sheet(isPresented: Binding(get: { panel != nil }, set: { if !$0 { panel = nil } })) {
            if panel == "Story" { NavigationStack { StudioPostEditor(post: StudioPost.draft(.story, author: profile.username), username: profile.username) } }
            else if panel == "Email" { ProfileContactSheet(username: profile.username, email: options.email ?? "") }
        }
    }
    private var topBar: some View {
        HStack(spacing: 14) {
            CreateContentMenu()
            Spacer(minLength: 0)
            Button {
                withAnimation(reduceMotion ? nil : Motion.chrome) { studio.toggleProfileNote(profile.username) }
            } label: {
                InstagramIcon(symbol: "profile.wave", size: 27)
                    .foregroundStyle(Color(red: 0.02, green: 0.41, blue: 0.95))
                    .frame(width: 40, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityLabel(showsNote ? "Hide profile note" : "Show profile note")
                .accessibilityValue(showsNote ? "Visible" : "Hidden")
                .selectionFeedback(trigger: showsNote)
            IconButton(symbol: "line.3.horizontal", label: "Settings") { router.settingsPresented = true }
        }.padding(.horizontal, 18).frame(height: 50)
    }
    private var dashboard: some View {
        Button { showDashboard = true } label: {
            VStack(alignment: .leading, spacing: 1.5) {
                Text("Your dashboard").font(.system(size: 14, weight: .semibold))
                Text(dashboardCaption).font(.system(size: 12)).foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).frame(height: 56)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain).padding(.horizontal, 16).padding(.bottom, 9)
    }
    private var actions: some View {
        HStack(spacing: 5) {
            Button { router.open(.editProfile) } label: { profileAction("Edit profile") }
            ShareLink(item: profileText) { profileAction("Share profile") }
            if options.showEmail ?? creator {
                Button { panel = "Email" } label: { profileAction("Email") }
                    .contextMenu { Button("Saved", systemImage: "bookmark") { showSaved = true } }
            } else {
                Button { showSaved = true } label: { profileAction("Saved") }
            }
        }.buttonStyle(.plain).foregroundStyle(.white).padding(.horizontal, 16)
    }
    private var showsNote: Bool { studio.showsProfileNote(profile.username) }
    @ViewBuilder private var portrait: some View {
        if showsNote {
            picture.profileNote(note: social.note(for: profile.username)) { noteSelection = social.selectNote(profile.username) }
        } else {
            picture.frame(height: 98, alignment: .bottom)
        }
    }
    private var picture: some View {
        let stories = studio.posts(at: "story", username: profile.username)
        return ZStack(alignment: .bottomTrailing) {
            Button {
                let media = stories.flatMap(\.mediaIDs)
                if media.isEmpty { if showsNote { noteSelection = social.selectNote(profile.username) } }
                else {
                    currentStory = PreviewStoryGroup(username: profile.username, profile: profile,
                        count: media.count, mediaIDs: media, closeFriends: stories.first?.closeFriendsOnly ?? false,
                        audiences: stories.flatMap { post in post.mediaIDs.map { _ in post.closeFriendsOnly ?? false } })
                }
            } label: {
                AccountAvatar(profile: profile, size: stories.isEmpty ? 86 : 78).frame(width: 86, height: 86)
                    .overlay {
                        if !stories.isEmpty {
                            Circle().strokeBorder(stories.first?.closeFriendsOnly == true ? AnyShapeStyle(Palette.closeFriends) : AnyShapeStyle(Palette.story), lineWidth: 2.5)
                        }
                    }
            }.buttonStyle(.plain).allowsHitTesting(!stories.isEmpty || showsNote)
                .accessibilityRemoveTraits(stories.isEmpty && !showsNote ? .isButton : [])
                .accessibilityLabel(stories.isEmpty ? "Profile picture" : "Your story")
                .previewZoomSource(profile.username, in: storySpace, disabled: reduceMotion)
            Button { panel = "Story" } label: {
                InstagramIcon(symbol: "profile.add", size: 12).foregroundStyle(Palette.background)
                    .frame(width: 22, height: 22).background(.white, in: Circle())
                    .background(Palette.background, in: Circle().inset(by: -3)).frame(width: 42, height: 42).contentShape(Rectangle())
            }.buttonStyle(.plain).offset(x: 10, y: 10).accessibilityLabel("Add story")
        }
    }
    private func profileAction(_ name: String) -> some View {
        Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.76)
            .frame(maxWidth: .infinity).frame(height: 32).background(Palette.surface, in: RoundedRectangle(cornerRadius: 8))
    }
}

struct ProfileIdentity<Portrait: View>: View {
    let profile: PublicProfile
    var switchAccount: (() -> Void)?
    var otherUnread = false
    let onMetric: (Int) -> Void
    @ViewBuilder var portrait: () -> Portrait
    @ObservedObject private var studio = PreviewStudio.shared
    var body: some View {
        let counts = studio.counts(profile)
        HStack(alignment: .center, spacing: 21.4) {
            portrait().frame(width: 86, alignment: .bottom)
                // Keep the name and counts near the photo when a taller note
                // adds space above it. Short notes use the natural center.
                .alignmentGuide(VerticalAlignment.center) { size in max(size.height / 2, size.height - 54) }
            VStack(alignment: .leading, spacing: 0) {
                if let switchAccount {
                    Button(action: switchAccount) {
                        HStack(spacing: 5) {
                            displayName
                            InstagramIcon(symbol: "chevron.down", size: 12)
                            if otherUnread { Circle().fill(Palette.notification).frame(width: 8, height: 8) }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityHint("Switch accounts")
                } else { displayName }
                HStack(spacing: 4) {
                    Text(profile.username).font(.system(size: 14, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.68).layoutPriority(1)
                    if profile.verified {
                        VerificationBadge(size: 12)
                        if switchAccount != nil {
                            InstagramIcon(symbol: "profile.status", size: 14)
                                .foregroundStyle(Palette.muted).accessibilityHidden(true)
                        }
                    }
                    if let pronouns = profile.pronouns, !pronouns.isEmpty {
                        Text(pronouns).font(.system(size: 12)).foregroundStyle(Palette.muted).lineLimit(1)
                    }
                }.frame(height: 18).padding(.top, 7)
                GeometryReader { geometry in
                    HStack(spacing: 0) {
                        metric(FeedNumber.engagement(counts.posts), "posts", 0).frame(width: geometry.size.width * 0.295, alignment: .leading)
                        metric(FeedNumber.engagement(counts.followers), "followers", 1).frame(width: geometry.size.width * 0.373, alignment: .leading)
                        metric(FeedNumber.engagement(counts.following), "following", 2).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.frame(height: 37).padding(.top, 7.5)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, switchAccount == nil ? 3 : 1)
        }.padding(.top, 4).padding(.horizontal, 16).padding(.bottom, 12)
    }
    private var displayName: some View {
        Text(profile.name).font(.system(size: 20, weight: .bold)).lineLimit(1).minimumScaleFactor(0.65).frame(height: 25)
    }
    private func metric(_ value: String, _ label: String, _ index: Int) -> some View {
        Button { onMetric(index) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.system(size: 16, weight: .semibold))
                Text(label == "posts" && value == "1" ? "post" : label).font(.system(size: 14))
            }.lineLimit(1).minimumScaleFactor(0.71).frame(height: 37).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct ProfileBiography: View {
    let profile: PublicProfile
    let options: ProfileDisplayOptions
    @State private var linksPresented = false
    private var websites: [String] {
        ([profile.website].compactMap { $0 } + (options.additionalLinks ?? [])).filter { PreviewLinks.website($0) != nil }
    }
    private var category: String {
        [options.showCategory == false ? nil : profile.category, options.aiCreator == true ? "AI creator" : nil]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
    var body: some View {
        if !category.isEmpty || profile.bio?.isEmpty == false || !websites.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                if !category.isEmpty { Text(category).foregroundStyle(Palette.muted) }
                if let bio = profile.bio, !bio.isEmpty {
                    LinkedText(value: bio.trimmingCharacters(in: .whitespacesAndNewlines))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let first = websites.first, let url = PreviewLinks.website(first) {
                    if websites.count == 1 {
                        Link(destination: url) { linkLabel(first) }.padding(.top, 5)
                    } else {
                        Button { linksPresented = true } label: { linkLabel(first) }.buttonStyle(.plain).padding(.top, 5)
                    }
                }
            }.font(.system(size: 14)).padding(.horizontal, 16).padding(.bottom, 12.5)
                .sheet(isPresented: $linksPresented) {
                    NavigationStack {
                        List(websites.indices, id: \.self) { index in
                            if let url = PreviewLinks.website(websites[index]) {
                                Link(destination: url) { Label(websites[index], systemImage: "link") }
                            }
                        }.navigationTitle("Links").navigationBarTitleDisplayMode(.inline)
                    }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
                }
        }
    }
    private func linkLabel(_ name: String) -> some View {
        HStack(spacing: 6) {
            InstagramIcon(symbol: "profile.link", size: 18)
            Text(name.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "")
                 + (websites.count > 1 ? " and \(websites.count - 1) more" : ""))
                .font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.middle)
        }.foregroundStyle(.white)
    }
}

struct ProfileTabs: View {
    @Binding var section: Int
    var tabs: [Int] = [0, 1, 2, 3]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var selectedIndex: Int { tabs.firstIndex(of: section) ?? 0 }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { index in
                let active = section == index
                Button { section = index } label: {
                    InstagramIcon(symbol: [active ? "square.grid.3x3.fill" : "square.grid.3x3",
                                            active ? "play.rectangle.fill" : "play.rectangle",
                                            "arrow.2.squarepath", "person.crop.square"][index], size: 24)
                        .foregroundStyle(active ? .white : Palette.muted)
                        .frame(maxWidth: .infinity).frame(height: 48).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(["Posts", "Reels", "Reposts", "Tagged"][index])
                    .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .overlay(alignment: .bottom) {
            GeometryReader { proxy in
                let step = proxy.size.width / CGFloat(max(tabs.count, 1))
                Rectangle().fill(.white).frame(width: min(64, step * 0.7), height: 2)
                    .position(x: step * (CGFloat(selectedIndex) + 0.5), y: proxy.size.height - 2)
                    .animation(reduceMotion ? nil : Motion.tab, value: selectedIndex)
            }.allowsHitTesting(false)
        }
    }
}

private struct ProfileContactSheet: View {
    let username: String
    @State var email: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                TextField("Contact email", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                if !email.isEmpty { Button("Copy email", systemImage: "doc.on.doc") { UIPasteboard.general.string = email } }
            }
            .navigationTitle("Email").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        let studio = PreviewStudio.shared
                        var prefs = studio.preferences(username)
                        var display = prefs.display ?? ProfileDisplayOptions()
                        display.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
                        prefs.display = display
                        studio.setPreferences(prefs, for: username)
                        dismiss()
                    }
                }
            }
        }.presentationDetents([.medium]).presentationDragIndicator(.visible)
    }
}

struct MutualFollowersRow: View {
    let username: String
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var router: PreviewRouter
    @ObservedObject private var studio = PreviewStudio.shared
    private var names: [String] { studio.mutualFollowers(of: username, viewer: accounts.current.username, known: accounts.savedProfiles.map(\.username)) }
    var body: some View {
        if !names.isEmpty {
            AccountContextLine(prefix: "Followed by", usernames: names, maximumNames: 2, avatarSize: 30, countOthers: true).padding(.vertical, 4)
        }
    }
}

struct ProfileBubblesRow: View {
    let username: String
    var isOwn = false
    @ObservedObject private var studio = PreviewStudio.shared
    @EnvironmentObject private var router: PreviewRouter
    @Environment(\.openURL) private var openURL
    @State private var editing = false
    @State private var selected: StudioProfileBubble?
    var body: some View {
        ProfilePillLayout(spacing: 8) {
            ForEach(studio.profileBubbles(username, includeDefaults: isOwn)) { bubble in
                Button {
                    if bubble.kind == "username", StudioValidation.handle(AccountStore.normalized(bubble.target)) {
                        router.open(.profile(AccountStore.normalized(bubble.target)))
                    } else if bubble.kind == "link", let url = PreviewLinks.website(bubble.target) {
                        openURL(url)
                    } else { selected = bubble }
                } label: {
                    ProfilePill(symbol: bubble.symbol, title: bubble.kind == "username" && bubble.title.hasPrefix("@")
                                ? String(bubble.title.dropFirst()) : bubble.title)
                }.buttonStyle(.plain)
                    .contextMenu { if isOwn { Button("Edit Profile Bubbles") { editing = true } } }
            }
            if isOwn {
                Button { editing = true } label: { ProfilePill(symbol: "plus", title: "Add", secondary: true) }
                    .buttonStyle(.plain).accessibilityLabel("Edit profile bubbles")
            }
        }.sheet(isPresented: $editing) { NavigationStack { StudioBubblesEditor(username: username) } }
            .sheet(item: $selected) { bubble in DemoSheet(title: bubble.title, message: bubble.kind == "music" ? "Music label saved for this profile." : "Channel label saved for this profile.") }
    }
}
#Preview("Profile") { ProfileScreen().environmentObject(AccountStore()).environmentObject(PreviewRouter()).environmentObject(PreviewSocialStore()).environmentObject(FeedScrollState()).preferredColorScheme(.dark) }

private struct ProfilePill: View {
    let symbol: String
    let title: String
    var secondary = false

    var body: some View {
        HStack(spacing: 4) {
            InstagramIcon(symbol: symbol, size: 12)
            Text(verbatim: title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(secondary ? Palette.muted : .white)
        .padding(.horizontal, 8).frame(height: 24)
        .overlay(Capsule().strokeBorder(Palette.surface, lineWidth: 0.67))
        .contentShape(Capsule())
    }
}

// Wrapping pills keep the profile layout compact without clipping longer custom labels.
private struct ProfilePillLayout: Layout {
    var spacing: CGFloat = 8
    private func arrange(_ proposal: ProposedViewSize, _ subviews: Subviews) -> (CGSize, [CGPoint]) {
        let limit = proposal.width ?? 430
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        var points: [CGPoint] = []
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: limit, height: nil))
            if x > 0 && x + size.width > limit { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            points.append(CGPoint(x: x, y: y)); x += size.width + spacing; rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: limit, height: y + rowHeight), points)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { arrange(proposal, subviews).0 }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(ProposedViewSize(width: bounds.width, height: nil), subviews)
        for (index, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + result.1[index].x, y: bounds.minY + result.1[index].y), anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}
