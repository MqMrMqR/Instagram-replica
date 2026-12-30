import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct StudioSettingsScreen: View {
    @ObservedObject private var studio = PreviewStudio.shared
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("instagramlike.haptics.enabled") private var haptics = true
    @State private var query = ""
    @State private var openMap = false
    @State private var switching = false
    @State private var exporting = false
    @State private var exportURL: URL?
    @State private var backupBusy = false
    @State private var message: String?
    @State private var reset: String?
    var body: some View {
        NavigationStack {
            Form {
                if !studio.state.enabled {
                    Section { Button("Enable customization") { studio.setCustomization(true) } }
                    footer: { Text("Your saved changes are hidden. Enable customization to edit them.") }
                }
                SettingsTools(query: query, openMap: $openMap, switching: $switching)
                if query.isEmpty || "Preferences customization haptic feedback demo samples".localizedCaseInsensitiveContains(query) {
                    Section {
                        Toggle("Haptic feedback", isOn: $haptics)
                        Toggle("Show sample posts", isOn: Binding(get: { studio.state.showSamples }, set: { studio.showSamples($0) }))
                            .disabled(!studio.state.enabled)
                        Toggle("Enable customization", isOn: Binding(get: { studio.state.enabled }, set: { studio.setCustomization($0) }))
                    } header: { Text("Preferences") } footer: { Text("Turn off customization to preview the original demo. Your edits stay saved.") }
                }
                if query.isEmpty || "Backup export import recover previous save restore".localizedCaseInsensitiveContains(query) {
                    Section {
                        Button("Export Backup") {
                            backupBusy = true
                            Task {
                                do { exportURL = try await studio.exportSave(accounts: accounts, social: social); exporting = true }
                                catch { message = error.localizedDescription }; backupBusy = false
                            }
                        }
                        NavigationLink("Import Backup") {
                            BackupImportScreen(busy: $backupBusy)
                        }
                        Button("Recover Previous Save") {
                            backupBusy = true
                            Task {
                                do { try await studio.recoverPrevious(accounts: accounts, social: social); message = "Previous save restored." }
                                catch { message = error.localizedDescription }; backupBusy = false
                            }
                        }.disabled(!studio.hasRecovery)
                    } header: { Text("Backup") } footer: {
                        Text("Includes accounts, saved posts, conversations, attachments, notes, map pins and imported media. Keep exported files private. Import checks the file and saves a recovery copy before replacing local data.")
                    }
                }
                if query.isEmpty || "Reset messages feed".localizedCaseInsensitiveContains(query) {
                    Section("Reset") {
                        Button("Reset Messages", role: .destructive) { reset = "Messages" }
                        Button("Reset Feed", role: .destructive) { reset = "Feed" }
                    }
                }
                if backupBusy { Section { ProgressView("Processing save… Keep the app open.") } }

                if let error = studio.errorMessage { Section("Storage Error") { Text(error).foregroundStyle(.orange) } }
            }.searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search settings")
                .scrollDismissesKeyboard(.interactively)
                .disabled(backupBusy).interactiveDismissDisabled(backupBusy).navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.disabled(backupBusy) } }
        }.interactiveDismissDisabled(backupBusy).preferredColorScheme(.dark).environment(\.locale, Locale(identifier: "en_US"))
            .environment(\.layoutDirection, .leftToRight)
            .onAppear { studio.migrateSamples() }
            .accountSwitcher(isPresented: $switching)
            .fullScreenCover(isPresented: $openMap) { NotesMapScreen() }
            .fileMover(isPresented: $exporting, file: exportURL) { result in
                if case .failure(let error) = result { message = error.localizedDescription } else { message = "Backup exported." }
                if let folder = exportURL?.deletingLastPathComponent() { try? FileManager.default.removeItem(at: folder) }; exportURL = nil
            }
            .alert("Backup", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") { message = nil } } message: { Text(message ?? "") }
            .confirmationDialog("Reset \(reset ?? "")?", isPresented: Binding(get: { reset != nil }, set: { if !$0 { reset = nil } }), titleVisibility: .visible) {
                Button("Reset \(reset ?? "")", role: .destructive) {
                    let target = reset; reset = nil; backupBusy = true
                    Task {
                        do {
                            try await studio.makeRecoveryCopy(accounts: accounts, social: social)
                            if target == "Messages" { social.resetMessages() }
                            else if studio.resetFeed() { social.resetFeedComments() }
                            else { message = studio.errorMessage ?? "Could not reset the feed." }
                        } catch { message = error.localizedDescription }
                        backupBusy = false
                    }
                }
            } message: {
                Text(reset == "Messages" ? "Deletes conversations and sending preferences for the current account. A recovery copy is saved first." : "Restores sample posts and clears feed comments and activity. Accounts, imported files, and messages are kept. A recovery copy is saved first.")
            }
    }
}

struct StudioPostsHome: View {
    var body: some View {
        List {
            ForEach(["home", "reels", "explore"], id: \.self) { place in
                NavigationLink(place == "home" ? "Home" : place.capitalized) { StudioPostList(location: place) }
            }
            NavigationLink("All Posts") { StudioPostList() }
        }.navigationTitle("Posts")
    }
}
struct StudioPostList: View {
    var location: String? = nil
    var username: String? = nil
    @ObservedObject private var studio = PreviewStudio.shared
    @EnvironmentObject private var accounts: AccountStore
    private var values: [StudioPost] { studio.editablePosts(location: location, username: username) }
    private var title: String { location == "story" ? "Stories" : location == nil ? "Posts" : location!.capitalized }
    var body: some View {
        List {
            NavigationLink("Add \(location == "story" ? "Story" : "Post")") {
                StudioPostEditor(post: StudioPost(id: studio.nextPostID(), username: username ?? accounts.current.username, mediaIDs: [],
                    placements: [location ?? "profile"], contentType: location == "reels" ? "reel" : "post", publishedAt: .now), username: username ?? accounts.current.username)
            }
            Section("Current \(title)") {
                ForEach(values) { post in
                    NavigationLink { StudioPostEditor(post: post, username: post.username) } label: {
                        HStack(spacing: 12) {
                            MediaThumbnail(content: studio.content(post.mediaIDs.first ?? "photo1")).frame(width: 45, height: 58).clipped()
                            VStack(alignment: .leading, spacing: 3) {
                                Text(post.type == "reel" ? "Reel · @" + post.username : "Post · @" + post.username)
                                Text(post.caption.isEmpty ? "No caption" : post.caption).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                if post.closeFriendsOnly == true { Label("Close Friends Only", systemImage: "star.fill").font(.caption2).foregroundStyle(.green) }
                            }
                        }
                    }
                }.onDelete { offsets in offsets.map { values[$0].id }.forEach(studio.removePost) }
            }
        }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { EditButton() }.onAppear { studio.migrateSamples() }
    }
}
// Give each occurrence its own identity, including duplicate photos in older posts.
struct PostMediaOrder {
    struct Entry: Identifiable {
        let id = UUID()
        let mediaID: String
    }
    private(set) var entries: [Entry]
    init(_ ids: [String]) { entries = ids.map { Entry(mediaID: $0) } }
    var ids: [String] { entries.map(\.mediaID) }
    mutating func move(_ offsets: IndexSet, to destination: Int) {
        entries.move(fromOffsets: offsets, toOffset: destination)
    }
}

private struct ReorderPostMedia: View {
    @Binding var mediaIDs: [String]
    @State private var order: PostMediaOrder
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var studio = PreviewStudio.shared
    init(mediaIDs: Binding<[String]>) {
        _mediaIDs = mediaIDs
        _order = State(initialValue: PostMediaOrder(mediaIDs.wrappedValue))
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(order.entries.enumerated()), id: \.element.id) { index, entry in
                        HStack(spacing: 12) {
                            MediaThumbnail(content: studio.content(entry.mediaID)).frame(width: 52, height: 65).clipped()
                            VStack(alignment: .leading, spacing: 4) {
                                Text(index == 0 ? "1 · Cover" : String(index + 1)).font(.subheadline.bold())
                                Label(studio.media(entry.mediaID)?.title ?? "Media",
                                      systemImage: studio.media(entry.mediaID)?.kind == "video" ? "video" : "photo")
                                    .lineLimit(1).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }.onMove { order.move($0, to: $1) }
                } footer: { Text("Drag the handles to change the order. The first item is the cover. Tap Done, then save your post.") }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reorder media").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { mediaIDs = order.ids; dismiss() } }
            }
        }.preferredColorScheme(.dark)
    }
}

