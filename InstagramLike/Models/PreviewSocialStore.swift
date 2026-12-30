import SwiftUI
import Combine

enum PreviewRoute: Hashable {
    case chat(String), chatDetails(String), connections(Int), profile(String), accountConnections(String, Int), localPost(Int), activity, editProfile, editPost(Int)
}
@MainActor final class PreviewRouter: ObservableObject {
    @Published var path: [PreviewRoute] = []
    @Published var settingsPresented = false
    func open(_ route: PreviewRoute) { KeyboardDismissal.dismiss(); path.append(route) }
}
struct PreviewContact: Identifiable, Hashable {
    var id: String { username }
    let username: String
    let name: String
    var verified = false
    var subtitle = "You: " + DemoIdentity.reply
    var unread = false
    static let directory = DemoIdentity.allCases.map { identity in
        PreviewContact(username: identity.handle, name: identity.rawValue.capitalized + " Demo",
                       unread: identity == .prism || identity == .canvas)
    }
    static let examples = Array(directory.prefix(8))
    static func find(_ username: String) -> PreviewContact {
        directory.first { $0.username == username } ?? PreviewContact(username: username, name: username)
    }
}
final class FeedScrollState: ObservableObject {
    // Session-only positions belong to the profile, never to a backup file.
    var reels: [String: Int] = [:]
    private var offsets: [String: [AppTab: CGFloat]] = [:]

    func position(_ tab: AppTab, for user: String) -> CGFloat {
        offsets[user]?[tab] ?? 0
    }

    func remember(_ offset: CGFloat, in tab: AppTab, for user: String) {
        guard !user.isEmpty, tab != .reels, offset.isFinite else { return }
        offsets[user, default: [:]][tab] = max(0, offset)
    }

    @Published private var compactTabs: Set<AppTab> = []
    @Published var searchPresented = false
    @Published var creating = false
    @Published var homeReset = 0
    @Published var exploreReset = 0
    @Published var profileReset = 0
    @Published var messagesReset = 0
    @Published var reelsReset = 0

    func isCompact(_ tab: AppTab) -> Bool { compactTabs.contains(tab) }

    func setCompact(_ value: Bool, for tab: AppTab) {
        guard isCompact(tab) != value else { return }
        if value { compactTabs.insert(tab) }
        else { compactTabs.remove(tab) }
    }

