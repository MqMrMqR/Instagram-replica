import SwiftUI

struct SettingsTools: View {
    @EnvironmentObject private var accounts: AccountStore
    @ObservedObject private var studio = PreviewStudio.shared
    let query: String
    @Binding var openMap: Bool
    @Binding var switching: Bool
    private var user: String { accounts.current.username }

    var body: some View {
        Group {
            if query.isEmpty {
                Section {
                    NavigationLink {
                        StudioAccountEditor(profile: accounts.current, isOwn: true, profilePage: true)
                    } label: {
                        HStack(spacing: 14) {
                            AccountAvatar(profile: accounts.current, size: 52)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(accounts.current.name).font(.headline)
                                Text("@\(user)").foregroundStyle(.secondary)
                                Text("Edit profile").foregroundStyle(Palette.linkBlue).font(.caption.weight(.semibold))
                            }.lineLimit(1)
                        }.padding(.vertical, 4)
                    }
                }
            }
            Section("Account") {
                if matches("Profile counts posts followers following numbers override automatic connections lists") {
                    NavigationLink {
                        StudioAccountEditor(profile: accounts.current, isOwn: true, countsOnly: true)
                    } label: {
                        let totals = studio.counts(accounts.current)
                        row("Profile counts", "number", .blue, "\(totals.posts) posts · \(totals.followers) followers · \(totals.following) following")
                    }
                }
                if !query.isEmpty && matches("Edit profile settings private privacy requests name photo avatar bio website pronouns badge verified links display email category gender AI creator grid reorder pins") {
                    NavigationLink { StudioAccountEditor(profile: accounts.current, isOwn: true, profilePage: true) } label: {
                        row("Profile & display", "person.crop.circle", .indigo, "Picture, bio, links, badges, contact and grid")
                    }
                }
                if matches("Switch account") {
                    Button { switching = true } label: { row("Switch account", "arrow.left.arrow.right", .indigo) }.foregroundStyle(.primary)
                }
                if matches("Accounts saved switch manage new relationship close friends follow") {
                    NavigationLink { StudioAccountList() } label: { row("Saved accounts", "person.2.fill", .purple, "Manage profiles and relationships") }
                }
                if matches("Add new account import connect Instagram photo screenshot export JSON") {
                    NavigationLink { StudioAccountEditor(profile: nil, isOwn: true, activateOnSave: true) } label: {
                        row("Create or import account", "person.badge.plus", .teal, "Start fresh or fill in an Instagram profile")
                    }
                }
                if matches("Import connections JSON followers following") {
                    NavigationLink { ConnectionsImportScreen() } label: { row("Import connections", "person.2.badge.gearshape", .teal) }
                }
            }
            Section("Content & insights") {
                if matches("All posts home feed reels explore profile captions comments tags date likes views statistics") {
                    NavigationLink { StudioPostsHome() } label: { row("Posts & reels", "square.stack.fill", .pink, "Authors, captions, dates, comments and stats") }
                }
                if matches("Stories story close friends") {
                    NavigationLink { StudioPostList(location: "story", username: user) } label: { row("Stories", "circle.dashed", .orange) }
                }
                if matches("Highlights") {
                    NavigationLink { StudioHighlightsList(username: user) } label: { row("Highlights", "heart.circle", .pink) }
                }
                if matches("Profile banners bubbles channels threads music") {
                    NavigationLink { StudioBubblesEditor(username: user) } label: { row("Banners & channels", "music.note", .purple) }
                }
                if matches("Creator dashboard insights audience statistics presets chart engagement") {
                    NavigationLink { DashboardEditor(username: user) } label: { row("Dashboard & presets", "chart.bar.fill", .blue) }
                }
                if matches("Media library photos videos crop hidden") {
                    NavigationLink { StudioMediaLibrary() } label: { row("Media library", "photo.on.rectangle", .teal) }
                }
            }
            Section("Inbox & activity") {
                if matches("Notes music pins friends location") {
                    NavigationLink { InboxSettingsList(notes: true) } label: { row("Edit notes", "bubble.left.fill", .purple, "Your note and other accounts’ notes") }
                }
                if matches("Notes map pin location") {
                    Button { openMap = true } label: { row("Notes map", "map.fill", .green) }.foregroundStyle(.primary)
                }
                if matches("Messages conversations chat folder replies incoming outgoing sender theme muted unread") {
                    NavigationLink { InboxSettingsList(notes: false) } label: { row("Messages & chats", "paperplane.fill", .indigo, "Message direction, folders, themes and more") }
                }
                if matches("Activity notifications likes comments") {
                    NavigationLink { StudioActivityList() } label: { row("Activity", "bell.fill", .red) }
                }
            }
        }.disabled(!studio.state.enabled)
    }

    private func matches(_ terms: String) -> Bool {
        query.isEmpty || query.split(separator: " ").allSatisfy { terms.localizedCaseInsensitiveContains(String($0)) }
    }

    private func row(_ title: String, _ icon: String, _ tint: Color, _ subtitle: String? = nil) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 31, height: 31).background(tint.gradient, in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
        }.padding(.vertical, 3)
    }
}