struct StudioPostEditor: View {
    @ObservedObject private var studio = PreviewStudio.shared
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @State private var post: StudioPost
    @State private var savedPost = false
    @State private var reordering = false
    @State private var picker = false
    @State private var importing = false
    @State private var error: String?
    @State private var crop: StudioCropRequest?
    private let onClose: (() -> Void)?
    init(post: StudioPost? = nil, username: String, onClose: (() -> Void)? = nil) {
        self.onClose = onClose
        _post = State(initialValue: post ?? StudioPost.draft(.post, author: username))
    }
    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }
    var body: some View {
        Form {
            Section("Content") {
                NavigationLink { StudioAuthorPicker(username: $post.username) } label: { LabeledContent("Author", value: "@" + post.username) }
                TextField("Caption", text: $post.caption, axis: .vertical).lineLimit(3...7)
                TextField("Tags", text: optional($post.tags)).textInputAutocapitalization(.never).autocorrectionDisabled()
                Picker("Type", selection: Binding(get: { post.type }, set: { post.contentType = $0 })) {
                    Text("Post").tag("post"); Text("Reel").tag("reel")
                }.pickerStyle(.menu)
                Toggle("Close Friends Only", isOn: Binding(get: { post.closeFriendsOnly ?? false }, set: { post.closeFriendsOnly = $0 }))
            }
            Section("Media · \(post.mediaIDs.count)") {
                Button("Add Photos and Videos", systemImage: "photo.on.rectangle.angled") { picker = true }
                if post.mediaIDs.count > 1 {
                    Button("Reorder media", systemImage: "arrow.up.arrow.down") { reordering = true }
                }
                ForEach(Array(post.mediaIDs.enumerated()), id: \.offset) { index, id in
                    HStack {
                        MediaThumbnail(content: studio.content(id)).id(id).frame(width: 55, height: 68).clipped()
                        VStack(alignment: .leading, spacing: 4) {
                            Text(index == 0 ? "1 · Cover" : String(index + 1)).font(.subheadline.bold())
                            Text(studio.media(id)?.title ?? id).lineLimit(1).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if post.mediaIDs.count > 1 {
                            Menu {
                                if index > 0 {
                                    Button("Make cover", systemImage: "photo") { move(index, to: 0) }
                                    Button("Move earlier", systemImage: "arrow.up") { move(index, to: index - 1) }
                                }
                                if index + 1 < post.mediaIDs.count {
                                    Button("Move later", systemImage: "arrow.down") { move(index, to: index + 2) }
                                }
                            } label: { Image(systemName: "arrow.up.arrow.down").frame(width: 30, height: 44) }
                                .buttonStyle(.borderless).accessibilityLabel("Move item \(index + 1)")
                        }
                        if studio.media(id)?.kind == "image" {
                            Button("Crop", systemImage: "crop") { crop = StudioCropRequest(content: studio.content(id), title: studio.media(id)?.title ?? "Photo", mediaIndex: index) }
                                .labelStyle(.iconOnly).buttonStyle(.borderless).accessibilityLabel("Crop photo \(index + 1)")
                        }
                        Button(role: .destructive) { post.mediaIDs.remove(at: index) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless).accessibilityLabel("Remove item \(index + 1)")
                    }
                }
            }
            Section {
                StudioCountField(title: "Views", value: Binding(get: { post.views ?? 0 }, set: { post.views = $0 }))
                StudioCountField(title: "Viewers", value: Binding(get: { post.insightViewers ?? 0 }, set: { post.insightViewers = $0 }))
                StudioCountField(title: "Follows", value: Binding(get: { post.insightFollows ?? 0 }, set: { post.insightFollows = $0 }))
                StudioCountField(title: "Likes", value: $post.likes)
                StudioCountField(title: "Reposts", value: $post.reposts)
                StudioCountField(title: "Shares", value: $post.shares)
                StudioCountField(title: "Saves", value: $post.saves)
                Toggle("Override Comment Count", isOn: Binding(
                    get: { post.usesCustomCommentCount },
                    set: { enabled in
                        if enabled { post.comments = social.automaticCommentCount(for: post) }
                        post.overrideCommentCount = enabled
                    }
                ))
                if post.usesCustomCommentCount {
                    StudioCountField(title: "Comment Count", value: $post.comments)
                } else {
                    LabeledContent("Automatic Count", value: String(social.automaticCommentCount(for: post)))
                }
                NavigationLink("Comments") { StudioCommentsEditor(post: post.id) }
            } header: { Text("Statistics") } footer: { Text("The count follows the comments on this post. Turn on the override to display a fixed number, including zero.") }
            Section("People on This Post") {
                NavigationLink { StudioEngagementAccounts(title: "Liked By", usernames: optionalList($post.likedBy)) } label: { LabeledContent("Liked By", value: String(post.likedBy?.count ?? 0)) }
                NavigationLink { StudioEngagementAccounts(title: "Reposted By", usernames: optionalList($post.repostedBy)) } label: { LabeledContent("Reposted By", value: String(post.repostedBy?.count ?? 0)) }
                Text("Selected accounts appear as profile bubbles over the media. These lists do not change the displayed statistics.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Publication Date") {
                if let published = post.publishedAt {
                    DatePicker("Published On", selection: Binding(get: { post.publishedAt ?? published }, set: { post.publishedAt = $0 }), displayedComponents: [.date, .hourAndMinute])
                } else {
                    Button("Set publication date") { post.publishedAt = .now }
                    Text("Undated posts appear after dated posts.").font(.footnote).foregroundStyle(.secondary)
                }
                Picker("Display", selection: Binding(get: { post.dateStyle ?? "relative" }, set: { post.dateStyle = $0 })) {
                    Text("Time Ago").tag("relative"); Text("Full Date").tag("date"); Text("Custom Text").tag("custom")
                }
                if post.dateStyle == "custom" { TextField("For example: 1 week ago", text: optional($post.customDateLabel)) }
                if post.publishedAt != nil || post.dateStyle == "custom" {
                    Text(PostDateLabel.text(date: post.publishedAt, style: post.dateStyle, custom: post.customDateLabel)).font(.footnote).foregroundStyle(.secondary)
                }
                Text("Published On controls the order. Custom text only changes the label.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Show In") {
                ForEach(StudioPost.locations, id: \.self) { key in
                    Toggle(key == "story" ? "Stories" : key == "highlight" ? "Highlights" : key.capitalized,
                        isOn: Binding(get: { post.placements.contains(key) }, set: { if $0 { post.placements.insert(key) } else { post.placements.remove(key) } }))
                }
                if post.placements.contains("highlight") { TextField("Highlight Title", text: $post.highlightTitle) }
                Picker("Aspect Ratio", selection: $post.aspectRatio) {
                    if ![0.5625, 0.8, 1, 1.333].contains(post.aspectRatio) { Text("Custom Crop").tag(post.aspectRatio) }
                    Text("Portrait · 9:16").tag(0.5625); Text("Portrait · 4:5").tag(0.8); Text("Square · 1:1").tag(1.0); Text("Landscape · 4:3").tag(1.333)
                }
            }
        }.navigationTitle(editorTitle).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
                ToolbarItem(placement: .cancellationAction) {
                    if onClose != nil || studio.post(post.id) == nil { Button("Cancel") { close() } }
                }
            }
            .alert("Unable to save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
            .alert("Saved", isPresented: $savedPost) {
                Button("Done") { close() }
            } message: {
                Text("\(post.likes) likes · \(social.commentTotal(post.id)) comments · \(post.reposts) reposts · \(post.shares) shares · \(post.saves) saves")
            }
            // Stay in the editor's stack. A sheet above the full-screen gallery
            // and options panel can tear down the editor before a pick returns.
            .navigationDestination(isPresented: $picker) {
                MediaLibraryBrowser(purpose: .append, busy: $importing) { items in
                    post.mediaIDs.append(contentsOf: items.map(\.id))
                    picker = false
                }
                .navigationTitle("Media Library")
                .navigationBarTitleDisplayMode(.inline)
                .navigationBarBackButtonHidden(importing)
                .interactiveDismissDisabled(importing)
            }
            .sheet(isPresented: $reordering) { ReorderPostMedia(mediaIDs: $post.mediaIDs) }
            .fullScreenCover(item: $crop) { request in
                StudioImageCropper(request: request) { item, ratio in
                    guard let index = request.mediaIndex, post.mediaIDs.indices.contains(index) else { return }
                    post.mediaIDs[index] = item.id; post.aspectRatio = ratio
                }
            }
    }
    private func move(_ index: Int, to destination: Int) {
        guard post.mediaIDs.indices.contains(index), (0...post.mediaIDs.count).contains(destination) else { return }
        post.mediaIDs.move(fromOffsets: IndexSet(integer: index), toOffset: destination)
    }
    private var editorTitle: String {
        let prefix = studio.post(post.id) == nil ? "New " : "Edit "
        return prefix + (post.placements.contains("story") ? "Story" : post.type == "reel" ? "Reel" : "Post")
    }
    private func optional(_ value: Binding<String?>) -> Binding<String> { Binding(get: { value.wrappedValue ?? "" }, set: { value.wrappedValue = $0 }) }
    private func optionalList(_ value: Binding<[String]?>) -> Binding<[String]> { Binding(get: { value.wrappedValue ?? [] }, set: { value.wrappedValue = $0 }) }
    private func save() {
        post.username = AccountStore.normalized(post.username)
        guard StudioValidation.handle(post.username), !post.mediaIDs.isEmpty, !post.placements.isEmpty,
              [post.likes, post.comments, post.reposts, post.shares, post.saves, post.views ?? 0].allSatisfy({ $0 >= 0 }) else { error = "Choose a valid author, at least one media item and location, and nonnegative statistics."; return }
        if accounts.profile(for: post.username) == nil,
           !accounts.saveLocal(PublicProfile(username: post.username, name: post.username, source: "Local customization")) {
            error = "Could not save this author."; return
        }
        let editing = studio.post(post.id) != nil
        guard studio.save(post) else { error = studio.errorMessage ?? "Could not save this post."; return }
        if post.placements.contains("story") {
            var prefs = studio.preferences(post.username)
            prefs.hasStory = true; prefs.storyCustomized = true
            guard studio.setPreferences(prefs, for: post.username) else {
                error = "Story saved, but visibility was not updated. Try saving again."; return
            }
        }
        if editing { savedPost = true } else { close() }
    }
}
struct StudioCountField: View {
    let title: String
    @Binding var value: Int
    var body: some View { HStack { Text(title); Spacer(); TextField("0", value: $value, format: .number.grouping(.never)).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 140) } }
}
enum StudioValidation {
    static func handle(_ value: String) -> Bool { value.range(of: #"^[a-z0-9._]{1,30}$"#, options: .regularExpression) != nil }
}
struct StudioAuthorPicker: View {
    @Binding var username: String
    @EnvironmentObject private var accounts: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private var normalized: String { AccountStore.normalized(query) }
    var body: some View {
        List {
            ForEach(accounts.savedProfiles.filter { query.isEmpty || ($0.username + " " + $0.name).localizedCaseInsensitiveContains(query) }) { value in
                Button { username = value.username; dismiss() } label: {
                    HStack { AccountAvatar(profile: value, size: 36); Text(value.username); Spacer(); if username == value.username { Image(systemName: "checkmark") } }
                }
            }
            if StudioValidation.handle(normalized) {
                Button("Use @\(normalized) Locally") {
                    if accounts.profile(for: normalized) == nil { accounts.saveLocal(PublicProfile(username: normalized, name: normalized, source: "Local customization")) }
                    username = normalized; dismiss()
                }
            }
        }.searchable(text: $query, prompt: "Name or username").textInputAutocapitalization(.never).autocorrectionDisabled().navigationTitle("Select Author")
    }
}
struct StudioAccountList: View {
    @EnvironmentObject private var accounts: AccountStore
    @State private var query = ""
    var body: some View {
        List {
            Section {
                NavigationLink("Update my profile from Instagram") {
                    StudioAccountEditor(profile: accounts.current, isOwn: true)
                }
            }
            Section {
                NavigationLink {
                    StudioAccountEditor(profile: nil, isOwn: true, activateOnSave: true)
                } label: {
                    Label("Create New Account", systemImage: "person.crop.circle.badge.plus")
                }
                ForEach(accounts.savedProfiles.filter { query.isEmpty || ($0.username + " " + $0.name).localizedCaseInsensitiveContains(query) }) { profile in
                    NavigationLink { StudioAccountEditor(profile: profile, isOwn: accounts.current.username == profile.username) } label: {
                        HStack { AccountAvatar(profile: profile, size: 40); VStack(alignment: .leading) { Text(profile.username); Text(profile.name).font(.caption).foregroundStyle(.secondary) } }
                    }.swipeActions {
                        if profile.username != accounts.current.username {
                            Button("Switch") { accounts.select(profile) }.tint(.indigo)
                        }
                    }.contextMenu { Button("Use as My Preview Account") { accounts.select(profile) } }
                }
            } header: { Text("Saved accounts") } footer: { Text("Tap to edit a profile. Swipe left to switch accounts.") }
        }
        .searchable(text: $query, prompt: "Search saved accounts")
        .textInputAutocapitalization(.never).autocorrectionDisabled()
        .navigationTitle("Accounts").navigationBarTitleDisplayMode(.inline)
    }
}
struct StudioAccountEditor: View {
    var isOwn = false
    private let profilePage: Bool
    private let countsOnly: Bool
    @State private var savedSummary: String?
    @State private var originalProfile: PublicProfile?
    @State private var originalPrefs: AccountPreferences?
    @State private var showingImport = false
    @State private var importedPicture: Data?
    @State private var isSaving = false
    @State private var discardDraft = false
    private var changed: Bool {
        guard let originalProfile, let originalPrefs else { return false }
        return originalProfile != profile || originalPrefs != preferences || display != (originalPrefs.display ?? ProfileDisplayOptions()) || importedPicture != nil
    }
    @State private var display: ProfileDisplayOptions
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @ObservedObject private var studio = PreviewStudio.shared
    @Environment(\.dismiss) private var dismiss
    @State private var profile: PublicProfile
    @State private var preferences: AccountPreferences
    @State private var storyVisibilityEdited = false
    @State private var editingOwner: String?
    @State private var avatar = false
    @State private var avatarCrop: StudioCropRequest?
    @State private var error: String?
    private let originalUsername: String?
    private let activateOnSave: Bool
    init(profile: PublicProfile?, isOwn: Bool = false, activateOnSave: Bool = false, profilePage: Bool = false, countsOnly: Bool = false) {
        self.countsOnly = countsOnly
        self.profilePage = profilePage
        self.isOwn = isOwn
        self.activateOnSave = activateOnSave
        originalUsername = profile?.username
        let value = profile ?? PublicProfile(username: "", name: "", source: "Local customization")
        _profile = State(initialValue: value.countDraft)
        var prefs = PreviewStudio.shared.preferences(value.username)
        if profile != nil && prefs.highlights.isEmpty && prefs.highlightsCustomized != true { prefs.highlights = PreviewStudio.shared.highlights(value.username) }
        _preferences = State(initialValue: prefs)
        _display = State(initialValue: prefs.display ?? ProfileDisplayOptions())
    }
    private var counts: some View {
        Section {
            ProfileCountRows(profile: $profile, preferences: $preferences, username: originalUsername ?? "")
        } header: { Text("Profile counts") } footer: {
            Text("Automatic totals follow posts, reels and connections. Override freezes one number. Tap Save to apply your edits.")
        }
    }
    // Use the same draft lists for relationship switches and count previews.
    private func relationship(_ list: WritableKeyPath<AccountPreferences, [String]>) -> Binding<Bool> {
        let owner = editingOwner ?? accounts.current.username
        return Binding(get: { preferences[keyPath: list].contains(owner) }, set: { enabled in
            var users = preferences[keyPath: list].filter { $0 != owner }
            if enabled { users.append(owner) }
            preferences[keyPath: list] = users
        })
    }
    private var studioForm: some View {
        Form {
            if originalUsername == nil || isOwn {
                Section {
                    Button { showingImport = true } label: {
                        Label("Fill from Instagram", systemImage: "person.crop.circle.badge.arrow.down")
                    }
                } footer: { Text("Use a screenshot, data export or professional login. Review everything here before saving.") }
            }
            Section("Profile") {
                LabeledContent("Name") { TextField("Name", text: $profile.name).multilineTextAlignment(.trailing) }
                LabeledContent("Username") { TextField("username", text: $profile.username).textInputAutocapitalization(.never).autocorrectionDisabled().multilineTextAlignment(.trailing) }
                Button { avatar = true } label: { HStack { Text("Profile Picture"); Spacer()
                    if let data = importedPicture, let image = UIImage(data: data) {
                        Image(uiImage: image).resizable().scaledToFill().frame(width: 48, height: 48).clipShape(Circle())
                    } else { AccountAvatar(profile: profile, size: 48) } } }
                if profile.localAvatar != nil {
                    Button("Crop Current Picture", systemImage: "crop") { cropPicture() }
                }
                TextField("Bio", text: optional($profile.bio), axis: .vertical).lineLimit(2...6)
                TextField("Pronouns", text: optional($profile.pronouns))
                TextField("Category", text: optional($profile.category))
                TextField("Website", text: optional($profile.website)).textInputAutocapitalization(.never).autocorrectionDisabled()
                Toggle("Verified", isOn: $profile.verified)
                PrivateAccountToggle(preferences: $preferences)
            }
            counts
            if let username = originalUsername {
                Section("Content") {
                    NavigationLink("Posts") { StudioPostList(username: username) }
                    NavigationLink("Highlights") { StudioHighlightsList(username: username) }
                    NavigationLink("Stories") { StudioPostList(location: "story", username: username) }
                    NavigationLink("Profile Bubbles") { StudioBubblesEditor(username: username) }
                }
            } else { Section { Text("Save the account first to add posts, stories, and highlights.").font(.footnote).foregroundStyle(.secondary) } }
            if !isOwn && originalUsername != nil {
                Section("Relationship") {
                    Toggle("Follows Me", isOn: relationship(\.following))
                    Toggle("I Follow This Account", isOn: relationship(\.followers))
                    Toggle("Close Friend", isOn: $preferences.isCloseFriend)
                    Toggle("Adds Me to Close Friends", isOn: $preferences.addedMeToCloseFriends)
                }
            }
            Section {
                Toggle("Has an Active Story", isOn: Binding(get: { preferences.hasStory }, set: { preferences.hasStory = $0; storyVisibilityEdited = true }))
            } header: { Text("Story Visibility") } footer: { Text("Set Close Friends Only separately for each story in Stories.") }
            if let error { Text(error).foregroundStyle(.red) }
        }
    }
    var body: some View {
        Group {
            if countsOnly { Form { counts } }
            else if profilePage, let username = originalUsername {
                EditProfilePage(username: username, profile: $profile, preferences: $preferences, display: $display,
                                choosePicture: { avatar = true }, cropPicture: { cropPicture() },
                                storyEdited: { storyVisibilityEdited = true })
            } else { studioForm }
        }
        .navigationTitle(countsOnly ? "Profile counts" : profilePage ? "Edit profile" : (originalUsername.map { isOwn ? "My Account" : $0 } ?? "New Account"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .alert("Check your profile", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
            .alert("Saved", isPresented: Binding(get: { savedSummary != nil }, set: { if !$0 { savedSummary = nil } })) {
                Button("Done") { dismiss() }
            } message: { Text(savedSummary ?? "") }
            .safeAreaInset(edge: .bottom) {
                if changed {
                    HStack {
                        Label("Unsaved changes", systemImage: "pencil.circle").font(.subheadline)
                        Spacer()
                        Button("Save changes") { commitDraft() }.buttonStyle(.borderedProminent)
                    }.padding(.horizontal).padding(.vertical, 8).background(.regularMaterial)
                }
            }
            .disabled(isSaving)
            .interactiveDismissDisabled(isSaving || changed)
            .navigationBarBackButtonHidden(changed && !activateOnSave)
            .confirmationDialog("Discard unsaved changes?", isPresented: $discardDraft, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                if changed && !activateOnSave {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { discardDraft = true }.disabled(isSaving)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { commitDraft() }.disabled(isSaving || !changed)
                }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { KeyboardDismissal.dismiss() } }
            }
            .sheet(isPresented: $showingImport) {
                ProfileImportView { snapshot in
                    if let originalUsername, let user = snapshot.username, AccountStore.normalized(user) != originalUsername {
                        error = "This profile belongs to a different username. Create a new account to import it."; return
                    }
                    snapshot.fill(&profile, local: studio.localCounts(originalUsername ?? snapshot.username ?? "", draft: preferences))
                    importedPicture = snapshot.picture
                }
            }
            .onAppear {
                guard editingOwner == nil else { return }
                editingOwner = accounts.current.username
                let scoped = studio.preferences(originalUsername ?? profile.username, viewer: accounts.current.username)
                preferences.isFollowing = scoped.isFollowing; preferences.followsMe = scoped.followsMe
                preferences.isCloseFriend = scoped.isCloseFriend; preferences.addedMeToCloseFriends = scoped.addedMeToCloseFriends
                originalProfile = profile; originalPrefs = preferences
            }
            .sheet(isPresented: $avatar) { StudioMediaPicker(onlyImages: true, cropMode: .avatar) { item in importedPicture = nil; profile.localAvatar = "studio:" + item.id } }
            .fullScreenCover(item: $avatarCrop) { request in
                StudioImageCropper(request: request, mode: .avatar) { item, _ in importedPicture = nil; profile.localAvatar = "studio:" + item.id }
            }
    }
    private func cropPicture() {
        guard let source = profile.localAvatar else { return }
        let content: MediaContent = source.hasPrefix("studio:") ? studio.content(String(source.dropFirst(7))) : .imageAsset(source)
        avatarCrop = StudioCropRequest(content: content, title: "Profile picture")
    }
    private func optional(_ value: Binding<String?>) -> Binding<String> { Binding(get: { value.wrappedValue ?? "" }, set: { value.wrappedValue = $0.isEmpty ? nil : $0 }) }
    private func commitDraft() {
        guard !isSaving else { return }
        KeyboardDismissal.dismiss()
        isSaving = true
        Task { await save(); isSaving = false }
    }
    private func save() async {
        for key in ProfileMetric.allCases {
            if let raw = profile[key], ProfileMetric.parse(raw) == nil {
                error = "Enter a valid \(key.rawValue) count, such as 0, 1234 or 16.8K, or switch off Override."; return
            }
        }
        profile.username = AccountStore.normalized(profile.username)
        guard !preferences.followers.contains(profile.username), !preferences.following.contains(profile.username) else {
            error = "Remove this profile from its own follower or following list before saving."; return
        }
        let names = [profile.username] + preferences.followers + preferences.following
        guard !profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, names.allSatisfy(StudioValidation.handle) else { error = "Enter a name and valid usernames."; return }
        if profile.username != originalUsername && accounts.profile(for: profile.username) != nil { error = "This username is already saved. Edit the existing account instead."; return }
        if let data = importedPicture {
            do {
                let media = try await studio.importMedia(data: data, type: .jpeg, title: "Profile picture")
                profile.localAvatar = "studio:" + media.id; importedPicture = nil
            } catch { self.error = error.localizedDescription; return }
        }
        let previous = accounts.archive()
        profile.source = "Local customization"; profile.updatedAt = Date()
        guard accounts.saveLocal(profile, replacing: originalUsername, privateProfile: originalUsername == nil, activate: activateOnSave) else {
            error = studio.errorMessage ?? "Could not save the profile."; return
        }
        if let old = originalUsername, old != profile.username { studio.rename(old, to: profile.username); social.rename(old, to: profile.username) }
        // Highlights save independently; do not overwrite edits made in their nested screen.
        let latest = studio.preferences(profile.username)
        if !storyVisibilityEdited { preferences.hasStory = latest.hasStory }
        preferences.highlights = latest.highlights; preferences.highlightsCustomized = latest.highlightsCustomized
        preferences.profileBubbles = originalUsername == nil ? [] : latest.profileBubbles
        preferences.dashboard = latest.dashboard
        if profilePage {
            display.additionalLinks = display.additionalLinks?.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            preferences.display = display
        } else {
            preferences.display = latest.display
        }
        if storyVisibilityEdited { preferences.storyCustomized = true }
        else { preferences.storyCustomized = latest.storyCustomized }
        if !isOwn, let editingOwner, editingOwner != profile.username {
            preferences.isFollowing = preferences.followers.contains(editingOwner)
            preferences.followsMe = preferences.following.contains(editingOwner)
        }
        guard studio.setPreferences(preferences, for: profile.username, owner: isOwn ? nil : editingOwner) else {
            accounts.restore(previous)
            error = studio.errorMessage ?? "Could not save profile settings. Check storage and try again."; return
        }
        let totals = studio.counts(profile)
        originalProfile = profile; originalPrefs = preferences
        if activateOnSave || (isOwn && originalUsername != profile.username) { dismiss() }
        else { savedSummary = "@\(profile.username)\n\(totals.posts) posts · \(totals.followers) followers · \(totals.following) following" }
    }
}

// The profile editor uses the same draft, photo cropper and save path as the
// studio. Opening a child screen never commits a half-edited profile.
private struct EditProfilePage: View {
    let username: String
    @Binding var profile: PublicProfile
    @Binding var preferences: AccountPreferences
    @Binding var display: ProfileDisplayOptions
    let choosePicture: () -> Void
    let cropPicture: () -> Void
    let storyEdited: () -> Void
    @EnvironmentObject private var accounts: AccountStore
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var photoOptions = false
    private var banners: [StudioProfileBubble] { studio.profileBubbles(username, includeDefaults: true) }
    private var professional: Bool { display.showDashboard ?? (preferences.dashboard != nil || !accounts.isPrivateProfile(username)) }
    private func flag(_ value: Binding<Bool?>, fallback: Bool) -> Binding<Bool> {
        Binding(get: { value.wrappedValue ?? fallback }, set: { value.wrappedValue = $0 })
    }
    private func text(_ value: Binding<String?>) -> Binding<String> {
        Binding(get: { value.wrappedValue ?? "" }, set: { value.wrappedValue = $0.isEmpty ? nil : $0 })
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                picture
                Divider()
                entry("Name", field: $profile.name)
                entry("Username", field: $profile.username, literal: true)
                entry("Pronouns", field: text($profile.pronouns))
                entry("Bio", field: text($profile.bio), multiline: true)
                link("Links", value: String((profile.website?.isEmpty == false ? 1 : 0) + (display.additionalLinks?.count ?? 0))) {
                    ProfileLinksEditor(primary: text($profile.website), additional: $display.additionalLinks)
                }
                link("Channels", value: String(banners.filter { $0.kind == "channel" }.count)) { StudioBubblesEditor(username: username) }
                link("Banners", value: String(banners.count), caption: "Add music, profiles and more.") { StudioBubblesEditor(username: username) }
                link("Reorder grid") { ProfileGridEditor(username: username, display: $display) }
                link("Gender", value: display.gender ?? "") {
                    Form { TextField("Gender", text: text($display.gender)) }.navigationTitle("Gender")
                }
                Toggle(isOn: flag($display.aiCreator, fallback: false)) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("AI creator")
                        Text("Display a label for an AI-generated persona.").font(.system(size: 12)).foregroundStyle(Palette.muted)
                    }
                }.tint(Palette.actionBlue).padding(.vertical, 11)
                Divider()
                Text("Profile information").fontWeight(.semibold).padding(.top, 18).padding(.bottom, 10)
                link("Category", value: profile.category ?? "") {
                    Form {
                        TextField("Category", text: text($profile.category))
                        Toggle("Display category", isOn: flag($display.showCategory, fallback: true))
                    }.navigationTitle("Category")
                }
                link("Contact options", value: (display.showEmail ?? professional) ? "Email" : "") {
                    Form {
                        Toggle("Display email button", isOn: flag($display.showEmail, fallback: professional))
                        TextField("Contact email", text: text($display.email)).keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }.navigationTitle("Contact options")
                }
                link("Profile counts", value: "Posts & connections") {
                    Form {
                        Section {
                            ProfileCountRows(profile: $profile, preferences: $preferences, username: username)
                        } footer: { Text("Switch on Override to freeze one total. Return to Edit profile and tap Save.") }
                    }.navigationTitle("Profile counts").navigationBarTitleDisplayMode(.inline)
                }
                PrivateAccountToggle(preferences: $preferences).padding(.vertical, 10)
                Divider()
                link("Profile display") { visibility }
                link("Posts and stories") {
                    List {
                        NavigationLink("Posts") { StudioPostList(username: username) }
                        NavigationLink("Stories") { StudioPostList(location: "story", username: username) }
                        NavigationLink("Highlights") { StudioHighlightsList(username: username) }
                        Toggle("Has an active story", isOn: Binding(get: { preferences.hasStory }, set: { preferences.hasStory = $0; storyEdited() }))
                    }.navigationTitle("Posts and stories")
                }
            }.font(.system(size: 14)).padding(.horizontal, 16).padding(.bottom, 32)
        }.scrollDismissesKeyboard(.interactively).background(Palette.background.ignoresSafeArea())
            .confirmationDialog("Profile picture", isPresented: $photoOptions) {
                Button("Choose a photo", action: choosePicture)
                if profile.localAvatar != nil { Button("Crop current picture", action: cropPicture) }
                Button("Cancel", role: .cancel) {}
            }
    }
    private var picture: some View {
        Button { photoOptions = true } label: {
            VStack(spacing: 12) {
                HStack(spacing: 16) {
                    AccountAvatar(profile: profile, size: 80)
                    Image(systemName: "face.smiling").font(.system(size: 25)).foregroundStyle(.white)
                        .frame(width: 80, height: 80).overlay(Circle().strokeBorder(Palette.surface))
                }
                Text("Edit picture or avatar").fontWeight(.medium).foregroundStyle(Palette.linkBlue)
            }.frame(maxWidth: .infinity).padding(.vertical, 18)
        }.buttonStyle(.plain)
    }
    private var visibility: some View {
        Form {
            Toggle("Your dashboard", isOn: flag($display.showDashboard, fallback: professional))
            Toggle("Show highlights", isOn: flag($display.showHighlights, fallback: studio.showsHighlights(username)))
            Toggle("Show note on profile", isOn: flag($display.showProfileNote, fallback: true))
            Toggle("Display category", isOn: flag($display.showCategory, fallback: true))
            Toggle("Verified", isOn: $profile.verified)

        }.navigationTitle("Profile display")
    }
    private func entry(_ name: String, field: Binding<String>, literal: Bool = false, multiline: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(name).frame(width: 88, alignment: .leading)
                TextField(name, text: field, axis: multiline ? .vertical : .horizontal)
                    .lineLimit(1...(multiline ? 10 : 1)).textInputAutocapitalization(literal ? .never : .sentences)
                    .autocorrectionDisabled(literal)
            }.padding(.vertical, 14).frame(minHeight: 48)
            Divider()
        }
    }
    private func link<Destination: View>(_ title: String, value: String = "", caption: String? = nil,
                                        @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if let caption { Text(caption).font(.system(size: 12)).foregroundStyle(Palette.muted) }
                }
                Spacer()
                Text(value).foregroundStyle(Palette.muted).lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 13)).foregroundStyle(Palette.muted)
            }.frame(minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

private struct PrivateAccountToggle: View {
    @Binding var preferences: AccountPreferences
    var body: some View {
        Toggle(isOn: Binding(get: { preferences.requiresApproval == true },
                             set: { preferences.requiresApproval = $0 ? true : nil })) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Private account")
                Text("Approve new followers in Activity. Only followers can see your posts, stories and notes. Going public clears pending requests.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }.tint(Palette.actionBlue)
    }
}

private struct ProfileLinksEditor: View {
    @Binding var primary: String
    @Binding var additional: [String]?
    private var extras: Binding<[String]> { Binding(get: { additional ?? [] }, set: { additional = $0 }) }
    var body: some View {
        Form {
            Section("Website") { TextField("Link", text: $primary) }
            Section("Other links") {
                ForEach(Array(extras.wrappedValue.indices), id: \.self) { index in
                    TextField("Link", text: Binding(get: {
                        let values = extras.wrappedValue
                        return values.indices.contains(index) ? values[index] : ""
                    }, set: { if extras.wrappedValue.indices.contains(index) { extras.wrappedValue[index] = $0 } }))
                }
                    .onDelete { extras.wrappedValue.remove(atOffsets: $0) }
                Button("Add link", systemImage: "plus") { extras.wrappedValue.append("") }
            }
        }.keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().navigationTitle("Links")
    }
}

private struct ProfileGridEditor: View {
    let username: String
    @Binding var display: ProfileDisplayOptions
    @ObservedObject private var studio = PreviewStudio.shared
    private var ordered: [StudioPost] {
        PreviewStudio.arranged(studio.posts(at: "profile", username: username), display: display, reels: false)
    }
    var body: some View {
        let items = ordered
        let itemIDs = Set(items.map(\.id))
        let pins = (display.pins ?? []).filter { itemIDs.contains($0) }
        List {
            Section {
                ForEach(items) { post in
                    HStack(spacing: 12) {
                        if let id = post.mediaIDs.first {
                            MediaThumbnail(content: studio.content(id)).frame(width: 44, height: 56).clipped()
                        }
                        Text(post.caption.isEmpty ? post.type.capitalized : post.caption).lineLimit(2)
                        Spacer()
                        let pinned = pins.contains(post.id)
                        Button {
                            var next = pins.filter { $0 != post.id }
                            if !pinned { next.append(post.id) }
                            display.pins = next
                        } label: { Image(systemName: pinned ? "pin.fill" : "pin") }
                        .buttonStyle(.borderless).disabled(!pinned && pins.count >= 3)
                        .accessibilityLabel(pinned ? "Unpin post" : "Pin post")
                    }
                }.onMove { from, to in
                    var ids = items.map(\.id)
                    ids.move(fromOffsets: from, toOffset: to)
                    display.gridOrder = ids
                    display.pins = ids.filter { pins.contains($0) }
                }
            } footer: { Text("Posts are newest first by default. Drag to reorder or pin up to three posts. Reset order removes pins and restores date order. Save from Edit profile.") }
            Button("Reset order") { display.gridOrder = nil; display.pins = nil }
        }.environment(\.editMode, .constant(.active)).navigationTitle("Reorder grid")
    }
}

struct StudioConnectionEditor: View {
    let title: String
    @Binding var users: [String]
    @State private var query = ""
    @State private var choosing = false
    var body: some View {
        List {
            Section { Text("Swipe left to remove an account. Return to the profile editor and tap Save to keep changes.").font(.footnote).foregroundStyle(.secondary) }
            Section("Accounts") {
                ForEach(users, id: \.self) { Text("@" + $0) }.onDelete { users.remove(atOffsets: $0) }
                Button("Add Account") { choosing = true }
            }
        }.navigationTitle(title).toolbar { EditButton() }
            .sheet(isPresented: $choosing, onDismiss: { let name = AccountStore.normalized(query); if !name.isEmpty && !users.contains(name) { users.append(name) }; query = "" }) {
                NavigationStack { StudioAuthorPicker(username: $query) }
            }
    }
}
struct StudioHighlightsList: View {
    let username: String
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var values: [StudioHighlight] = []
    @State private var loaded = false
    var body: some View {
        List {
            ForEach($values) { $item in NavigationLink(item.title.isEmpty ? "Highlight" : item.title) { StudioHighlightEditor(highlight: $item) } }
                .onDelete { values.remove(atOffsets: $0) }.onMove { values.move(fromOffsets: $0, toOffset: $1) }
            Button("Add Highlight") { values.append(StudioHighlight(title: "New Highlight", mediaIDs: [])) }
        }.navigationTitle("Highlights").toolbar { EditButton() }
            .onAppear { if !loaded { values = studio.highlights(username); loaded = true } }
            .onChange(of: values) { _, value in
                guard loaded else { return }; var prefs = studio.preferences(username); prefs.highlights = value; prefs.highlightsCustomized = true
                studio.setPreferences(prefs, for: username)
                for post in studio.editablePosts(location: "highlight", username: username) { var post = post; post.placements.remove("highlight"); studio.save(post) }
            }
    }
}
struct StudioHighlightEditor: View {
    @Binding var highlight: StudioHighlight
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var picker = false
    var body: some View {
        Form {
            TextField("Title", text: $highlight.title)
            ForEach(Array(highlight.mediaIDs.enumerated()), id: \.offset) { index, id in
                HStack { MediaThumbnail(content: studio.content(id)).frame(width: 50, height: 65).clipped(); Text(studio.media(id)?.title ?? id); Spacer(); Button(role: .destructive) { highlight.mediaIDs.remove(at: index) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless) }
            }.onMove { highlight.mediaIDs.move(fromOffsets: $0, toOffset: $1) }
            Button("Add Media") { picker = true }
        }.navigationTitle("Edit Highlight").toolbar { EditButton() }.sheet(isPresented: $picker) { StudioMediaPicker(multiple: true) { highlight.mediaIDs.append($0.id) } }
    }
}
struct StudioCommentsEditor: View {
    let post: Int
    @EnvironmentObject private var social: PreviewSocialStore
    @EnvironmentObject private var accounts: AccountStore
    @State private var selected: PreviewComment?
    var body: some View {
        List {
            Button("Add Comment") { selected = PreviewComment(username: accounts.current.username, text: "", age: "now") }
            ForEach(social.commentList(for: post)) { item in
                Button { selected = item } label: { VStack(alignment: .leading) { Text("@" + item.username).font(.caption); Text(item.text) } }
            }.onDelete { offsets in var list = social.commentList(for: post); list.remove(atOffsets: offsets); social.replaceComments(list, post: post) }
        }.navigationTitle("Comments").toolbar { EditButton() }.onAppear { if social.comments[String(post)] == nil && PreviewStudio.shared.post(post) == nil { social.replaceComments([], post: post) } else { social.prepareComments(for: post) } }
            .sheet(item: $selected) { comment in StudioCommentEditor(post: post, comment: comment) }
    }
}
struct StudioCommentEditor: View {
    let post: Int
    @State var comment: PreviewComment
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                NavigationLink { StudioAuthorPicker(username: $comment.username) } label: { LabeledContent("Author", value: "@" + comment.username) }
                TextField("Comment", text: $comment.text, axis: .vertical).lineLimit(3...8)
                StudioCountField(title: "Likes", value: $comment.likes)
                Toggle("Pin Below Post", isOn: Binding(get: { comment.pinned ?? false }, set: { comment.pinned = $0 }))
                TextField("Time Label", text: $comment.age)
                if let error { Text(error).foregroundStyle(.red) }
            }.navigationTitle("Edit Comment").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") {
                    guard StudioValidation.handle(comment.username), !comment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, comment.likes >= 0 else { error = "Enter a valid author, comment, and nonnegative likes."; return }
                    var values = social.commentList(for: post)
                    if let index = values.firstIndex(where: { $0.id == comment.id }) { values[index] = comment } else { values.append(comment) }
                    social.replaceComments(values, post: post); dismiss()
                } }
            }
        }
    }
}
struct StudioActivityList: View {
    @ObservedObject private var studio = PreviewStudio.shared
    @EnvironmentObject private var accounts: AccountStore
    @State private var selected: StudioActivity?
    var body: some View {
        let owner = accounts.current.username
        let items = studio.activities(for: owner)
        List {
            Button("Add Activity", systemImage: "plus") { selected = StudioActivity(username: owner, recipient: owner) }
            ForEach(items) { item in
                Button { selected = item } label: { VStack(alignment: .leading) { Text("@" + item.username).fontWeight(.semibold); Text(item.text).font(.caption).foregroundStyle(.secondary) } }
            }.onDelete { offsets in studio.deleteActivity(Set(offsets.map { items[$0].id }), for: owner) }
        }.navigationTitle("Activity").toolbar { EditButton() }
            .sheet(item: $selected) { StudioActivityEditor(item: $0, owner: owner) }
    }
}
struct StudioActivityEditor: View {
    @State var item: StudioActivity
    let owner: String
    @ObservedObject private var studio = PreviewStudio.shared
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $item.type) { Text("Like from Account").tag("like"); Text("New Follower").tag("follow"); Text("Post Shared by Account").tag("sharedPost"); Text("Comment from Account").tag("comment") }
                NavigationLink { StudioAuthorPicker(username: $item.username) } label: { LabeledContent("Account", value: "@" + item.username) }
                Picker("Related Post", selection: Binding(get: { item.postID ?? 0 }, set: { item.postID = $0 == 0 ? nil : $0 })) {
                    Text("None").tag(0); ForEach(studio.state.posts) { Text("@" + $0.username + " · " + String($0.caption.prefix(25))).tag($0.id) }
                }
                if item.type == "comment" { TextField("Comment", text: $item.detail, axis: .vertical) }
                DatePicker("Date", selection: $item.date)
            }.navigationTitle("Edit Activity").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { studio.saveActivity(item, for: owner); dismiss() }.disabled(!StudioValidation.handle(item.username)) }
            }
        }
    }
}
struct StudioMediaLibrary: View {
    @State private var busy = false
    var body: some View {
        MediaLibraryBrowser(purpose: .manage, busy: $busy) { _ in }
            .navigationTitle("Media Library").navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(busy).interactiveDismissDisabled(busy)
    }
}
struct StudioMediaEditor: View {
    let item: StudioMedia
    @ObservedObject private var studio = PreviewStudio.shared
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var confirm = false
    var body: some View {
        NavigationStack {
            Form {
                MediaThumbnail(content: studio.content(item.id)).aspectRatio(1, contentMode: .fit)
                TextField("Title", text: $title)
                if (studio.state.hiddenMediaIDs ?? []).contains(item.id) { Button("Restore to Library") { studio.restoreLibraryItem(item.id); dismiss() } }
                else { Button("Remove from Library and Posts", role: .destructive) { confirm = true } }
            }.navigationTitle("Edit Media").onAppear { title = item.title }.toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { studio.renameMedia(item.id, title: title); dismiss() } }
            }.confirmationDialog("Remove this media?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { studio.hideMedia(item.id); dismiss() }
            } message: { Text("Removes the item from the picker, posts, stories, and highlights. Existing chat attachments remain viewable. Bundled files stay in the app and can be restored here.") }
        }
    }
}
struct ConnectionsImportScreen: View {
    @EnvironmentObject private var accounts: AccountStore
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var importingConnections = false
    @State private var connectionListType = "following"
    @State private var connectionImportMessage: String?
    var body: some View {
        Form {
            Section("Follower and Following Lists") {
                Picker("Import List", selection: $connectionListType) {
                    Text("Following").tag("following")
                    Text("Followers").tag("followers")
                }
                Button("Choose JSON Files") { importingConnections = true }
                Text("Select a local following.json or followers_1.json file. Up to 50 usernames are added to your selected preview account (@" + accounts.current.username + ") without deleting existing connections. Profile counts and existing edits are kept.").font(.footnote).foregroundStyle(.secondary)
                if let connectionImportMessage { Text(connectionImportMessage).font(.footnote) }
            }
        }.navigationTitle("Import Connections").navigationBarTitleDisplayMode(.inline)
            .fileImporter(isPresented: $importingConnections, allowedContentTypes: [.json], allowsMultipleSelection: true) { result in
                do {
                    var handles: [String] = []
                    for url in try result.get() {
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                        guard size <= 32_000_000 else { throw ConnectionsImportError.invalid("Connections JSON must be smaller than 32 MB per file.") }
                        let expectedFollowing = connectionListType == "following"
                        if (url.lastPathComponent.lowercased().contains("followers") && expectedFollowing) || (url.lastPathComponent.lowercased().contains("following") && !expectedFollowing) {
                            throw ConnectionsImportError.invalid("Choose the matching Followers or Following list before importing.")
                        }
                        let incoming = try ConnectionsFileImport.handles(Data(contentsOf: url))
                        handles = Array((handles + incoming).reduce(into: [String]()) { result, name in if !result.contains(name) { result.append(name) } }.prefix(50))
                    }
                    studio.mergeConnections(handles, following: connectionListType == "following", owner: accounts.current.username, accounts: accounts)
                    connectionImportMessage = "Imported \(Set(handles).count) usernames. Existing accounts, connections and counts were kept."
                } catch { connectionImportMessage = error.localizedDescription }
            }
    }
}
// Load one asset at a time so selection order is stable and a batch of
// videos doesn't have to fit in memory all at once.
enum MediaImportSource: Equatable {
    case photo(PhotosPickerItem)
    case file(URL)