    func resetLayout() {
        compactTabs.removeAll()
        searchPresented = false
        creating = false
    }
}
struct PreviewMessage: Identifiable, Codable {
    var id = UUID()
    var text: String
    var outgoing: Bool
    var date = Date()
    var replyTo: String?
    var replyID: UUID?
    // Only new messages explicitly linked on delivery may cross inboxes.
    var linked: Bool?
    var readAt: Date?
    var reaction: String?
    var attachment: String?
    var sharedContent: SharedChatContent?
    var editedAt: Date?
}
// Optional metadata keeps conversations saved by previous builds decodable.
struct SharedChatContent: Codable {
    var authorUsername: String
    var mediaIndex: Int
    var caption: String
    var mediaID: String?
    var postID: Int?
    static func sample(index: Int) -> Self {
        Self(authorUsername: "_.wp1", mediaIndex: index, caption: "A little inspiration ✨")
    }
}
struct PreviewComment: Identifiable, Codable {
    var id = UUID()
    var username: String
    var text: String
    var likes: Int = 0
    // Legacy archives stored only one viewer's heart.
    var liked = false
    var likedBy: Set<String>?
    var age = "10w"
    var pinned: Bool?
    func isLiked(by username: String) -> Bool { likedBy?.contains(username) == true }
}
struct ConversationState: Codable, Equatable {
    var unread: Bool?
    var deleted = false
    var folder: InboxFolder?
    var nightSky: Bool?
    var manualOnly: Bool?
    var muted: Bool?
    var nickname: String?
}
enum ChatScrollMetrics {
    static func distanceToBottom(contentBottom: CGFloat, viewportBottom: CGFloat) -> CGFloat {
        max(0, contentBottom - viewportBottom)
    }
    static func shouldShowJump(distance: CGFloat, wasVisible: Bool) -> Bool {
        distance > (wasVisible ? 90 : 180)
    }
}
@MainActor final class PreviewSocialStore: ObservableObject {
    @Published private(set) var conversations: [String: [PreviewMessage]] = [:]
    @Published private(set) var comments: [String: [PreviewComment]] = [:]
    @Published private(set) var incomingMode: [String: Bool] = [:]
    @Published private(set) var inbox: [String: ConversationState] = [:]
    private let studio: PreviewStudio
    @Published private var notes: [String: String] = [:]
    @Published private var noteDetails: [String: NoteDetails] = [:]
    @Published private(set) var usesSampleInbox = true
    private var messagesReset = false
    private var owner: String
    private var savedInboxes: [String: SavedInbox] = [:]
    private var selectionObserver: AnyCancellable?
    private var removalObserver: AnyCancellable?
    private let key = "instagramlike.local-interactions.v1"
    init(defaults: UserDefaults = .standard, studio: PreviewStudio? = nil, accounts: AccountStore? = nil) {
        self.studio = studio ?? PreviewStudio.shared
        owner = accounts?.selectedUsername ?? defaults.string(forKey: "instagramlike.publicProfiles.v1.selected") ?? PublicProfile.owner.username
        do {
            if let saved = try self.studio.loadArchive(SocialArchive.self, name: "social.json") {
                apply(saved, owner: owner)
                if saved.comments.values.contains(where: { $0.contains(where: \.liked) }) ||
                    saved.inboxes?.contains(where: { savedInboxes[$0.key]?.notes != $0.value.notes }) == true {
                    persist()
                }
            } else {
                let chats = defaults.data(forKey: key + ".chats")
                let comments = defaults.data(forKey: key + ".comments")
                let inbox = defaults.data(forKey: key + ".inbox")
                let legacy = SocialArchive(
                    conversations: try chats.map { try JSONDecoder().decode([String: [PreviewMessage]].self, from: $0) } ?? [:],
                    comments: try comments.map { try JSONDecoder().decode([String: [PreviewComment]].self, from: $0) } ?? [:],
                    incomingMode: defaults.dictionary(forKey: key + ".incomingMode") as? [String: Bool] ?? [:],
                    messagesReset: defaults.bool(forKey: "instagramlike.messagesReset"),
                    inbox: try inbox.map { try JSONDecoder().decode([String: ConversationState].self, from: $0) }
                )
                apply(legacy, owner: owner)
                // Checkpoint the legacy inbox before the user can switch accounts.
                persist()
            }
        } catch {
            self.studio.markArchiveUnreadable("social.json", error: error)
        }
        selectionObserver = accounts?.$selectedUsername.sink { [weak self] username in
            self?.switchInbox(to: username)
        }
        removalObserver = self.studio.removedPostIDs.sink { [weak self] ids in
            guard let self else { return }
            let keys = ids.map(String.init).filter { self.comments[$0] != nil }
            guard !keys.isEmpty else { return }
            for key in keys { self.comments[key] = nil }
            self.persist()
        }
    }

    private var currentInbox: SavedInbox {
        SavedInbox(conversations: conversations, incomingMode: incomingMode, inbox: inbox,
                   messagesReset: messagesReset, usesSamples: usesSampleInbox, notes: notes,
                   noteDetails: noteDetails.isEmpty ? nil : noteDetails)
    }

    private func loadInbox(_ value: SavedInbox) {
        conversations = value.conversations
        incomingMode = value.incomingMode
        inbox = value.inbox
        messagesReset = value.messagesReset
        usesSampleInbox = value.usesSamples
        notes = value.notes
        noteDetails = (value.noteDetails ?? [:]).filter { value.notes[$0.key] != nil && $0.value.isValid }
    }

