import SwiftUI

struct MessagesScreen: View {
    var isActive = true
    @FocusState private var searchFocused: Bool
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var feed: FeedScrollState
    @EnvironmentObject private var router: PreviewRouter
    @EnvironmentObject private var social: PreviewSocialStore
    @Namespace private var mapSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var zoomMap = false
    private var professional: Bool {
        let name = accounts.current.username
        let prefs = studio.preferences(name)
        return prefs.display?.showDashboard ?? (prefs.dashboard != nil || !accounts.isPrivateProfile(name))
    }
    @State private var query = ""
    @State private var folder: InboxFolder = .primary
    @State private var unreadOnly = false
    @State private var showAccounts = false
    @State private var composing = false
    @State private var deleting: String?
    @State private var showMap = false
    @State private var selectedNote: NoteSelection?

    private var candidates: [PreviewContact] {
        let examples = social.usesSampleInbox ? PreviewContact.examples : []
        // Keep the full directory searchable without showing empty threads.
        let saved = searching && social.usesSampleInbox ? accounts.savedProfiles.map(\.username) : []
        let names = Set(Array(social.conversations.keys) + saved).subtracting(examples.map(\.username))
        let contacts = names.sorted().map(PreviewContact.find) + examples
        return social.sortedContacts(contacts.filter { $0.username != accounts.current.username })
    }

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var searching: Bool { searchFocused || !term.isEmpty }

    private func matches(_ contact: PreviewContact) -> Bool {
        if !searching && unreadOnly && !social.isUnread(contact.username) { return false }
        if !searching {
            let group = social.folder(for: contact.username)
            if !professional && folder == .primary { return group != .requests }
            return group == folder
        }
        if term.isEmpty { return true }
        let name = social.chatSettings(contact.username).nickname ?? accounts.profile(for: contact.username)?.name ?? contact.name
        return (name + " @" + contact.username).localizedCaseInsensitiveContains(term)
            || matchingMessage(contact.username) != nil
    }

    private func matchingMessage(_ username: String) -> PreviewMessage? {
        guard !term.isEmpty else { return nil }
        return social.conversations[username]?.lazy.map(social.displayMessage).last { $0.text.localizedCaseInsensitiveContains(term) }
    }

    var body: some View {
        let contacts = candidates
        let visible = contacts.filter(matches)
        let hideSearch = !searching && feed.isCompact(.messages)
        VStack(spacing: 0) {
            header(contacts)
            search
                .frame(height: hideSearch ? 0 : nil, alignment: .bottom)
                .opacity(hideSearch ? 0 : 1).clipped()
                .allowsHitTesting(!hideSearch).accessibilityHidden(hideSearch)
                .animation(reduceMotion ? nil : Motion.chrome, value: hideSearch)
            ScrollViewReader { reader in
                List {
                    if !searching {
                        InboxNoteRail(openNote: { selectedNote = social.selectNote($0) }, openMap: {
                            zoomMap = true; showMap = true
                        }, mapSpace: mapSpace)
                        .inboxListRow().id("inbox-start")
                    }
                    Section {
                        ForEach(visible) { contact in
                            conversation(contact).inboxListRow()
                        }
                        if visible.isEmpty { emptyInbox.inboxListRow() }
                    } header: {
                        if !searching {
                            Group {
                                if professional { filters(contacts).padding(.bottom, 8) }
                                else { personalFilters(contacts) }
                            }
                            .textCase(nil).frame(maxWidth: .infinity)
                            .background(Palette.background).listRowInsets(EdgeInsets())
                        }
                    }
                }
                .listStyle(.plain).scrollContentBackground(.hidden)
                .contentMargins(.top, 0, for: .scrollContent).contentMargins(.bottom, 86, for: .scrollContent)
                .scrollDismissesKeyboard(.immediately).scrollIndicators(.hidden)
                .localFeedRefresh()
                .trackDock(.messages)
                .onChange(of: feed.messagesReset) { _, _ in
                    guard !searching || !visible.isEmpty else { return }
                    let first = searching ? visible.first?.id : "inbox-start"
                    if let first {
                        withAnimation(reduceMotion ? nil : Motion.chrome) { reader.scrollTo(first, anchor: .top) }
                    }
                }
            }
        }
        .background(Palette.background)
        .selectionFeedback(trigger: folder)
        .onChange(of: isActive) { _, active in if !active { searchFocused = false } }
        .onChange(of: accounts.current.username) { _, _ in
            query = ""
            folder = .primary
            unreadOnly = false
            deleting = nil
            selectedNote = nil
            showMap = false
            composing = false
        }
        .onDisappear { searchFocused = false }

        .fullScreenCover(isPresented: $showMap) {
            NotesMapScreen().previewZoom(from: "map", in: mapSpace, disabled: reduceMotion || !zoomMap)
        }
        .sheet(item: $selectedNote) { InboxNoteEditor(selection: $0) }
        .accountSwitcher(isPresented: $showAccounts)
        .sheet(isPresented: $composing) { NewMessageSheet() }
        .confirmationDialog("Delete conversation?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { name in
            Button("Delete", role: .destructive) { social.deleteConversation(name) }
        } message: { _ in
            Text("This removes the local chat for the current account.")
        }
    }