    private func load() async throws -> (Data, UTType, String) {
        switch self {
        case .photo(let item):
            guard let type = item.supportedContentTypes.first(where: { $0.conforms(to: .image) || $0.conforms(to: .movie) }),
                  let data = try await item.loadTransferable(type: Data.self) else {
                throw StudioError.invalid("Unable to read this photo or video.")
            }
            return (data, type, "Imported media")
        case .file(let url):
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > StreamingSave.maximumFileBytes {
                throw StudioError.invalid("Choose a file smaller than 40 MB.")
            }
            let type = UTType(filenameExtension: url.pathExtension) ?? .data
            return (try Data(contentsOf: url), type, url.lastPathComponent)
        }
    }

    struct Result {
        var items: [StudioMedia] = []
        var failures: [String] = []
        var warning: String? {
            guard let first = failures.first else { return nil }
            return "Added \(items.count) of \(items.count + failures.count). " + first
        }
    }

    @MainActor static func save(_ sources: [Self], to studio: PreviewStudio, progress: (Int) -> Void) async -> Result {
        let directory = studio.mediaDirectory
        var result = Result()
        for (index, source) in sources.enumerated() {
            if Task.isCancelled { break }
            progress(index + 1)
            do {
                let (data, type, title) = try await source.load()
                try Task.checkCancellation()
                guard studio.mediaDirectory == directory else { break }
                let item = try await studio.importMedia(data: data, type: type, title: title)
                result.items.append(item)
            } catch {
                if !Task.isCancelled { result.failures.append("Item \(index + 1). \(error.localizedDescription)") }
            }
            if studio.mediaDirectory != directory { break }
        }
        guard directory == studio.mediaDirectory else {
            return Result(failures: ["The active save changed. Choose the media again."])
        }
        return result
    }
}