    func switchInbox(to username: String) {
        guard username != owner else { return }
        savedInboxes[owner] = currentInbox
        owner = username
        loadInbox(savedInboxes[username] ?? SavedInbox())
    }

    var noteUsernames: [String] {
        // A blank account stays blank. Also surface authored notes from people
        // this viewer follows or already has a conversation with.
        let chats = conversations.keys.filter { inbox[$0]?.deleted != true }
        let contacts = Set(studio.preferences(owner).following).union(chats)
        let candidates = Set(notes.keys).union(contacts)
        let visible = candidates.compactMap { name -> (String, Date)? in
            let note = note(for: name)
            return note.isEmpty ? nil : (name, note.details.editedAt ?? .distantPast)
        }
        return visible.sorted { a, b in
            a.1 == b.1 ? a.0 < b.0 : a.1 > b.1
        }.map { $0.0 }
    }

    func hasLocalNote(for username: String) -> Bool { notes[username] != nil }

    func note(for username: String) -> InboxNote {
        guard studio.canSeeProfileContent(username, as: owner) else { return InboxNote(text: "") }
        let local = InboxNote(text: notes[username] ?? "", details: noteDetails[username])
        // Only look up the other profile's own note. Do not merge inboxes or
        // write the displayed copy back when switching accounts or exporting.
        guard username != owner, let author = savedInboxes[username],
              let text = author.notes[username] else { return local }
        let details = author.noteDetails?[username]
        let published = InboxNote(text: text, details: details?.isValid == true ? details : nil)
        return InboxNote.visible(local: local, published: published)
    }

    func selectNote(_ username: String) -> NoteSelection {
        NoteSelection(owner: owner, username: username, note: note(for: username))
    }

    @discardableResult func setNote(_ text: String, for username: String) -> Bool {
        saveNote(InboxNote(text: text), selection: selectNote(username))
    }

    // A sheet may outlive its originating account or an import. Commit the text,
    // appearance and pin together only while the original note is still current.
    func saveNote(_ draft: InboxNote, selection: NoteSelection) -> Bool {
        let username = selection.username
        guard selection.owner == owner, AccountStore.isPublicHandle(username),
              note(for: username) == selection.note else { return false }
        let note = draft.preparedForSaving()
        guard note.details.isValid else { return false }
        var texts = notes
        var details = noteDetails
        texts[username] = note.isEmpty ? nil : note.text
        details[username] = note.isEmpty ? nil : note.details
        var updated = archive()
        updated.inboxes?[owner]?.notes = texts
        updated.inboxes?[owner]?.noteDetails = details.isEmpty ? nil : details
        guard studio.saveArchive(updated, name: "social.json") else { return false }
        notes = texts
        noteDetails = details
        return true
    }