private struct InboxSettingsList: View {
    let notes: Bool
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @State private var query = ""
    @State private var selected: NoteSelection?
    private var users: [String] {
        let owner = accounts.current.username
        let initial = notes ? [owner] + social.noteUsernames : social.conversations.keys.sorted()
        var seen = Set<String>()
        return (initial + accounts.savedProfiles.map(\.username)).filter {
            (notes || $0 != owner) && seen.insert($0).inserted &&
            (query.isEmpty || ($0 + " " + (accounts.profile(for: $0)?.name ?? "")).localizedCaseInsensitiveContains(query))
        }
    }
    var body: some View {
        List(users, id: \.self) { name in
            if notes {
                Button { selected = social.selectNote(name) } label: { contact(name) }.foregroundStyle(.primary)
            } else {
                NavigationLink {
                    List {
                        Section {
                            Toggle("Send as this person", isOn: Binding(get: { social.isIncoming(name) }, set: { social.setIncoming($0, username: name) }))
                            Toggle("Unread", isOn: Binding(get: { social.isUnread(name) }, set: { social.markUnread($0, username: name) }))
                            Picker("Folder", selection: Binding(get: { social.folder(for: name) }, set: { social.moveConversation(name, to: $0) })) {
                                ForEach(InboxFolder.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                            }
                        } footer: { Text("Changes here save immediately for this conversation.") }
                        NavigationLink("Chat details & theme") { ChatDetailsScreen(username: name) }
                        NavigationLink("Open conversation") { ChatScreen(username: name) }
                    }.navigationTitle("@\(name)").navigationBarTitleDisplayMode(.inline)
                } label: { contact(name) }
            }
        }.navigationTitle(notes ? "Edit notes" : "Messages & chats")
            .searchable(text: $query, prompt: "Find an account")
            .sheet(item: $selected) { InboxNoteEditor(selection: $0, edit: true) }
    }
    private func contact(_ name: String) -> some View {
        HStack {
            AccountAvatar(profile: accounts.profile(for: name), size: 40)
            VStack(alignment: .leading) {
                Text(name == accounts.current.username ? "Your note" : "@\(name)")
                let note = social.note(for: name)
                Text(notes ? (note.isEmpty ? "Add note" : note.summary) : social.folder(for: name).rawValue.capitalized)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

struct ProfileCountRows: View {
    @Binding var profile: PublicProfile
    @Binding var preferences: AccountPreferences
    let username: String
    @ObservedObject private var studio = PreviewStudio.shared
    var body: some View {
        let local = studio.localCounts(username, draft: preferences)
        let offsets = profile.countOffsets ?? ProfileTotals()
        let automatic = local.automatic(adding: offsets)
        let totals = profile.totals(local: local)
        ForEach(ProfileMetric.allCases) { key in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(key.title).font(.body.weight(.medium))
                    Spacer()
                    Text(profile[key] != nil && ProfileMetric.parse(profile[key] ?? "") == nil ? "Invalid" : totals[key].formatted(.number.locale(Locale(identifier: "en_US"))))
                        .font(.headline.monospacedDigit()).contentTransition(.numericText())
                }
                Toggle(isOn: Binding(get: { profile[key] != nil }, set: { on in
                    profile[key] = on ? String(automatic[key]) : nil
                })) {
                    Text(profile[key] == nil ? "Automatic" : "Override").font(.subheadline).foregroundStyle(.secondary)
                }.tint(Palette.actionBlue)
                if profile[key] != nil {
                    TextField("Exact count or 16.8K", text: Binding(get: { profile[key] ?? "" }, set: { profile[key] = $0 }))
                        .keyboardType(.numbersAndPunctuation).textFieldStyle(.roundedBorder)
                        .accessibilityLabel("\(key.title) override")
                    Text("Automatic value: \(automatic[key])").font(.caption).foregroundStyle(.secondary)
                }
                if offsets[key] != 0 {
                    Button("Use local records only (\(local[key]))") {
                        var copy = offsets; copy[key] = 0
                        profile.countOffsets = copy; profile[key] = nil
                    }.font(.caption).buttonStyle(.borderless)
                }
            }.padding(.vertical, 6)
        }
        NavigationLink { StudioConnectionEditor(title: "Followers", users: $preferences.followers) } label: {
            LabeledContent("Follower list", value: String(preferences.followers.count))
        }
        NavigationLink { StudioConnectionEditor(title: "Following", users: $preferences.following) } label: {
            LabeledContent("Following list", value: String(preferences.following.count))
        }
    }
}