struct StudioMediaPicker: View {
    var onlyImages = false
    var cropMode: StudioCropMode?
    var sendingAsReel: Binding<Bool>?
    var multiple = false
    let selected: (StudioMedia) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var crop: StudioCropRequest?
    @State private var croppedSelection: StudioMedia?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let sendingAsReel { Toggle("Send as Reel", isOn: sendingAsReel).padding(.horizontal) }
                MediaLibraryBrowser(purpose: multiple ? .append : .single, onlyImages: onlyImages, busy: $busy) { items in
                    if cropMode != nil, let item = items.first, item.kind == "image" {
                        crop = StudioCropRequest(content: PreviewStudio.shared.content(item.id), title: item.title)
                    } else {
                        items.forEach(selected)
                        dismiss()
                    }
                }
            }.navigationTitle("Media Library").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.disabled(busy) }
                }
        }.preferredColorScheme(.dark).interactiveDismissDisabled(busy)
            .fullScreenCover(item: $crop, onDismiss: {
                if let item = croppedSelection { croppedSelection = nil; selected(item); dismiss() }
            }) { request in
                StudioImageCropper(request: request, mode: cropMode ?? .post) { item, _ in croppedSelection = item }
            }
    }
}

// Every entry point uses the same ordering, filters, thumbnail geometry and import pipeline.
struct MediaLibraryBrowser: View {
    enum Purpose { case create, manage, append, single }
    enum Filter: String, CaseIterable {
        case recent = "Recents", photos = "Photos", videos = "Videos", imported = "Imported", removed = "Removed"
    }