    func replyToNote(_ selection: NoteSelection, text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let username = selection.username
        guard selection.owner == owner, username != owner, !value.isEmpty,
              !selection.note.isEmpty, note(for: username) == selection.note else { return false }
        var messages = messages(for: username)
        messages.append(PreviewMessage(text: value, outgoing: true, replyTo: selection.note.summary))
        return storeNewMessages(messages, username: username)
    }
    func messages(for username: String) -> [PreviewMessage] {
        if let stored = conversations[username] { return stored }
        guard usesSampleInbox, inbox[username]?.deleted != true, !messagesReset, PreviewContact.examples.contains(where: { $0.username == username }) else { return [] }
        return [
            PreviewMessage(text: DemoIdentity.invitation, outgoing: false),
            PreviewMessage(text: DemoIdentity.reply, outgoing: true)
        ]
    }
    // Hide inaccessible previews without overwriting the conversation when a
    // message is edited or a viewer is later added back to Close Friends.
    func displayMessage(_ message: PreviewMessage) -> PreviewMessage {
        displayMessage(message, visible: { studio.visiblePost($0) != nil })
    }
    private func displayMessage(_ message: PreviewMessage, visible: (Int) -> Bool) -> PreviewMessage {
        guard let id = message.sharedContent?.postID, id > 0, !visible(id) else { return message }
        // Older forwarded chat attachments have a synthetic ID, not a feed item.
        if (50_000..<100_000).contains(id), studio.post(id) == nil { return message }
        var placeholder = message
        placeholder.attachment = nil
        placeholder.sharedContent = nil
        placeholder.text = "Post unavailable"
        return placeholder
    }
    func displayMessages(for username: String) -> [PreviewMessage] {
        let list = messages(for: username)
        guard list.contains(where: { $0.sharedContent?.postID != nil }) else { return list }
        let ids = Set(studio.visiblePosts.map(\.id))
        return list.map { displayMessage($0, visible: ids.contains) }
    }
    func prepareConversation(_ username: String) {
        if conversations[username] == nil { conversations[username] = messages(for: username) }
        var settings = inbox[username] ?? ConversationState()
        settings.deleted = false
        inbox[username] = settings
        markRead([username])
    }
    func chatSettings(_ username: String) -> ConversationState { inbox[username] ?? ConversationState() }
    func customizeChat(_ username: String, _ change: (inout ConversationState) -> Void) {
        var settings = chatSettings(username)
        change(&settings)
        inbox[username] = settings
        persist()
    }
    @discardableResult func send(_ text: String, to username: String, replyTo: String? = nil, replyID: UUID? = nil) -> Bool {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return false }
        var list = messages(for: username)
        let original = replyID.flatMap { id in list.first { $0.id == id } }
        guard replyID == nil || original != nil else { return false }
        list.append(PreviewMessage(text: value, outgoing: !isIncoming(username), replyTo: replyTo, replyID: original?.id))
        return storeNewMessages(list, username: username)
    }
    func sendAttachment(_ type: String, to username: String) {
        guard ["photo", "reel"].contains(type) else { return }
        var list = messages(for: username)
        list.append(PreviewMessage(text: type == "reel" ? "Reel preview" : "Photo preview", outgoing: !isIncoming(username), attachment: type, sharedContent: .sample(index: list.count)))
        storeNewMessages(list, username: username)
    }
    func isIncoming(_ username: String) -> Bool { incomingMode[username] ?? false }
    func setIncoming(_ value: Bool, username: String) { incomingMode[username] = value; persist() }
    func sendMedia(_ media: StudioMedia, to username: String, asReel: Bool = false) {
        var list = messages(for: username)
        let kind = asReel ? "reel" : media.kind == "video" ? "video" : "image"
        list.append(PreviewMessage(text: kind == "image" ? "Photo" : "Video", outgoing: !isIncoming(username), attachment: kind,
            sharedContent: SharedChatContent(authorUsername: isIncoming(username) ? username : owner, mediaIndex: 0, caption: "", mediaID: media.id)))
        storeNewMessages(list, username: username)
    }
    func sharePost(_ post: DemoPost, to username: String) {
        let custom = studio.post(post.id)
        if let author = custom?.username, !studio.canSeeProfileContent(author, as: username) { return }
        if post.closeFriendsOnly || custom?.closeFriendsOnly == true {
            let author = custom?.username ?? post.username
            guard studio.canViewCloseFriends(of: author, as: owner),
                  studio.canViewCloseFriends(of: author, as: username) else { return }
        }
        var list = messages(for: username)
        list.append(PreviewMessage(text: "Shared post by @" + post.username, outgoing: !isIncoming(username), attachment: { if case .localVideo = post.media { return "reel" }; return "post" }(),
            sharedContent: SharedChatContent(authorUsername: post.username, mediaIndex: post.id % 2, caption: post.caption,
                mediaID: studio.mediaID(for: post.media) ?? custom?.mediaIDs.first, postID: custom?.id)))
        storeNewMessages(list, username: username)
    }
    func canLink(_ peer: String) -> Bool {
        peer != owner && studio.isLocalAccount(owner) && studio.isLocalAccount(peer)
    }

    func syncEnabled(_ peer: String) -> Bool {
        canLink(peer) && chatSettings(peer).manualOnly != true &&
            savedInboxes[peer]?.inbox[owner]?.manualOnly != true
    }

    // Commit both views in the same atomic social archive. Never copy a backlog,
    // viewer-specific settings or manually simulated incoming messages.
    @discardableResult private func storeNewMessages(_ list: [PreviewMessage], username: String) -> Bool {
        guard var message = list.last else { return false }
        var mine = list
        var other = savedInboxes[username] ?? SavedInbox()
        var settings = chatSettings(username)
        settings.deleted = false
        settings.unread = !message.outgoing
        if message.outgoing && syncEnabled(username) {
            message.linked = true
            mine[mine.count - 1] = message
            message.outgoing = false
            // A reply to local history must not expose the quoted message in a
            // different inbox that never received the original.
            if let reply = message.replyID,
               other.conversations[owner]?.contains(where: { $0.id == reply && $0.linked == true }) != true {
                message.replyID = nil
                message.replyTo = nil
            }
            other.conversations[owner, default: []].append(message)
            if let previous = other.conversations[owner]?.dropLast().last, previous.date > message.date {
                other.conversations[owner]?.sort { $0.date < $1.date }
            }
            other.inbox[owner, default: ConversationState()].deleted = false
            other.inbox[owner]?.unread = true
        }
        if let previous = mine.dropLast().last, previous.date > message.date {
            mine.sort { $0.date < $1.date }
        }
        return commitThread(mine, peer: username, settings: settings, other: message.linked == true ? other : nil)
    }

    @discardableResult private func commitThread(_ messages: [PreviewMessage], peer: String,
                                                  settings: ConversationState, other: SavedInbox?) -> Bool {
        var snapshot = archive()
        snapshot.inboxes?[owner]?.conversations[peer] = messages
        snapshot.inboxes?[owner]?.inbox[peer] = settings
        if let other { snapshot.inboxes?[peer] = other }
        guard studio.saveArchive(snapshot, name: "social.json") else { return false }
        if let other { savedInboxes[peer] = other }
        conversations[peer] = messages
        inbox[peer] = settings
        return true
    }

    // Apply the same operation to the existing linked copy only. Never replace
    // a whole message: direction, read status and visible quotes belong to each inbox.
    private func changeMessage(_ id: UUID, in peer: String, both: Bool = true,
                               _ change: (inout [PreviewMessage], Int) -> Void) -> Bool {
        var mine = messages(for: peer)
        guard let index = mine.firstIndex(where: { $0.id == id }) else { return false }
        var other: SavedInbox?
        if both, mine[index].linked == true, canLink(peer), var target = savedInboxes[peer],
           var theirs = target.conversations[owner],
           let i = theirs.firstIndex(where: { $0.id == id && $0.linked == true }) {
            let wasUnread = !theirs[i].outgoing && theirs[i].readAt == nil
            let count = theirs.count
            change(&theirs, i)
            if wasUnread, theirs.count < count, !theirs.contains(where: { !$0.outgoing && $0.readAt == nil }) {
                target.inbox[owner]?.unread = false
            }
            target.conversations[owner] = theirs
            other = target
        }
        change(&mine, index)
        return commitThread(mine, peer: peer, settings: chatSettings(peer), other: other)
    }
    // Switching accounts to read badge counts would also change the active draft.
    func unreadChatCount(for username: String) -> Int {
        guard let data = username == owner ? currentInbox : savedInboxes[username] else { return 0 }
        var count = data.inbox.filter { entry in
            entry.key != username && !entry.value.deleted && entry.value.unread == true
        }.count
        if data.usesSamples && !data.messagesReset {
            count += PreviewContact.examples.filter { contact in
                let state = data.inbox[contact.username]
                return contact.username != username && contact.unread && state?.unread == nil && state?.deleted != true
            }.count
        }
        return count
    }
    func hasOtherUnread(_ profiles: [PublicProfile], excluding current: String) -> Bool {
        profiles.contains {
            $0.username != current && (unreadChatCount(for: $0.username) > 0 || studio.unreadActivityCount(for: $0.username) > 0)
        }
    }
    var hasUnreadMessages: Bool {
        if inbox.contains(where: { $0.key != owner && !$0.value.deleted && $0.value.unread == true }) { return true }
        return usesSampleInbox && !messagesReset && PreviewContact.examples.contains {
            $0.username != owner && isUnread($0.username)
        }
    }
    func folder(for username: String) -> InboxFolder {
        if let folder = inbox[username]?.folder { return folder }
        if usesSampleInbox && username == DemoIdentity.cinema.handle { return .requests }
        if usesSampleInbox && username == DemoIdentity.echo.handle { return .general }
        return .primary
    }
    func moveConversation(_ username: String, to folder: InboxFolder) {
        guard inbox[username]?.deleted != true else { return }
        inbox[username, default: ConversationState()].folder = folder
        persist()
    }
    func markRead(_ usernames: [String]) {
        var snapshot = archive()
        let now = Date()
        var mine = currentInbox
        for username in usernames where mine.inbox[username]?.deleted != true {
            mine.inbox[username, default: ConversationState()].unread = false
            guard canLink(username), var list = mine.conversations[username],
                  var peer = snapshot.inboxes?[username], var theirs = peer.conversations[owner] else { continue }
            var read = Set<UUID>()
            for i in list.indices where !list[i].outgoing && list[i].linked == true && list[i].readAt == nil {
                list[i].readAt = now
                read.insert(list[i].id)
            }
            guard !read.isEmpty else { continue }
            for i in theirs.indices where theirs[i].outgoing && theirs[i].linked == true && read.contains(theirs[i].id) {
                theirs[i].readAt = now
            }
            mine.conversations[username] = list
            peer.conversations[owner] = theirs
            snapshot.inboxes?[username] = peer
        }
        snapshot.inboxes?[owner] = mine
        guard studio.saveArchive(snapshot, name: "social.json") else { return }
        savedInboxes = snapshot.inboxes ?? [:]
        conversations = mine.conversations
        inbox = mine.inbox
    }
    func isUnread(_ username: String) -> Bool {
        guard inbox[username]?.deleted != true else { return false }
        return inbox[username]?.unread ?? (usesSampleInbox && !messagesReset && PreviewContact.find(username).unread)
    }
    func markUnread(_ unread: Bool, username: String) {
        guard inbox[username]?.deleted != true else { return }
        if !unread { markRead([username]); return }
        var value = inbox[username] ?? ConversationState(); value.unread = unread; inbox[username] = value; persist()
    }
    func deleteConversation(_ username: String) {
        conversations[username] = []; inbox[username] = ConversationState(unread: false, deleted: true)
        incomingMode.removeValue(forKey: username); persist()
    }
    func sortedContacts(_ candidates: [PreviewContact]) -> [PreviewContact] {
        var seen = Set<String>()
        let values = candidates.filter {
            seen.insert($0.username).inserted && inbox[$0.username]?.deleted != true && (!messagesReset || conversations[$0.username]?.isEmpty == false)
        }
        // Keep a stable original order for contacts with no message history.
        return values.enumerated().sorted { lhs, rhs in
            let left = conversations[lhs.element.username]?.last?.date ?? .distantPast
            let right = conversations[rhs.element.username]?.last?.date ?? .distantPast
            return left == right ? lhs.offset < rhs.offset : left > right
        }.map(\.element)
    }
    func rename(_ old: String, to new: String) {
        guard old != new else { return }
        var archives = archive().inboxes ?? [:]
        if let renamed = archives.removeValue(forKey: old) { archives[new] = renamed }
        for key in Array(archives.keys) {
            guard var value = archives[key] else { continue }
            if let messages = value.conversations.removeValue(forKey: old) {
                var ids = Set<UUID>()
                value.conversations[new] = ((value.conversations[new] ?? []) + messages)
                    .filter { ids.insert($0.id).inserted }.sorted { $0.date < $1.date }
            }
            for peer in Array(value.conversations.keys) {
                guard var messages = value.conversations[peer] else { continue }
                for index in messages.indices where messages[index].sharedContent?.authorUsername == old {
                    messages[index].sharedContent?.authorUsername = new
                }
                value.conversations[peer] = messages
            }
            if let state = value.inbox.removeValue(forKey: old) { value.inbox[new] = state }
            if let mode = value.incomingMode.removeValue(forKey: old) { value.incomingMode[new] = mode }
            if let note = value.notes.removeValue(forKey: old) {
                value.notes[new] = note
                let details = value.noteDetails?.removeValue(forKey: old)
                value.noteDetails?[new] = details
            }
            archives[key] = value
        }
        savedInboxes = archives
        if owner == old { owner = new }
        loadInbox(archives[owner] ?? SavedInbox())
        for key in Array(comments.keys) {
            var list = comments[key] ?? []
            for index in list.indices {
                if list[index].username == old { list[index].username = new }
                if list[index].likedBy?.remove(old) != nil { list[index].likedBy?.insert(new) }
            }
            comments[key] = list
        }
        persist()
    }

    func archive() -> SocialArchive {
        var archives = savedInboxes
        archives[owner] = currentInbox
        return SocialArchive(conversations: [:], comments: comments, incomingMode: [:], inboxes: archives)
    }

    func apply(_ archive: SocialArchive, owner: String) {
        self.owner = owner
        let scoped = archive.scoped(to: owner)
        comments = scoped.comments
        savedInboxes = scoped.inboxes ?? [:]
        loadInbox(savedInboxes[owner] ?? SavedInbox())
    }

    @discardableResult func react(_ emoji: String, to messageID: UUID, in username: String) -> Bool {
        let current = messages(for: username).first { $0.id == messageID }?.reaction
        return changeMessage(messageID, in: username) { list, index in
            list[index].reaction = current == emoji ? nil : emoji
        }
    }
    func commentTotal(_ post: Int, configured: Int? = nil) -> Int {
        if let value = studio.post(post) {
            return value.usesCustomCommentCount ? value.comments : automaticCommentCount(for: value)
        }
        return configured ?? commentList(for: post).count
    }
    func automaticCommentCount(for post: StudioPost) -> Int {
        comments[String(post.id)]?.count ?? (post.isSample == true ? Self.sampleComments.count : 0)
    }
    func commentList(for post: Int) -> [PreviewComment] {
        if let stored = comments[String(post)] { return stored }
        if let value = studio.post(post) {
            if value.isSample != true { return [] }
        } else if post >= 100_000 { return [] }
        return Self.sampleComments
    }
    private static let sampleComments = [
        PreviewComment(username: DemoIdentity.comet.handle, text: "Angel", likes: 2),
        PreviewComment(username: DemoIdentity.fern.handle, text: "❤️", likes: 1),
        PreviewComment(username: DemoIdentity.indigo.handle, text: "❤️❤️❤️", likes: 1, age: "9w"),
        PreviewComment(username: DemoIdentity.lagoon.handle, text: "Perfection ❤️", likes: 17),
        PreviewComment(username: DemoIdentity.mist.handle, text: "Love this ❤️", likes: 1),
        PreviewComment(username: DemoIdentity.nova.handle, text: "so beautiful ✨", likes: 1, age: "3w")
    ]
    func addComment(_ text: String, post: Int, username: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        var list = commentList(for: post); list.append(PreviewComment(username: username, text: value, age: "now"))
        var snapshot = archive()
        snapshot.comments[String(post)] = list
        guard studio.saveArchive(snapshot, name: "social.json") else { return }
        comments[String(post)] = list
        if let author = studio.visiblePost(post)?.username {
            studio.notify(author, from: username, type: "comment", postID: post, detail: value)
        }
    }
    func likeComment(_ id: UUID, post: Int) {
        var list = commentList(for: post)
        guard let index = list.firstIndex(where: { $0.id == id }) else { return }
        var viewers = list[index].likedBy ?? []
        let added = viewers.insert(owner).inserted
        if !added { viewers.remove(owner) }
        list[index].likedBy = viewers.isEmpty ? nil : viewers
        let count = list[index].likes
        list[index].likes = max(viewers.count, added ? min(count, Int.max - 1) + 1 : count - 1)
        comments[String(post)] = list; persist()
    }
    func replaceComments(_ values: [PreviewComment], post: Int) { comments[String(post)] = values; persist() }
    func setCommentPinned(_ id: UUID, post: Int, pinned: Bool) {
        var values = commentList(for: post)
        guard let index = values.firstIndex(where: { $0.id == id }) else { return }
        values[index].pinned = pinned; replaceComments(values, post: post)
    }
    @discardableResult func updateMessage(_ id: UUID, in username: String, text: String, media: StudioMedia? = nil) -> Bool {
        guard let original = messages(for: username).first(where: { $0.id == id }),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || original.attachment != nil,
              original.sharedContent == nil || displayMessage(original).sharedContent != nil else { return false }
        guard text != original.text || media != nil else { return true }
        let editedAt = Date()
        let author = original.outgoing ? owner : username
        return changeMessage(id, in: username) { list, index in
            list[index].text = text
            list[index].editedAt = editedAt
            list[index].sharedContent?.caption = text
            if let media {
                if list[index].sharedContent == nil {
                    list[index].sharedContent = SharedChatContent(authorUsername: author, mediaIndex: 0, caption: text)
                }
                list[index].sharedContent?.mediaID = media.id
                if ["image", "video"].contains(list[index].attachment ?? "") {
                    list[index].attachment = media.kind == "video" ? "video" : "image"
                }
            }
            for i in list.indices where list[i].replyID == id {
                list[i].replyTo = text
            }
        }
    }

    @discardableResult func setMessageDate(_ id: UUID, in username: String, to date: Date) -> Bool {
        changeMessage(id, in: username) { list, index in
            list[index].date = date
            list.sort { $0.date < $1.date }
        }
    }

    @discardableResult func deleteMessage(_ id: UUID, in username: String, forEveryone: Bool = false) -> Bool {
        changeMessage(id, in: username, both: forEveryone) { list, index in
            list.remove(at: index)
            for i in list.indices where list[i].replyID == id {
                list[i].replyID = nil
                list[i].replyTo = "Message unavailable"
            }
        }
    }
    func resetMessages() { conversations = [:]; incomingMode = [:]; inbox = [:]; messagesReset = true; persist() }
    func resetFeedComments() { comments = [:]; persist() }
    // Seed comment IDs must be stable between reads so a tap can find its row.
    func prepareComments(for post: Int) {
        if comments[String(post)] == nil { comments[String(post)] = commentList(for: post) }
    }
    private func persist() {
        studio.saveArchive(archive(), name: "social.json")
    }
}

// Relative labels are derived from saved send times; editing never resets the clock.
enum PreviewTime {
    static func age(_ date: Date, now: Date = Date()) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 60 { return "Just now" }
        if seconds < 3600 { return "\(Int(seconds / 60))m ago" }
        if seconds < 86400 { return "\(Int(seconds / 3600))h ago" }
        if seconds < 604800 { return "\(Int(seconds / 86400))d ago" }
        if seconds < 31536000 { return "\(Int(seconds / 604800))w ago" }
        return "\(Int(seconds / 31536000))y ago"
    }
    static func inbox(_ message: PreviewMessage, now: Date = Date()) -> String {
        (message.outgoing ? "You: " : "") + message.text + " · " + age(message.date, now: now)
    }
}