    private func header(_ contacts: [PreviewContact]) -> some View {
        ZStack {
            Button { searchFocused = false; showAccounts = true } label: {
                HStack(spacing: 5) {
                    Text(accounts.current.username).font(.system(size: 23, weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if accounts.current.verified { VerificationBadge(size: 15) }
                    InstagramIcon(symbol: "chevron.down", size: 11)
                    if social.hasOtherUnread(accounts.profiles, excluding: accounts.current.username) {
                        Circle().fill(Palette.notification).frame(width: 8, height: 8)
                    }
                }.frame(height: 44)
            }.buttonStyle(.plain).padding(.horizontal, professional ? 98 : 61).accessibilityHint("Switch accounts")
            HStack(spacing: 14) {
                Spacer(minLength: 0)
                Menu {
                    Button("Manage notes", systemImage: "globe.europe.africa") {
                        searchFocused = false
                        zoomMap = false; showMap = true
                    }
                    Button("Mark all as read", systemImage: "envelope.open") {
                        social.markRead(contacts.map(\.username))
                    }.disabled(!social.hasUnreadMessages)
                } label: {
                    InstagramIcon(symbol: "ellipsis", size: 22).frame(width: 40, height: 44)
                }.accessibilityLabel("Inbox options").opacity(professional ? 1 : 0).disabled(!professional).accessibilityHidden(!professional)
                IconButton(symbol: "square.and.pencil", label: "New message") {
                    searchFocused = false
                    composing = true
                }
            }
        }.padding(.horizontal, 18).frame(height: 50)
    }

    private var search: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                InstagramIcon(symbol: "magnifyingglass", size: 16).foregroundStyle(Palette.muted)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: "sparkle").font(.system(size: 7)).foregroundStyle(Palette.muted)
                            .background(Palette.field, in: Circle()).offset(x: 1, y: -1)
                    }
                TextField("", text: $query, prompt: Text("Search messages").foregroundColor(Palette.muted))
                    .accessibilityLabel("Search people and messages")
                    .focused($searchFocused).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .font(.system(size: 17)).submitLabel(.search).onSubmit { searchFocused = false }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .foregroundStyle(Palette.muted).accessibilityLabel("Clear search")
                }
            }.padding(.horizontal, 16).frame(height: 44).background(Palette.field, in: Capsule())
            if searching {
                Button("Cancel") { searchFocused = false; query = "" }
                    .font(.system(size: 17)).frame(width: 82, height: 44)
                    .background(.ultraThinMaterial, in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.14))).buttonStyle(.plain)
            }
        }.padding(.horizontal, 13.5).padding(.top, 8).padding(.bottom, searching ? 8 : 0)
            .animation(reduceMotion ? nil : Motion.search, value: searching)
    }

    private func personalFilters(_ contacts: [PreviewContact]) -> some View {
        let requests = contacts.filter { social.folder(for: $0.username) == .requests && social.isUnread($0.username) }.count
        return HStack {
            Button("Messages") { folder = .primary }
                .font(.system(size: 16, weight: .bold)).foregroundStyle(folder == .primary ? .white : Palette.muted)
            Spacer()
            Button(requests == 0 ? "Requests" : "Requests (\(requests))") { folder = .requests }
                .font(.system(size: 14, weight: .medium)).foregroundStyle(folder == .requests ? .white : Palette.muted)
        }.buttonStyle(.plain).padding(.horizontal, 16).frame(height: 48)
    }
    private func filters(_ contacts: [PreviewContact]) -> some View {
        let unread = contacts.filter { social.isUnread($0.username) }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { unreadOnly.toggle() } label: {
                    HStack(spacing: 5) {
                        InstagramIcon(symbol: "preferences", size: 15)
                        InstagramIcon(symbol: "chevron.down", size: 11)
                        if unreadOnly { Text("Unread").font(.system(size: 13, weight: .semibold)) }
                    }
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(unreadOnly ? Palette.surface : .clear, in: Capsule()).foregroundStyle(.white)
                    .overlay(Capsule().strokeBorder(Palette.surface, lineWidth: 1))
                }.buttonStyle(.plain).accessibilityLabel(unreadOnly ? "Show all chats" : "Show unread chats")
                ForEach(InboxFolder.allCases, id: \.self) { item in
                    let count = unread.filter { social.folder(for: $0.username) == item }.count
                    Button { folder = item } label: {
                        Text(item.rawValue).font(.system(size: 12.5, weight: .semibold))
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 12).frame(height: 32)
                            .background(folder == item ? Palette.surface : .clear, in: Capsule())
                            .overlay(Capsule().strokeBorder(Palette.surface))
                            .overlay(alignment: .topTrailing) {
                                if count > 0 {
                                    Text(count > 99 ? "99+" : String(count)).font(.system(size: 10, weight: .bold))
                                        .padding(.horizontal, 4).frame(minWidth: 17, minHeight: 17)
                                        .background(Palette.notification, in: Capsule())
                                        .overlay(Capsule().stroke(Palette.background, lineWidth: 1.5))
                                        .offset(x: 3, y: -4)
                                }
                            }
                    }.buttonStyle(.plain).accessibilityValue("\(count) unread")
                        .accessibilityAddTraits(folder == item ? [.isSelected] : [])
                }
            }.padding(.horizontal, 12).padding(.vertical, 7)
        }
    }

    private func conversation(_ contact: PreviewContact) -> some View {
        let username = contact.username
        let unread = social.isUnread(username)
        return Button {
            searchFocused = false
            router.open(.chat(username))
        } label: { row(contact, unread: unread) }
            .buttonStyle(InboxRowPressStyle())
            .contextMenu {
                Button(unread ? "Mark as read" : "Mark as unread", systemImage: unread ? "envelope.open" : "envelope.badge") {
                    social.markUnread(!unread, username: username)
                }
                Menu("Move to", systemImage: "folder") {
                    ForEach(InboxFolder.allCases.filter { $0 != social.folder(for: username) }, id: \.self) { item in
                        Button(item.rawValue) { social.moveConversation(username, to: item) }
                    }
                }
                Button(social.note(for: username).isEmpty ? "Add note" : "View note", systemImage: "text.bubble") { selectedNote = social.selectNote(username) }
                Button("Delete", systemImage: "trash", role: .destructive) { deleting = username }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Delete", systemImage: "trash", role: .destructive) { deleting = username }
                Button(unread ? "Read" : "Unread", systemImage: "envelope") {
                    social.markUnread(!unread, username: username)
                }.tint(.indigo)
            }
    }

    private func row(_ contact: PreviewContact, unread: Bool) -> some View {
        let profile = accounts.profile(for: contact.username)
        let chat = social.conversations[contact.username]
        let lastMessage = matchingMessage(contact.username) ?? chat?.last.map(social.displayMessage)
        let fallback = social.usesSampleInbox && chat == nil && PreviewContact.examples.contains(where: { $0.username == contact.username })
            ? contact.subtitle : "Start a conversation"
        return HStack(spacing: 12) {
            AccountAvatar(profile: profile, size: 56)
                .overlay(Circle().strokeBorder(.white.opacity(0.10), lineWidth: 0.6))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(social.chatSettings(contact.username).nickname ?? profile?.name ?? contact.name).font(.system(size: 14, weight: unread ? .semibold : .regular)).lineLimit(1)
                    if profile?.verified == true || contact.verified { VerificationBadge(size: 12) }
                    if social.chatSettings(contact.username).muted == true { Image(systemName: "bell.slash.fill").font(.system(size: 11)).foregroundStyle(Palette.muted) }
                }
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    Text(lastMessage.map { inboxLabel($0, now: context.date) } ?? fallback)
                        .font(.system(size: 14, weight: unread ? .semibold : .regular))
                        .foregroundStyle(unread ? .white : Palette.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if unread { Circle().fill(Color(red: 0.34, green: 0.49, blue: 1)).frame(width: 8, height: 8) }
        }
        .padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func inboxLabel(_ message: PreviewMessage, now: Date) -> String {
        if searching { return PreviewTime.inbox(message, now: now) }
        let age = PreviewTime.age(message.date, now: now)
        if message.outgoing {
            let interval = now.timeIntervalSince(message.date)
            if interval >= 86400 && interval < 604800 {
                return "Sent " + message.date.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "en_US")))
            }
            return "Sent " + (age == "Just now" ? "just now" : age)
        }
        let text: String
        if let content = message.sharedContent {
            text = (message.attachment == "reel" ? "Sent a reel by " : "Sent a post by ") + content.authorUsername
        } else { text = message.text }
        return text + " · " + age.replacingOccurrences(of: " ago", with: "")
    }
    private var emptyInbox: some View {
        VStack(spacing: 12) {
            Image(systemName: searching ? "magnifyingglass" : "bubble.left.and.bubble.right")
                .font(.system(size: 28, weight: .light)).foregroundStyle(Palette.muted)
            Text(searching ? "No results" : unreadOnly ? "No unread messages" : "No conversations")
                .font(.system(size: 16, weight: .semibold))
            if !searching {
                Button(unreadOnly ? "Show all" : "New message") {
                    if unreadOnly { unreadOnly = false } else { composing = true }
                }.font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.linkBlue).buttonStyle(.plain)
            }
        }.frame(maxWidth: .infinity).padding(.vertical, 36)
    }
}

private struct NewMessageSheet: View {
    @EnvironmentObject private var router: PreviewRouter
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    var body: some View {
        NavigationStack {
            Form {
                TextField("Username", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Open local conversation") {
                    let value = AccountStore.normalized(username)
                    dismiss()
                    router.open(.chat(value))
                }.disabled(!AccountStore.isPublicHandle(AccountStore.normalized(username)))
                AccountSearchResults(query: username) { profile in dismiss(); router.open(.chat(profile.username)) }
            }.navigationTitle("New message").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }.preferredColorScheme(.dark).presentationDetents([.medium, .large])
    }
}

private extension View {
    func inboxListRow() -> some View {
        dockScrollSource().listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(Color.clear)
    }
}