    let purpose: Purpose
    var onlyImages = false
    @Binding var busy: Bool
    let accept: ([StudioMedia]) -> Void
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var filter = Filter.recent
    @State private var query = ""
    @State private var searching = false
    @State private var multiple = true
    @State private var picks: [StudioMedia] = []
    @State private var photos: [PhotosPickerItem] = []
    @State private var sources: [MediaImportSource] = []
    @State private var importingFiles = false
    @State private var position = 0
    @State private var error: String?
    @State private var editing: StudioMedia?
    @State private var importedCount = 0
    @FocusState private var focused: Bool

    private var batch: Bool { purpose == .append || (purpose == .create && multiple) }
    private var multiImport: Bool { batch || purpose == .manage }
    static func filtered(_ items: [StudioMedia], hidden: Set<String>, filter: Filter,
                         onlyImages: Bool, query: String) -> [StudioMedia] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.reversed().filter { item in
            guard hidden.contains(item.id) == (filter == .removed),
                  !onlyImages || item.kind == "image",
                  term.isEmpty || item.title.localizedCaseInsensitiveContains(term) else { return false }
            switch filter {
            case .recent, .removed: return true
            case .photos: return item.kind == "image"
            case .videos: return item.kind == "video"
            case .imported: return item.imported
            }
        }
    }
    var body: some View {
        let items = Self.filtered(studio.allMedia, hidden: Set(studio.state.hiddenMediaIDs ?? []),
                                  filter: filter, onlyImages: onlyImages, query: query)
        VStack(spacing: 0) {
            controls
            if searching {
                TextField("Search media by title", text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().focused($focused)
                    .padding(10).background(Palette.field, in: Capsule()).padding(.horizontal, 12).padding(.bottom, 8)
            }
            if busy {
                ProgressView("Saving \(position) of \(sources.count)…", value: Double(max(0, position - 1)), total: Double(max(1, sources.count)))
                    .padding(.horizontal).padding(.bottom, 8)
            } else if purpose == .manage {
                Text(importedCount > 0 ? "Added \(importedCount) to your library" : "Tap an item to rename, remove or restore it.")
                    .font(.footnote).foregroundStyle(Palette.muted).padding(.bottom, 10)
            }
            if items.isEmpty {
                ContentUnavailableView(query.isEmpty ? "No media here" : "No matches", systemImage: "photo.on.rectangle",
                    description: Text(query.isEmpty ? "Choose Photos or Files to import media." : "Try another title or filter."))
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
                        ForEach(items) { item in tile(item) }
                    }
                }.id(filter).scrollDismissesKeyboard(.immediately)
            }
        }
        .background(Palette.background).foregroundStyle(.white).disabled(busy)
        .onChange(of: photos) { _, items in
            if !items.isEmpty { sources = items.map(MediaImportSource.photo) }
        }
        .fileImporter(isPresented: $importingFiles, allowedContentTypes: onlyImages ? [.image] : [.image, .movie],
                      allowsMultipleSelection: multiImport) { result in
            do { sources = try result.get().map(MediaImportSource.file) }
            catch { self.error = error.localizedDescription }
        }
        .task(id: sources) {
            guard !sources.isEmpty else { return }
            busy = true
            let result = await MediaImportSource.save(sources, to: studio) { position = $0 }
            guard !Task.isCancelled else { return }
            busy = false
            photos = []
            sources = []
            error = result.warning
            guard !result.items.isEmpty else { return }
            filter = .recent
            query = ""
            searching = false
            if purpose == .manage { importedCount = result.items.count }
            else if batch { picks.append(contentsOf: result.items) }
            else { accept(result.items) }
        }
        .sheet(item: $editing) { item in StudioMediaEditor(item: item) }
        .alert("Media import", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) { error = nil }
        } message: { Text(error ?? "") }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                PhotosPicker(selection: $photos, maxSelectionCount: multiImport ? nil : 1,
                             selectionBehavior: multiImport ? .ordered : .default,
                             matching: onlyImages ? .images : .any(of: [.images, .videos])) {
                    Label("Photos", systemImage: "photo.on.rectangle")
                }.accessibilityLabel("Import from Photos")
                Button("Files", systemImage: "folder") { importingFiles = true }.accessibilityLabel("Import from Files")
                Spacer()
                Button {
                    searching.toggle()
                    focused = searching
                    if !searching { query = "" }
                } label: { Image(systemName: searching ? "xmark" : "magnifyingglass").frame(width: 24) }
                .accessibilityLabel(searching ? "Close search" : "Search media")
            }.buttonStyle(.bordered).buttonBorderShape(.capsule).font(.system(size: 14, weight: .medium))
            HStack {
                Menu {
                    Picker("Media", selection: $filter) {
                        ForEach(Filter.allCases.filter { ($0 != .removed || purpose == .manage) && ($0 != .videos || !onlyImages) }, id: \.self) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(filter.rawValue).font(.headline)
                        Image(systemName: "chevron.down").font(.caption.bold())
                    }
                }
                Spacer()
                if !picks.isEmpty {
                    Button("Clear") { picks.removeAll() }.font(.subheadline).foregroundStyle(Palette.muted)
                    Button((purpose == .create ? "Next" : "Add") + " (\(picks.count))") { accept(picks) }
                        .font(.subheadline.bold()).padding(.horizontal, 14).frame(height: 34)
                        .background(Palette.actionBlue, in: Capsule())
                } else if purpose == .create {
                    Button { multiple.toggle() } label: {
                        Label(multiple ? "Multiple" : "Single", systemImage: multiple ? "square.on.square" : "square")
                            .font(.subheadline.weight(.medium)).padding(.horizontal, 12).frame(height: 34)
                            .foregroundStyle(multiple ? .black : .white).background(multiple ? .white : Palette.surface, in: Capsule())
                    }
                }
            }.buttonStyle(.plain).frame(minHeight: 38)
        }.padding(.horizontal, 14).padding(.vertical, 8)
    }

    private func tile(_ item: StudioMedia) -> some View {
        let index = picks.firstIndex { $0.id == item.id }
        return Button {
            focused = false
            if purpose == .manage { importedCount = 0; editing = item }
            else if !batch { accept([item]) }
            else if let index { picks.remove(at: index) }
            else { picks.append(item) }
        } label: {
            Rectangle().fill(Palette.field).aspectRatio(0.8, contentMode: .fit)
                .overlay { MediaThumbnail(content: studio.content(item.id)) }.clipped()
                .overlay { if index != nil { Color.black.opacity(0.26) } }
                .overlay(alignment: .bottomLeading) {
                    if item.kind == "video" { Image(systemName: "play.fill").padding(7).shadow(radius: 2) }
                }
                .overlay(alignment: .topTrailing) {
                    if batch {
                        Circle().fill(index == nil ? .black.opacity(0.25) : Palette.actionBlue)
                            .frame(width: 26, height: 26).overlay(Circle().strokeBorder(.white))
                            .overlay { if let index { Text(String(index + 1)).font(.caption.bold()) } }.padding(5)
                    }
                }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(item.title)
            .accessibilityValue(index.map { "Selected, position \($0 + 1)" } ?? "")
            .accessibilityAddTraits(index == nil ? [] : .isSelected)
    }
}

struct StudioEngagementAccounts: View {
    let title: String
    @Binding var usernames: [String]
    @EnvironmentObject private var accounts: AccountStore
    @State private var query = ""
    private var normalized: String { AccountStore.normalized(query) }
    var body: some View {
        List {
            Section("Selected Accounts") {
                ForEach(usernames, id: \.self) { username in
                    HStack(spacing: 10) { AccountAvatar(profile: accounts.profile(for: username), size: 34); Text("@" + username) }
                }.onDelete { usernames.remove(atOffsets: $0) }.onMove { usernames.move(fromOffsets: $0, toOffset: $1) }
            }
            Section("Add an Account") {
                ForEach(accounts.savedProfiles.filter { !usernames.contains($0.username) && (query.isEmpty || ($0.username + " " + $0.name).localizedCaseInsensitiveContains(query)) }) { profile in
                    Button { usernames.append(profile.username) } label: {
                        HStack(spacing: 10) { AccountAvatar(profile: profile, size: 34); Text(profile.username); Spacer(); Image(systemName: "plus.circle") }
                    }
                }
                if StudioValidation.handle(normalized), !usernames.contains(normalized), accounts.profile(for: normalized) == nil {
                    Button("Add @" + normalized + " Locally") {
                        accounts.saveLocal(PublicProfile(username: normalized, name: normalized, source: "Local customization"))
                        usernames.append(normalized); query = ""
                    }
                }
            }
        }.navigationTitle(title).searchable(text: $query, prompt: "Search saved accounts or enter username")
            .textInputAutocapitalization(.never).autocorrectionDisabled().scrollDismissesKeyboard(.interactively)
            .toolbar { EditButton() }
    }
}

struct StudioBubblesEditor: View {
    let username: String
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var accounts: AccountStore
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var values: [StudioProfileBubble] = []
    @State private var loaded = false
    var body: some View {
        List {
            Section {
                ForEach($values) { $bubble in
                    NavigationLink { StudioBubbleFields(bubble: $bubble) } label: {
                        Label {
                            Text(bubble.title.isEmpty ? "Untitled Bubble" : bubble.title)
                        } icon: { InstagramIcon(symbol: bubble.symbol, size: 19) }
                    }
                }.onDelete { values.remove(atOffsets: $0) }.onMove { values.move(fromOffsets: $0, toOffset: $1) }
                Button("Add Bubble", systemImage: "plus") { values.append(StudioProfileBubble(title: "New Bubble")) }
            } footer: { Text("Labels and order are saved as you edit. Music and channel bubbles are profile labels; username and web links can open their destinations.") }
        }.navigationTitle("Profile Bubbles").toolbar {
            ToolbarItem(placement: .primaryAction) { EditButton() }
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
            .onAppear { if !loaded { values = studio.profileBubbles(username, includeDefaults: username == accounts.current.username); loaded = true } }
            .onChange(of: values) { _, value in
                guard loaded else { return }
                var preferences = studio.preferences(username); preferences.profileBubbles = value; studio.setPreferences(preferences, for: username)
            }
    }
}
private struct StudioBubbleFields: View {
    @Binding var bubble: StudioProfileBubble
    var body: some View {
        Form {
            TextField("Label", text: $bubble.title)
            Picker("Type", selection: $bubble.kind) {
                Text("Username").tag("username"); Text("Music").tag("music")
                Text("Channel").tag("channel"); Text("Link").tag("link")
            }
            if bubble.kind == "username" || bubble.kind == "link" {
                TextField(bubble.kind == "username" ? "Target Username" : "https://example.com", text: $bubble.target)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            }
        }.navigationTitle("Edit Bubble").navigationBarTitleDisplayMode(.inline)
    }
}
