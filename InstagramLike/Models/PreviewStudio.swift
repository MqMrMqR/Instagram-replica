import SwiftUI
import Combine
import CryptoKit
import Darwin
import AVFoundation
import UniformTypeIdentifiers

struct StudioMedia: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var kind: String // image or video
    var reference: String // bundled asset/clip name, or a managed file name
    var imported = false
    var poster: String?
    static var samples: [Self] {
        (1...7).map { Self(id: "photo\($0)", title: "Sample photo \($0)", kind: "image", reference: String(format: "DemoPhoto%02d", $0)) }
        + (0..<2).map { Self(id: "clip\($0)", title: "Sample video \($0 + 1)", kind: "video", reference: "\($0)") }
    }
}
struct StudioHighlight: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var mediaIDs: [String]
}
struct StudioProfileBubble: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var kind = "channel"
    var target = ""
    static let kinds = ["username", "music", "channel", "link"]
    var symbol: String {
        switch kind {
        case "username": return "profile.threads"
        case "music": return "profile.track"
        case "link": return "profile.link"
        default: return "profile.channel"
        }
    }
}
struct StudioFriendship: Codable, Equatable {
    var isCloseFriend = false
    var addedMeToCloseFriends = false
}
struct ProfileDisplayOptions: Codable, Equatable {
    var showProfileNote: Bool?
    var showDashboard: Bool?
    var showCategory: Bool?
    var showHighlights: Bool?
    var showEmail: Bool?
    var email: String?
    var additionalLinks: [String]?
    var gender: String?
    var aiCreator: Bool?
    var gridOrder: [Int]?
    var pins: [Int]?
}

struct AccountPreferences: Codable, Equatable {
    var display: ProfileDisplayOptions?
    // Legacy privateProfiles only controls the personal/creator layout.
    var requiresApproval: Bool?
    var recentSearches: [String]?
    var followsMe = false
    var isFollowing = false
    var isCloseFriend = false
    var addedMeToCloseFriends = false
    var hasStory = false
    var closeStory = false
    var storyCustomized: Bool?
    var followers: [String] = []
    var following: [String] = []
    var highlights: [StudioHighlight] = []
    var highlightsCustomized: Bool?
    var profileBubbles: [StudioProfileBubble]?
    var dashboard: DashboardSettings?
    var savedPostIDs: [Int]?
    // The key is the viewer, not the account being viewed.
    var friendships: [String: StudioFriendship]?
}
struct StudioPost: Codable, Identifiable, Equatable {
    var id: Int
    var username: String
    var caption = ""
    var mediaIDs: [String] = ["photo1"]
    var placements: Set<String> = ["home", "profile"]
    var likes = 0
    var comments = 0
    var overrideCommentCount: Bool?
    var usesCustomCommentCount: Bool {
        // Older demo posts shipped with six comments. Keep other positive edits.
        overrideCommentCount ?? (comments > 0 && !(isSample == true && comments == 6))
    }
    var reposts = 0
    var shares = 0
    var saves = 0
    var aspectRatio: Double = 0.8
    var highlightTitle = "Highlights"
    var tags: String?
    var views: Int?
    var insightViewers: Int?
    var insightFollows: Int?
    var contentType: String?
    var closeFriendsOnly: Bool?
    var isSample: Bool?
    var likedBy: [String]?
    var repostedBy: [String]?
    var repostThoughts: [String: String]?
    var publishedAt: Date?
    var dateStyle: String?
    var customDateLabel: String?
    var type: String { contentType ?? (placements.contains("reels") ? "reel" : "post") }
    static let locations = ["home", "reels", "explore", "profile", "story", "highlight"]
}
struct StudioState: Codable, Equatable {
    var media: [StudioMedia] = []
    var posts: [StudioPost] = []
    var preferences: [String: AccountPreferences] = [:]
    var showSamples = true
    var customizationEnabled: Bool?
    var samplesMigrated: Bool?
    var relationshipsMigrated: Bool?
    var activity: [StudioActivity]?
    var mediaTitles: [String: String]?
    var hiddenMediaIDs: [String]?
    var enabled: Bool { customizationEnabled ?? true }

    // Older saves have a single Activity list. Resolve it once, while the
    // original account list and active account are still known.
    mutating func scopeActivity(owner: String, profiles: [PublicProfile], legacySeen: Bool) {
        guard let original = activity, original.contains(where: { $0.recipient == nil }) else { return }
        let saved = Set(profiles.map(\.username))
        let authors = Dictionary(posts.map { ($0.id, $0.username) }, uniquingKeysWith: { first, _ in first })
        activity = original.map { entry in
            guard entry.recipient == nil else { return entry }
            var item = entry
            if let id = item.postID, let author = authors[id], saved.contains(author) {
                item.recipient = author
            } else {
                item.recipient = owner
            }
            item.seen = item.seen ?? legacySeen
            return item
        }
    }
}
struct StudioActivity: Codable, Identifiable, Equatable {
    var id = UUID()
    var username: String
    var type = "like"
    var postID: Int?
    var date = Date()
    var detail = ""
    var recipient: String?
    var seen: Bool?
    var automatic: Bool?
    var pendingRequest: Bool?
    static let types = ["like", "follow", "sharedPost", "comment"]
    var text: String {
        if pendingRequest == true { return "requested to follow you." }
        switch type {
        case "follow": return "started following you."
        case "sharedPost": return "shared a post."
        case "comment": return "commented: " + detail
        default: return "liked your post."
        }
    }
}
struct AccountArchive: Codable {
    var profiles: [PublicProfile]
    var directory: [String: PublicProfile]
    var overrides: [String: PublicProfile]
    var selected: String
    var privateProfiles: Set<String>?
}
struct SavedInbox: Codable {
    var conversations: [String: [PreviewMessage]] = [:]
    var incomingMode: [String: Bool] = [:]
    var inbox: [String: ConversationState] = [:]
    var messagesReset = false
    var usesSamples = false
    var notes: [String: String] = [:]
    var noteDetails: [String: NoteDetails]?
}
struct SocialArchive: Codable {
    var conversations: [String: [PreviewMessage]]
    var comments: [String: [PreviewComment]]
    var incomingMode: [String: Bool]
    var messagesReset: Bool?
    var inbox: [String: ConversationState]?
    var inboxes: [String: SavedInbox]?

    private static let sampleNotes = [
        PublicProfile.owner.username: "Just curious…",
        DemoIdentity.orbit.handle: "Golden hour ☀️",
        DemoIdentity.prism.handle: "Coffee and rain ☕️",
        DemoIdentity.melody.handle: "♫ On repeat",
        DemoIdentity.lens.handle: "Film day 🎬",
        DemoIdentity.pixel.handle: "Any plans today?"
    ]

    // Match only unedited defaults shipped in build 6, even when restoring
    // a backup with several inboxes. Never recreate a deleted note.
    private static let legacyNoteDigests = [
        DemoIdentity.prism.handle: "994a98db3f7d6edaa1ead53e9ec971868aaef78c39920e7b175ae1508edefa73",
        DemoIdentity.pixel.handle: "5b80dfeaedce38f38831dba6f67a6c349617fee2a11ac9767824ace41fcec3aa"
    ]

    func scoped(to owner: String) -> SocialArchive {
        var archive = self
        // Old saves cannot identify the liker. Attribute the one existing
        // heart to the selected account once, without changing the total.
        for (key, list) in comments where list.contains(where: \.liked) {
            archive.comments[key] = list.map { comment in
                var value = comment
                if value.liked && value.likedBy == nil { value.likedBy = [owner] }
                value.liked = false
                return value
            }
        }
        if let inboxes {
            for (account, inbox) in inboxes where inbox.usesSamples {
                for (name, digest) in Self.legacyNoteDigests {
                    guard inbox.noteDetails?[name] == nil, let text = inbox.notes[name] else { continue }
                    let hash = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
                    if hash == digest { archive.inboxes?[account]?.notes[name] = Self.sampleNotes[name] }
                }
            }
            return archive
        }
        let samples = owner == PublicProfile.owner.username
        let migrated = SavedInbox(conversations: conversations, incomingMode: incomingMode, inbox: inbox ?? [:],
                                  messagesReset: messagesReset ?? false, usesSamples: samples, notes: samples ? Self.sampleNotes : [:])
        return SocialArchive(conversations: [:], comments: archive.comments, incomingMode: [:], inboxes: [owner: migrated])
    }
}
struct StudioBackup: Codable {
    var version = 2
    var createdAt = Date()
    var studio: StudioState
    var accounts: AccountArchive
    var social: SocialArchive
    var haptics: Bool
    var files: [String: Data]
}
enum StudioError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { if case .invalid(let message) = self { return message }; return nil }
}

@MainActor final class PreviewStudio: ObservableObject {
    static let shared = PreviewStudio()
    nonisolated static let maxFileBytes = StreamingSave.maximumFileBytes
    @Published private(set) var state = StudioState()
    let removedPostIDs = PassthroughSubject<Set<Int>, Never>()
    @Published private var selectedViewer = PublicProfile.owner.username
    private var viewer: String { state.enabled ? selectedViewer : PublicProfile.owner.username }

    func observeViewer(_ selection: Published<String>.Publisher) {
        selection.removeDuplicates().assign(to: &$selectedViewer)
    }
    // With customization turned off, interaction with sample posts stays temporary.
    @Published private var sampleReactions: [Int: StudioPost] = [:]
    @Published private var sampleBookmarks: [String: [Int]] = [:]
    @Published var errorMessage: String?
    private let defaults: UserDefaults
    let root: URL
    private(set) var activeDirectory: URL
    var mediaDirectory: URL { activeDirectory.appendingPathComponent("Media", isDirectory: true) }
    var recoveryURL: URL { root.appendingPathComponent("before-last-import.json") }
    var hasRecovery: Bool { FileManager.default.fileExists(atPath: recoveryURL.path) }
    private var replacingSave = false
    weak var accounts: AccountStore?
    func isLocalAccount(_ username: String) -> Bool {
        state.enabled && accounts?.profiles.contains(where: { $0.username == username }) == true
    }
    private var storageRevision = UUID()
    private var unreadableArchives: Set<String> = []

    private struct StorageSelection: Codable {
        let directory: String
        let haptics: Bool
    }
    var allMedia: [StudioMedia] { (StudioMedia.samples + state.media).map { item in
        var item = item; item.title = state.mediaTitles?[item.id] ?? item.title; return item
    } }
    var library: [StudioMedia] { allMedia.filter { !(state.hiddenMediaIDs ?? []).contains($0.id) } }
    init(root: URL? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.root = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("InstagramLikeStudio", isDirectory: true)
        activeDirectory = self.root
        do {
            let pointer = self.root.appendingPathComponent("current-save.json")
            if FileManager.default.fileExists(atPath: pointer.path) {
                let selection = try JSONDecoder().decode(StorageSelection.self, from: Data(contentsOf: pointer))
                guard UUID(uuidString: selection.directory) != nil else { throw StudioError.invalid("The active save reference is invalid.") }
                let directory = self.root.appendingPathComponent("Saves", isDirectory: true).appendingPathComponent(selection.directory, isDirectory: true)
                let restored = try JSONDecoder().decode(StudioState.self, from: Data(contentsOf: directory.appendingPathComponent("studio.json")))
                activeDirectory = directory
                state = restored
                // A process may have stopped right after committing a new save.
                if defaults.string(forKey: "instagramlike.appliedSave") != selection.directory { applyHaptics(selection) }
                do { try removeSupersededSaves(in: directory) }
                catch { reportStorageError(error) }
            } else if let saved = try loadArchive(StudioState.self, name: "studio.json") {
                state = saved
            } else {
                // Seed a new installation only. Never repopulate an edited follow list.
                let owner = PublicProfile.owner.username
                for name in [owner] + DemoIdentity.handles {
                    state.preferences[name] = Self.demoPreferences(name)
                }
            }
            try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        } catch {
            markArchiveUnreadable("studio.json", error: error)
        }
    }

    private func removeSupersededSaves(in directory: URL) throws {
        // Keep the preceding store if any essential metadata in the new one is unreadable.
        guard try loadArchive(AccountArchive.self, name: "accounts.json") != nil,
              try loadArchive(SocialArchive.self, name: "social.json") != nil else { return }
        let parent = directory.deletingLastPathComponent()
        let entries = (try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? []
        for old in entries where old.lastPathComponent != directory.lastPathComponent && UUID(uuidString: old.lastPathComponent) != nil {
            try? FileManager.default.removeItem(at: old)
        }
    }

    func reportStorageError(_ error: Error) { errorMessage = error.localizedDescription }

    func markArchiveUnreadable(_ name: String, error: Error) {
        unreadableArchives.insert(name)
        reportStorageError(error)
    }

    func loadArchive<T: Decodable>(_ type: T.Type, name: String) throws -> T? {
        let file = activeDirectory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        do {
            return try JSONDecoder().decode(type, from: Data(contentsOf: file))
        } catch {
            markArchiveUnreadable(name, error: error)
            throw error
        }
    }

    @discardableResult func saveArchive<T: Encodable>(_ value: T, name: String) -> Bool {
        storageRevision = UUID()
        guard !unreadableArchives.contains(name) else { return false }
        do {
            try Self.writeArchive(value, to: activeDirectory.appendingPathComponent(name))
            return true
        } catch {
            reportStorageError(error)
            return false
        }
    }

    private static func writeArchive<T: Encodable>(_ value: T, to url: URL) throws {
        var options: Data.WritingOptions = .atomic
        #if os(iOS)
        options.insert(.completeFileProtectionUntilFirstUserAuthentication)
        #endif
        try JSONEncoder().encode(value).write(to: url, options: options)
    }

    private func applyHaptics(_ selection: StorageSelection) {
        defaults.set(selection.haptics, forKey: "instagramlike.haptics.enabled")
        defaults.set(selection.directory, forKey: "instagramlike.appliedSave")
    }

    func media(_ id: String) -> StudioMedia? { allMedia.first { $0.id == id } }
    func content(_ id: String) -> MediaContent {
        guard let item = media(id) else { return .placeholder("Media unavailable") }
        if item.imported {
            let url = mediaDirectory.appendingPathComponent(item.reference)
            return item.kind == "video" ? .localVideo(url) : .localImage(url)
        }
        return item.kind == "video" ? SampleMedia.reel(Int(item.reference) ?? 0) : .imageAsset(item.reference)
    }
    func mediaID(for content: MediaContent) -> String? {
        switch content {
        case .imageAsset(let name): return library.first { !$0.imported && $0.reference == name }?.id
        case .localImage(let url), .localVideo(let url):
            if let item = library.first(where: { $0.imported && $0.reference == url.lastPathComponent }) { return item.id }
            return url.lastPathComponent == "PreviewClip01.mp4" ? "clip0" : url.lastPathComponent == "PreviewClip02.mp4" ? "clip1" : nil
        case .placeholder: return nil
        }
    }
    private static func demoPreferences(_ username: String) -> AccountPreferences {
        let owner = PublicProfile.owner.username
        if username == owner { return AccountPreferences(following: DemoIdentity.handles) }
        guard DemoIdentity.handles.contains(username) else { return AccountPreferences() }
        return AccountPreferences(hasStory: [DemoIdentity.orbit.handle, DemoIdentity.melody.handle].contains(username), followers: [owner])
    }

    func showsProfileNote(_ username: String) -> Bool {
        state.preferences[username]?.display?.showProfileNote ?? true
    }
    func toggleProfileNote(_ username: String) {
        var updated = state
        var prefs = updated.preferences[username] ?? Self.demoPreferences(username)
        var display = prefs.display ?? ProfileDisplayOptions()
        display.showProfileNote = !showsProfileNote(username)
        prefs.display = display
        updated.preferences[username] = prefs
        if saveArchive(updated, name: "studio.json") { state = updated }
    }
    func preferences(_ username: String) -> AccountPreferences {
        guard state.enabled else { return Self.demoPreferences(username) }
        return state.preferences[username] ?? AccountPreferences(hasStory: [DemoIdentity.orbit.handle, DemoIdentity.melody.handle].contains(username))
    }
    // Older saves stored Close Friends relative to one active account. Attribute them
    // once; subsequent account switches only read each viewer's own relationships.
    func migrateRelationships(owner: String) {
        guard state.relationshipsMigrated != true else { return }
        for name in Array(state.preferences.keys) where name != owner {
            let legacy = state.preferences[name]!
            if legacy.isCloseFriend || legacy.addedMeToCloseFriends {
                var scoped = legacy.friendships ?? [:]
                if scoped[owner] == nil {
                    scoped[owner] = StudioFriendship(isCloseFriend: legacy.isCloseFriend, addedMeToCloseFriends: legacy.addedMeToCloseFriends)
                    state.preferences[name]?.friendships = scoped
                }
                var reverse = state.preferences[owner]?.friendships ?? [:]
                if reverse[name] == nil {
                    reverse[name] = StudioFriendship(isCloseFriend: legacy.addedMeToCloseFriends, addedMeToCloseFriends: legacy.isCloseFriend)
                    if state.preferences[owner] == nil { state.preferences[owner] = AccountPreferences() }
                    state.preferences[owner]?.friendships = reverse
                }
            }
        }
        state.relationshipsMigrated = true; persist()
    }
    func preferences(_ username: String, viewer: String) -> AccountPreferences {
        var value = preferences(username)
        value.isFollowing = username != viewer && follows(username, owner: viewer)
        value.followsMe = username != viewer && follows(viewer, owner: username)
        let friendship = value.friendships?[viewer] ?? StudioFriendship()
        value.isCloseFriend = friendship.isCloseFriend
        value.addedMeToCloseFriends = friendship.addedMeToCloseFriends
        return value
    }
    func homeStoryUsernames(owner: String, known: [String]) -> [String] {
        let candidates = [owner] + known + posts(at: "story").map(\.username)
        var seen = Set<String>()
        return candidates.filter { name in
            seen.insert(name).inserted && (name == owner || (follows(name, owner: owner) && storyEnabled(name)))
        }
    }
    func connectionHandles(username: String, selection: Int, viewer: String) -> [String] {
        guard canSeeProfileContent(username, as: viewer) else { return [] }
        let target = preferences(username)
        if selection == 0 { return target.followers }
        if selection == 1 { return target.following }
        if selection == 2 && username != viewer { return target.followers.filter { follows($0, owner: viewer) } }
        return []
    }
    func storyEnabled(_ username: String) -> Bool {
        guard canSeeProfileContent(username, as: viewer) else { return false }
        let prefs = preferences(username)
        if prefs.storyCustomized == true && !prefs.hasStory { return false }
        if !mediaIDs(for: username, location: "story").isEmpty { return true }
        guard state.samplesMigrated != true, prefs.hasStory,
              !publishedPosts.contains(where: { $0.username == username && $0.placements.contains("story") }) else { return false }
        return !prefs.closeStory || canViewCloseFriends(of: username, as: viewer)
    }
    func mergeConnections(_ handles: [String], following: Bool, owner: String, accounts: AccountStore) {
        let names = Array(Set(handles.filter { AccountStore.isPublicHandle($0) && $0 != owner })).sorted()
        var mine = preferences(owner)
        var list = following ? mine.following : mine.followers
        var seen = Set(list)
        var archive = accounts.archive()
        let existing = Set(archive.profiles.map(\.username) + Array(archive.directory.keys) + Array(archive.overrides.keys))
        for name in names {
            if seen.insert(name).inserted { list.append(name) }
            if !existing.contains(name) { archive.directory[name] = PublicProfile(username: name, name: name, source: "Instagram data download") }
            var other = preferences(name)
            if following { if !other.followers.contains(owner) { other.followers.append(owner) } }
            else { if !other.following.contains(owner) { other.following.append(owner) } }
            state.preferences[name] = other
        }
        if following { mine.following = list } else { mine.followers = list }
        state.preferences[owner] = mine
        accounts.restore(archive); persist()
    }
    @discardableResult func setPreferences(_ draft: AccountPreferences, for username: String, owner: String? = nil) -> Bool {
        let previousState = state
        let previous = preferences(username)
        var value = draft
        // Nested editors may have updated other viewer relationships since opening.
        value.friendships = previous.friendships
        value.savedPostIDs = previous.savedPostIDs
        value.recentSearches = previous.recentSearches
        if let owner, owner != username {
            value.followers.removeAll { $0 == owner }; if value.isFollowing { value.followers.append(owner) }
            value.following.removeAll { $0 == owner }; if value.followsMe { value.following.append(owner) }
            var scoped = value.friendships ?? [:]
            scoped[owner] = StudioFriendship(isCloseFriend: value.isCloseFriend, addedMeToCloseFriends: value.addedMeToCloseFriends)
            value.friendships = scoped
            var mine = preferences(owner)
            var reverse = mine.friendships ?? [:]
            reverse[username] = StudioFriendship(isCloseFriend: value.addedMeToCloseFriends, addedMeToCloseFriends: value.isCloseFriend)
            mine.friendships = reverse
            if value.isFollowing { if !mine.following.contains(username) { mine.following.append(username) } }
            else { mine.following.removeAll { $0 == username } }
            if value.followsMe { if !mine.followers.contains(username) { mine.followers.append(username) } }
            else { mine.followers.removeAll { $0 == username } }
            state.preferences[owner] = mine
        }
        var seen = Set<String>()
        value.followers = value.followers.filter { $0 != username && seen.insert($0).inserted }
        seen = []; value.following = value.following.filter { $0 != username && seen.insert($0).inserted }
        state.preferences[username] = value
        if previous.requiresApproval == true || value.requiresApproval == true {
            let approved = Set(value.followers)
            state.activity?.removeAll {
                $0.pendingRequest == true && $0.recipient == username &&
                    (value.requiresApproval != true || approved.contains($0.username))
            }
        }
        // Keep both ends of every edited edge consistent, without touching any
        // unrelated account's list or copying the currently selected account.
        for name in Set(previous.followers + value.followers) {
            var other = preferences(name)
            if value.followers.contains(name) { if !other.following.contains(username) { other.following.append(username) } }
            else { other.following.removeAll { $0 == username } }
            state.preferences[name] = other
        }
        for name in Set(previous.following + value.following) {
            var other = preferences(name)
            if value.following.contains(name) { if !other.followers.contains(username) { other.followers.append(username) } }
            else { other.followers.removeAll { $0 == username } }
            state.preferences[name] = other
        }
        guard persist() else { state = previousState; return false }
        return true
    }
    func follows(_ username: String, owner: String) -> Bool {
        username == owner || preferences(owner).following.contains(username) || preferences(username).followers.contains(owner)
    }
    func mutualFollowers(of username: String, viewer: String, known: [String]) -> [String] {
        let candidates = preferences(viewer).following + known.sorted()
        let followers = Set(preferences(username).followers)
        var seen = Set<String>()
        return candidates.filter { name in
            name != viewer && name != username && seen.insert(name).inserted && follows(name, owner: viewer)
                && (followers.contains(name) || preferences(name).following.contains(username))
        }
    }
    func profileBubbles(_ username: String, includeDefaults: Bool = false) -> [StudioProfileBubble] {
        if let values = preferences(username).profileBubbles { return values }
        guard includeDefaults else { return [] }
        return [StudioProfileBubble(title: "@" + username, kind: "username", target: username),
            StudioProfileBubble(title: "The Blackest Day", kind: "music"), StudioProfileBubble(title: "Home")].enumerated().map { index, value in
                var value = value
                value.id = UUID(uuidString: String(format: "00000000-0000-0000-0001-%012d", index + 1))!
                return value
            }
    }
    func showsFollowAction(_ username: String, owner: String) -> Bool {
        username != owner && !follows(username, owner: owner)
    }
    func followButtonTitle(_ username: String, owner: String) -> String {
        if requested(username, by: owner) { return "Requested" }
        return follows(username, owner: owner) ? "Following" : follows(owner, owner: username) ? "Follow Back" : "Follow"
    }
    func isCloseFriend(_ username: String, owner: String) -> Bool { preferences(username).friendships?[owner]?.isCloseFriend ?? false }
    func canSeeProfileContent(_ username: String, as owner: String) -> Bool {
        !state.enabled || username == owner || preferences(username).requiresApproval != true ||
            follows(username, owner: owner)
    }

    func requested(_ username: String, by owner: String) -> Bool {
        state.activity?.contains {
            $0.pendingRequest == true && $0.username == owner && $0.recipient == username
        } == true
    }

    func toggleFollowing(_ username: String, owner: String) {
        setFollowing(!follows(username, owner: owner) && !requested(username, by: owner), username: username, owner: owner)
    }

    func setFollowing(_ following: Bool, username: String, owner: String) {
        guard username != owner, AccountStore.isPublicHandle(username),
              AccountStore.isPublicHandle(owner) else { return }
        if following && (follows(username, owner: owner) || requested(username, by: owner)) { return }
        var updated = state
        updated.activity?.removeAll {
            $0.automatic == true && $0.type == "follow" && $0.username == owner && $0.recipient == username
        }
        let needsApproval = following && preferences(username).requiresApproval == true
        if !needsApproval { applyFollow(following, from: owner, to: username, in: &updated) }
        if following && isLocalAccount(username) {
            record(StudioActivity(username: owner, type: "follow", recipient: username, seen: false,
                                  automatic: true, pendingRequest: needsApproval), in: &updated)
        }
        if saveArchive(updated, name: "studio.json") { state = updated }
    }

    private func applyFollow(_ active: Bool, from owner: String, to username: String, in updated: inout StudioState) {
        var target = preferences(username)
        var mine = preferences(owner)
        target.followers.removeAll { $0 == owner }
        mine.following.removeAll { $0 == username }
        if active {
            target.followers.append(owner)
            mine.following.append(username)
        }
        updated.preferences[username] = target
        updated.preferences[owner] = mine
    }

    func resolveRequest(_ id: UUID, accept: Bool) {
        guard let item = state.activity?.first(where: { $0.id == id && $0.pendingRequest == true }),
              item.recipient == viewer, item.username != viewer else { return }
        var updated = state
        updated.activity?.removeAll { $0.id == id }
        if accept {
            applyFollow(true, from: item.username, to: viewer, in: &updated)
            record(StudioActivity(username: item.username, type: "follow", recipient: viewer,
                                  seen: true, automatic: true), in: &updated)
        }
        if saveArchive(updated, name: "studio.json") { state = updated }
    }

    private func record(_ item: StudioActivity, in updated: inout StudioState) {
        var items = updated.activity ?? []
        items.insert(item, at: 0)
        updated.activity = items
    }

    func notify(_ recipient: String, from user: String, type: String, postID: Int, detail: String) {
        guard isLocalAccount(recipient), recipient != user, AccountStore.isPublicHandle(user) else { return }
        saveActivity(StudioActivity(username: user, type: type, postID: postID, detail: detail, automatic: true), for: recipient)
    }
    @discardableResult func save(_ post: StudioPost) -> Bool {
        let previousState = state
        var post = post
        if let thoughts = post.repostThoughts {
            let remaining = thoughts.filter { post.repostedBy?.contains($0.key) == true }
            post.repostThoughts = remaining.isEmpty ? nil : remaining
        }
        if let index = state.posts.firstIndex(where: { $0.id == post.id }) {
            let previous = state.posts[index]
            if previous.username != post.username || !post.placements.contains("profile") {
                removeFromGrid(previous)
            }
            state.posts[index] = post
        } else {
            if post.publishedAt == nil { post.publishedAt = .now }
            state.posts.insert(post, at: 0)
        }
        guard persist() else { state = previousState; return false }
        return true
    }
    private func removeFromGrid(_ post: StudioPost) {
        guard var display = state.preferences[post.username]?.display else { return }
        display.gridOrder?.removeAll { $0 == post.id }
        display.pins?.removeAll { $0 == post.id }
        state.preferences[post.username]?.display = display
    }
    func removePost(_ id: Int) {
        guard state.posts.contains(where: { $0.id == id }) else { return }
        commitRemoval([id], previous: state)
    }
    private func commitRemoval(_ ids: Set<Int>, previous: StudioState) {
        for post in state.posts where ids.contains(post.id) { removeFromGrid(post) }
        state.posts.removeAll { ids.contains($0.id) }
        state.activity?.removeAll { $0.automatic == true && $0.postID.map(ids.contains) == true }
        pruneBookmarks()
        guard persist() else { state = previous; return }
        if !ids.isEmpty { removedPostIDs.send(ids) }
    }
    func showSamples(_ value: Bool) { state.showSamples = value; persist() }
    func nextPostID() -> Int {
        // Drafts and deleted posts can still have links in chats or older saves.
        // Avoid numbering by the current list, and keep IDs exact in JSON readers.
        var id: Int
        repeat { id = Int.random(in: 1_000_000...9_007_199_254_740_991) }
        while state.posts.contains(where: { $0.id == id })
        return id
    }
    private var publishedPosts: [StudioPost] {
        state.enabled ? state.posts.filter { state.showSamples || $0.isSample != true }
            : Self.samplePosts().map { sampleReactions[$0.id] ?? $0 }
    }
    func canViewCloseFriends(of author: String, as username: String) -> Bool {
        username == author || isCloseFriend(username, owner: author)
    }
    private func canView(_ post: StudioPost, as username: String) -> Bool {
        canSeeProfileContent(post.username, as: username) &&
            (post.closeFriendsOnly != true || canViewCloseFriends(of: post.username, as: username))
    }
    var visiblePosts: [StudioPost] {
        publishedPosts.filter { canView($0, as: viewer) }
    }
    func visiblePost(_ id: Int) -> StudioPost? {
        guard let value = post(id), !state.enabled || state.showSamples || value.isSample != true,
              canView(value, as: viewer) else { return nil }
        return value
    }
    func localCounts(_ username: String, draft: AccountPreferences? = nil) -> ProfileTotals {
        let prefs = draft ?? preferences(username)
        let posts = publishedPosts.lazy.filter {
            $0.username == username && !$0.placements.isDisjoint(with: ["home", "reels", "profile", "explore"])
        }.count
        return ProfileTotals(posts: posts, followers: prefs.followers.count, following: prefs.following.count)
    }

    func counts(_ profile: PublicProfile) -> ProfileTotals {
        profile.countDraft.totals(local: localCounts(profile.username))
    }

    func followerNumber(_ username: String, accounts: AccountStore) -> String {
        guard let profile = accounts.profile(for: username) else { return String(localCounts(username).followers) }
        return String(counts(profile).followers)
    }

    func posts(at location: String, username: String? = nil) -> [StudioPost] {
        let posts = visiblePosts.filter { $0.placements.contains(location) && (username == nil || $0.username == username) }
        switch location {
        case "home", "profile", "reels": return GalleryOrder.newestFirst(posts, by: \.publishedAt)
        default: return posts
        }
    }
    // Preserve the exact grid order while continuing to reflect edits and deletions.
    func galleryPosts(in ids: [Int]) -> [StudioPost] {
        GalleryOrder.resolve(ids, from: visiblePosts)
    }
    func setSearchHistory(_ entries: [String], owner: String) {
        guard state.enabled else { return }
        var prefs = preferences(owner)
        prefs.recentSearches = Array(entries.prefix(40))
        state.preferences[owner] = prefs
        persist()
    }

    static func arranged(_ posts: [StudioPost], display: ProfileDisplayOptions?, reels: Bool) -> [StudioPost] {
        GalleryOrder.applyingLayout(to: posts, pins: display?.pins ?? [], order: reels ? [] : (display?.gridOrder ?? []))
    }

    func profilePosts(_ username: String, section: Int) -> [StudioPost] {
        guard canSeeProfileContent(username, as: viewer) else { return [] }
        switch section {
        case 1:
            let reels = visiblePosts.filter { $0.username == username && $0.type == "reel" &&
                !$0.placements.isDisjoint(with: ["profile", "reels"]) }
            return Self.arranged(GalleryOrder.newestFirst(reels, by: \.publishedAt), display: preferences(username).display, reels: true)
        case 2:
            let matches = visiblePosts.filter { $0.repostedBy?.contains(username) == true &&
                !$0.placements.isDisjoint(with: ["home", "reels", "explore", "profile"]) }
            return GalleryOrder.newestFirst(matches, by: \.publishedAt)
        case 3:
            let matches = visiblePosts.filter { post in
                guard let tags = post.tags, !post.placements.isDisjoint(with: ["home", "reels", "explore", "profile"]) else { return false }
                return PreviewMentions.matches(in: tags).contains { $0.username == username }
            }
            return GalleryOrder.newestFirst(matches, by: \.publishedAt)
        default: return Self.arranged(posts(at: "profile", username: username), display: preferences(username).display, reels: false)
        }
    }
    private func bookmarks(_ owner: String) -> [Int] {
        state.enabled ? (state.preferences[owner]?.savedPostIDs ?? []) : (sampleBookmarks[owner] ?? [])
    }
    func isSaved(_ id: Int, by owner: String) -> Bool { bookmarks(owner).contains(id) }
    func savedPosts(for owner: String) -> [StudioPost] {
        let ids = bookmarks(owner)
        guard !ids.isEmpty else { return [] }
        let available = Dictionary(uniqueKeysWithValues: publishedPosts.filter { canView($0, as: owner) }.map { ($0.id, $0) })
        return ids.compactMap { available[$0] }
    }
    func toggleSaved(_ id: Int, by owner: String) {
        guard post(id) != nil else { return }
        var ids = bookmarks(owner)
        if ids.contains(id) { ids.removeAll { $0 == id } } else { ids.insert(id, at: 0) }
        guard state.enabled else { sampleBookmarks[owner] = ids; return }
        var updated = state
        var prefs = preferences(owner)
        prefs.savedPostIDs = ids.isEmpty ? nil : ids
        updated.preferences[owner] = prefs
        if saveArchive(updated, name: "studio.json") { state = updated }
    }
    private func pruneBookmarks() {
        let valid = Set(state.posts.map(\.id))
        for owner in Array(state.preferences.keys) {
            guard let ids = state.preferences[owner]?.savedPostIDs else { continue }
            let remaining = ids.filter(valid.contains)
            state.preferences[owner]?.savedPostIDs = remaining.isEmpty ? nil : remaining
        }
    }
    enum Engagement { case like, repost }
    func setEngagement(_ kind: Engagement, active: Bool, postID: Int, by owner: String) {
        guard var value = post(postID), AccountStore.isPublicHandle(owner) else { return }
        let namesPath: WritableKeyPath<StudioPost, [String]?> = kind == .like ? \.likedBy : \.repostedBy
        let countPath: WritableKeyPath<StudioPost, Int> = kind == .like ? \.likes : \.reposts
        var names = value[keyPath: namesPath] ?? []
        guard active != names.contains(owner) else { return }
        if active {
            guard (value.likedBy?.count ?? 0) + (value.repostedBy?.count ?? 0) < 2000 else { return }
            names.append(owner)
        } else { names.removeAll { $0 == owner } }
        let current = value[keyPath: countPath]
        value[keyPath: namesPath] = names.isEmpty ? nil : names
        value[keyPath: countPath] = max(names.count, active ? min(current, Int.max - 1) + 1 : current - 1)
        if kind == .repost && !active { value.repostThoughts?[owner] = nil }
        _ = commitInteraction(value, likeBy: kind == .like ? owner : nil)
    }
    func saveThought(_ text: String, postID: Int, by owner: String) -> Bool {
        guard var post = post(postID), post.repostedBy?.contains(owner) == true else { return false }
        var thoughts = post.repostThoughts ?? [:]
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        thoughts[owner] = clean.isEmpty ? nil : String(clean.prefix(InboxNote.limit))
        post.repostThoughts = thoughts.isEmpty ? nil : thoughts
        return commitInteraction(post)
    }
    private func commitInteraction(_ value: StudioPost, likeBy: String? = nil) -> Bool {
        guard state.enabled else { sampleReactions[value.id] = value; return true }
        guard let index = state.posts.firstIndex(where: { $0.id == value.id }) else { return false }
        var updated = state
        updated.posts[index] = value
        if let user = likeBy, user != value.username, isLocalAccount(value.username) {
            updated.activity?.removeAll {
                $0.automatic == true && $0.type == "like" && $0.postID == value.id && $0.username == user
            }
            if value.likedBy?.contains(user) == true {
                record(StudioActivity(username: user, type: "like", postID: value.id,
                                      recipient: value.username, seen: false, automatic: true), in: &updated)
            }
        }
        guard saveArchive(updated, name: "studio.json") else { return false }
        state = updated
        return true
    }
    func demo(_ post: StudioPost) -> DemoPost {
        DemoPost(id: post.id, username: post.username, location: "Original audio · \(post.username)", caption: post.caption + ((post.tags ?? "").isEmpty ? "" : "\n\n" + (post.tags ?? "")),
            likes: post.likes, media: content(post.mediaIDs.first ?? "photo1"), pageCount: max(1, post.mediaIDs.count),
            aspectRatio: CGFloat(post.aspectRatio), reposts: post.reposts, shares: post.shares, saves: post.saves, commentCount: post.comments, views: post.views ?? 0, closeFriendsOnly: post.closeFriendsOnly ?? false)
    }
    func post(_ id: Int) -> StudioPost? {
        if !state.enabled { return sampleReactions[id] ?? Self.samplePosts().first { $0.id == id } }
        return state.posts.first { $0.id == id }
    }
    func mediaIDs(for username: String, location: String) -> [String] { posts(at: location, username: username).flatMap(\.mediaIDs) }
    // Keep the demo strip available to the editor without placing it on
    // a real profile. Authored highlights stay visible unless explicitly hidden.
    func showsHighlights(_ username: String) -> Bool {
        guard canSeeProfileContent(username, as: viewer) else { return false }
        let prefs = preferences(username)
        if let visible = prefs.display?.showHighlights { return visible }
        return !usesSampleHighlights(username, prefs: prefs)
    }

    private func usesSampleHighlights(_ username: String, prefs: AccountPreferences) -> Bool {
        state.showSamples && username == PublicProfile.owner.username &&
            prefs.highlightsCustomized != true && prefs.highlights.isEmpty &&
            !publishedPosts.contains { $0.username == username && $0.placements.contains("highlight") }
    }

    func highlights(_ username: String) -> [StudioHighlight] {
        guard canSeeProfileContent(username, as: viewer) else { return [] }
        let prefs = preferences(username)
        if !usesSampleHighlights(username, prefs: prefs) {
            let fromPosts = posts(at: "highlight", username: username).map { StudioHighlight(title: $0.highlightTitle, mediaIDs: $0.mediaIDs) }
            return prefs.highlights + fromPosts
        }
        return ["Moments", "Highlights", "Studio", "Favorites", "♪"].enumerated().map { StudioHighlight(id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", $0.offset + 1))!, title: $0.element, mediaIDs: ["photo\(($0.offset + 2) % 7 + 1)"]) }
    }
    func rename(_ old: String, to new: String) {
        guard old != new else { return }
        for i in state.posts.indices {
            if state.posts[i].username == old { state.posts[i].username = new }
            state.posts[i].likedBy = state.posts[i].likedBy?.map { $0 == old ? new : $0 }
            state.posts[i].repostedBy = state.posts[i].repostedBy?.map { $0 == old ? new : $0 }
            if let thought = state.posts[i].repostThoughts?.removeValue(forKey: old) {
                state.posts[i].repostThoughts?[new] = thought
            }
        }
        state.activity = state.activity?.map { entry in
            var item = entry
            if item.username == old { item.username = new }
            if item.recipient == old { item.recipient = new }
            return item
        }
        if let prefs = state.preferences.removeValue(forKey: old) { state.preferences[new] = prefs }
        for key in Array(state.preferences.keys) {
            if let friendship = state.preferences[key]?.friendships?.removeValue(forKey: old) { state.preferences[key]?.friendships?[new] = friendship }
            state.preferences[key]?.followers = state.preferences[key]!.followers.map { $0 == old ? new : $0 }
            state.preferences[key]?.following = state.preferences[key]!.following.map { $0 == old ? new : $0 }
            state.preferences[key]?.profileBubbles = state.preferences[key]?.profileBubbles?.map { bubble in
                var bubble = bubble
                if bubble.kind == "username" && AccountStore.normalized(bubble.target) == old {
                    bubble.target = new
                    if bubble.title == "@" + old { bubble.title = "@" + new }
                }
                return bubble
            }
        }; persist()
    }
    func setCustomization(_ enabled: Bool) { state.customizationEnabled = enabled; persist() }
    func renameMedia(_ id: String, title: String) { var values = state.mediaTitles ?? [:]; values[id] = title; state.mediaTitles = values; persist() }
    func hideMedia(_ id: String) {
        let previous = state
        var ids = state.hiddenMediaIDs ?? []; if !ids.contains(id) { ids.append(id) }; state.hiddenMediaIDs = ids
        var removed = Set<Int>()
        for index in state.posts.indices where state.posts[index].mediaIDs.contains(id) {
            state.posts[index].mediaIDs.removeAll { $0 == id }
            if state.posts[index].mediaIDs.isEmpty { removed.insert(state.posts[index].id) }
        }
        for key in Array(state.preferences.keys) {
            state.preferences[key]?.highlights = (state.preferences[key]?.highlights ?? []).compactMap { highlight in
                var highlight = highlight; highlight.mediaIDs.removeAll { $0 == id }; return highlight.mediaIDs.isEmpty ? nil : highlight
            }
        }
        commitRemoval(removed, previous: previous)
    }
    func restoreLibraryItem(_ id: String) { state.hiddenMediaIDs?.removeAll { $0 == id }; persist() }
    func migrateActivity(owner: String, profiles: [PublicProfile]) {
        guard state.activity?.contains(where: { $0.recipient == nil }) == true else { return }
        var updated = state
        updated.scopeActivity(owner: owner, profiles: profiles, legacySeen: defaults.bool(forKey: "instagramlike.activity.seen"))
        if saveArchive(updated, name: "studio.json") { state = updated }
    }

    func activities(for owner: String) -> [StudioActivity] {
        guard state.enabled else { return [] }
        return (state.activity ?? []).filter { $0.recipient == owner }.sorted { $0.date > $1.date }
    }
    func unreadActivityCount(for owner: String) -> Int {
        guard state.enabled else { return 0 }
        return (state.activity ?? []).lazy.filter { $0.recipient == owner && $0.seen != true }.count
    }
    func markActivityRead(for owner: String) {
        guard unreadActivityCount(for: owner) > 0, var items = state.activity else { return }
        for index in items.indices where items[index].recipient == owner { items[index].seen = true }
        commitActivity(items)
    }
    func saveActivity(_ value: StudioActivity, for owner: String) {
        guard state.enabled else { return }
        var items = state.activity ?? []
        var item = value
        item.recipient = owner
        item.seen = false
        if let index = items.firstIndex(where: { $0.id == value.id }) {
            guard items[index].recipient == owner else { return }
            items[index] = item
        } else { items.insert(item, at: 0) }
        commitActivity(items)
    }
    func deleteActivity(_ ids: Set<UUID>, for owner: String) {
        guard state.enabled, var items = state.activity else { return }
        items.removeAll { ids.contains($0.id) && $0.recipient == owner }
        commitActivity(items)
    }
    private func commitActivity(_ items: [StudioActivity]) {
        var updated = state
        updated.activity = items
        if saveArchive(updated, name: "studio.json") { state = updated }
    }
    static func samplePosts() -> [StudioPost] {
        func sample(_ id: Int, _ user: String, _ media: [String], _ places: Set<String>, _ caption: String) -> StudioPost {
            StudioPost(id: id, username: user, caption: caption, mediaIDs: media, placements: places,
                likes: id == 1 ? 1248 : id == 2 ? 386 : id == 3 ? 752 : 0, comments: 6, reposts: 7, shares: 14,
                aspectRatio: places.contains("reels") ? 0.5625 : 0.8, views: 1200,
                contentType: media.first?.hasPrefix("clip") == true ? "reel" : "post", isSample: true)
        }
        var result = [sample(1, "_.wp1", ["photo1", "photo2", "photo3"], ["home", "profile"], DemoContent.posts[0].caption),
            sample(2, DemoIdentity.prism.handle, ["clip0"], ["home"], "Slow mornings, new perspectives."),
            sample(3, DemoIdentity.pixel.handle, ["photo4", "photo5", "photo6", "photo7"], ["home"], "Something new is taking shape.")]
        for (index, user) in [DemoIdentity.lens.handle, "_.wp1", DemoIdentity.orbit.handle, DemoIdentity.melody.handle].enumerated() {
            result.append(sample(10_000 + index, user, ["clip\(index % 2)"], ["reels"], "A small moment, a new perspective…"))
        }
        let media = StudioMedia.samples.map(\.id)
        for index in 0..<30 { result.append(sample(20_000 + index, ["_.wp1", DemoIdentity.orbit.handle, DemoIdentity.melody.handle][index % 3], [media[(index * 5) % 9]], ["explore"], "Creative moment \(index + 1)")) }
        for index in 0..<11 { result.append(sample(30_000 + index, "_.wp1", [media[(index * 5) % 9]], ["profile"], "Sample post \(index + 1)")) }
        for (index, user) in [DemoIdentity.orbit.handle, DemoIdentity.melody.handle].enumerated() {
            for page in 0..<5 { result.append(sample(40_000 + index * 10 + page, user, [media[(page * 5 + index) % 9]], ["story"], "Story \(page + 1)")) }
        }
        return result
    }
    func migrateSamples() {
        guard state.samplesMigrated != true else { return }
        if state.showSamples {
            let ids = Set(state.posts.map(\.id))
            state.posts += Self.samplePosts().filter { !ids.contains($0.id) }
        }
        state.samplesMigrated = true; persist()
    }
    func resetFeed() -> Bool {
        // Reset is explicit and confined to posts, their comments, and activity; accounts and chats remain.
        var updated = state
        for key in Array(updated.preferences.keys) {
            updated.preferences[key]?.savedPostIDs = nil
            updated.preferences[key]?.display?.gridOrder = nil
            updated.preferences[key]?.display?.pins = nil
        }
        let hidden = Set(state.hiddenMediaIDs ?? [])
        updated.posts = Self.samplePosts().compactMap { post in
            var post = post
            post.mediaIDs.removeAll { hidden.contains($0) }
            return post.mediaIDs.isEmpty ? nil : post
        }
        updated.showSamples = true
        updated.samplesMigrated = true
        updated.activity = state.activity?.filter { $0.pendingRequest == true }
        guard saveArchive(updated, name: "studio.json") else { return false }
        state = updated
        sampleReactions = [:]
        sampleBookmarks = [:]
        return true
    }
    func editablePosts(location: String? = nil, username: String? = nil) -> [StudioPost] {
        let matches = state.posts.filter { post in
            (location.map { post.placements.contains($0) } ?? true) && (username == nil || post.username == username)
        }
        return GalleryOrder.newestFirst(matches, by: \.publishedAt)
    }
    func importMedia(data: Data, type: UTType, title: String) async throws -> StudioMedia {
        guard state.media.count < 1_000 else { throw StudioError.invalid("The media library has reached its 1,000 item limit.") }
        guard !data.isEmpty, data.count <= Self.maxFileBytes else { throw StudioError.invalid("Choose a file smaller than 40 MB.") }
        let video = type.conforms(to: .movie)
        guard video || type.conforms(to: .image) else { throw StudioError.invalid("This file is not an image or video.") }
        let ext = type.preferredFilenameExtension ?? (video ? "mp4" : "jpg")
        let id = UUID().uuidString; let filename = id + "." + ext
        guard Self.safeFilename(filename) else { throw StudioError.invalid("This file extension is not supported.") }
        let directory = mediaDirectory
        let url = directory.appendingPathComponent(filename)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var item = StudioMedia(id: id, title: title, kind: video ? "video" : "image", reference: filename, imported: true)
        do {
            if video {
                let asset = AVURLAsset(url: url)
                let duration = try await asset.load(.duration)
                guard duration.seconds.isFinite, duration.seconds > 0 else { throw StudioError.invalid("Unable to read this video.") }
                let generator = AVAssetImageGenerator(asset: asset); generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 600, height: 900)
                let result = try await generator.image(at: .zero)
                if let poster = UIImage(cgImage: result.image).jpegData(compressionQuality: 0.8) {
                    item.poster = id + "-poster.jpg"; try poster.write(to: directory.appendingPathComponent(item.poster!), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                }
            } else if UIImage(data: data) == nil { throw StudioError.invalid("Unable to read this image.") }
        } catch { try? FileManager.default.removeItem(at: url); throw error }
        var updated = state
        updated.media.append(item)
        guard directory == mediaDirectory, !Task.isCancelled, updated.media.count <= 1_000,
              saveArchive(updated, name: "studio.json") else {
            try? FileManager.default.removeItem(at: url)
            if let poster = item.poster { try? FileManager.default.removeItem(at: directory.appendingPathComponent(poster)) }
            try Task.checkCancellation()
            if directory != mediaDirectory { throw StudioError.invalid("The active save changed. Import this media again.") }
            throw StudioError.invalid(errorMessage ?? "Unable to save media to the library.")
        }
        state = updated
        return item
    }
    func posterURL(for url: URL) -> URL? {
        guard let item = state.media.first(where: { $0.reference == url.lastPathComponent }), let poster = item.poster else { return nil }
        return mediaDirectory.appendingPathComponent(poster)
    }
    static func safeFilename(_ value: String) -> Bool {
        value.range(of: #"^[A-Za-z0-9-]+\.(jpg|jpeg|png|heic|heif|gif|webp|mp4|mov|m4v)$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
    @discardableResult func persist() -> Bool {
        saveArchive(state, name: "studio.json")
    }

    static func validate(_ backup: StudioBackup, fileSizes: [String: Int]? = nil) throws {
        let sizes = fileSizes ?? backup.files.mapValues(\.count)
        guard (1...2).contains(backup.version), !backup.accounts.profiles.isEmpty,
              backup.studio.posts.count <= 10_000, backup.studio.media.count <= 1_000,
              Set(backup.studio.posts.map(\.id)).count == backup.studio.posts.count,
              Set(backup.studio.media.map(\.id)).count == backup.studio.media.count,
              backup.studio.posts.allSatisfy({ $0.id > 0 && ($0.views ?? 0) >= 0 && ($0.insightViewers ?? 0) >= 0 && ($0.insightFollows ?? 0) >= 0 && ["reel", "post"].contains($0.type) && $0.aspectRatio.isFinite && (0.3...2).contains($0.aspectRatio) && $0.likes >= 0 && $0.comments >= 0 && $0.reposts >= 0 && $0.shares >= 0 && $0.saves >= 0 }),
              backup.accounts.profiles.contains(where: { $0.username == backup.accounts.selected }),
              (backup.accounts.privateProfiles ?? []).isSubset(of: Set(backup.accounts.profiles.map(\.username))) else { throw StudioError.invalid("The save is invalid or uses a newer version.") }
        guard (backup.studio.activity ?? []).allSatisfy({ item in
            StudioActivity.types.contains(item.type) && AccountStore.isPublicHandle(item.username) && (item.recipient.map(AccountStore.isPublicHandle) ?? true)
        }),
              Set((backup.studio.activity ?? []).map(\.id)).count == (backup.studio.activity ?? []).count else { throw StudioError.invalid("Invalid activity data.") }
        let postIDs = Set(backup.studio.posts.map(\.id))
        guard backup.studio.preferences.values.allSatisfy({ prefs in
            let ids = prefs.savedPostIDs ?? []
            return Set(ids).count == ids.count && ids.allSatisfy(postIDs.contains)
        }) else { throw StudioError.invalid("Invalid saved post references.") }
        guard backup.studio.posts.allSatisfy({ post in
            let handles = (post.likedBy ?? []) + (post.repostedBy ?? [])
            return handles.count <= 2_000 && handles.allSatisfy(AccountStore.isPublicHandle)
                && (post.repostThoughts?.allSatisfy { post.repostedBy?.contains($0.key) == true && $0.value.count <= InboxNote.limit } ?? true)
                && (post.dateStyle == nil || ["relative", "date", "custom"].contains(post.dateStyle!))
                && (post.publishedAt?.timeIntervalSince1970.isFinite ?? true)
        }), backup.studio.preferences.values.allSatisfy({ prefs in
            let bubbles = prefs.profileBubbles ?? []
            return (prefs.friendships?.keys.allSatisfy(AccountStore.isPublicHandle) ?? true) && (prefs.dashboard?.isValid ?? true) && Set(bubbles.map(\.id)).count == bubbles.count && bubbles.allSatisfy { StudioProfileBubble.kinds.contains($0.kind) }
        }) else { throw StudioError.invalid("Invalid post people, publication date, profile bubbles, or dashboard statistics.") }
        guard (backup.social.inbox ?? [:]).keys.allSatisfy({ $0.range(of: #"^[a-z0-9._]{1,30}$"#, options: .regularExpression) != nil }) else { throw StudioError.invalid("Invalid inbox account.") }
        let handles = backup.accounts.profiles.map(\.username) + Array(backup.accounts.overrides.keys) + Array(backup.accounts.directory.keys)
        guard handles.allSatisfy({ $0.range(of: #"^[a-z0-9._]{1,30}$"#, options: .regularExpression) != nil }) else { throw StudioError.invalid("The save contains an invalid username.") }
        let allMediaIDs = StudioMedia.samples.map(\.id) + backup.studio.media.map(\.id)
        let IDs = Set(allMediaIDs)
        let names = Set(backup.studio.media.flatMap { [$0.reference, $0.poster].compactMap { $0 } })
        guard IDs.count == allMediaIDs.count, Set(sizes.keys) == names,
              Set(backup.accounts.profiles.map(\.username)).count == backup.accounts.profiles.count,
              backup.accounts.directory.allSatisfy({ $0.key == $0.value.username }),
              backup.accounts.overrides.allSatisfy({ $0.key == $0.value.username }) else { throw StudioError.invalid("The save contains duplicate keys or unreferenced files.") }
        for profile in backup.accounts.profiles + Array(backup.accounts.directory.values) + Array(backup.accounts.overrides.values) {
            if let avatar = profile.localAvatar, avatar.hasPrefix("studio:"), !IDs.contains(String(avatar.dropFirst(7))) { throw StudioError.invalid("A profile picture is missing.") }
        }
        guard backup.studio.posts.allSatisfy({ !$0.mediaIDs.isEmpty && $0.mediaIDs.allSatisfy(IDs.contains) && $0.placements.isSubset(of: Set(StudioPost.locations)) }),
              backup.studio.preferences.values.allSatisfy({ $0.highlights.allSatisfy { $0.mediaIDs.allSatisfy(IDs.contains) } }) else { throw StudioError.invalid("The save contains invalid media references.") }
        guard (backup.studio.hiddenMediaIDs ?? []).allSatisfy(IDs.contains),
              (backup.studio.mediaTitles ?? [:]).keys.allSatisfy(IDs.contains) else { throw StudioError.invalid("Invalid media library entries.") }
        for list in backup.social.comments.values {
            guard Set(list.map(\.id)).count == list.count, list.allSatisfy({ comment in
                comment.likes >= 0 && AccountStore.isPublicHandle(comment.username) &&
                    (comment.likedBy ?? []).allSatisfy { AccountStore.isPublicHandle($0) }
            }) else { throw StudioError.invalid("Invalid comments.") }
        }
        var total = 0
        for (name, size) in sizes {
            total += size
            guard safeFilename(name), size >= 0, size <= maxFileBytes, total <= StreamingSave.maximumMediaBytes else { throw StudioError.invalid("Backup media files are invalid or too large.") }
        }
        for item in backup.studio.media {
            guard item.imported, ["image", "video"].contains(item.kind), safeFilename(item.reference), sizes[item.reference] != nil,
                  item.poster == nil || (safeFilename(item.poster!) && sizes[item.poster!] != nil) else { throw StudioError.invalid("Media is missing from this save.") }
        }
        var inboxes = backup.social.inboxes ?? [:]
        guard inboxes.keys.allSatisfy(AccountStore.isPublicHandle) else { throw StudioError.invalid("Invalid inbox owner.") }
        if backup.social.inboxes == nil {
            inboxes[backup.accounts.selected] = SavedInbox(conversations: backup.social.conversations,
                incomingMode: backup.social.incomingMode, inbox: backup.social.inbox ?? [:])
        }
        for inbox in inboxes.values {
            guard inbox.conversations.keys.allSatisfy(AccountStore.isPublicHandle),
                  inbox.incomingMode.keys.allSatisfy(AccountStore.isPublicHandle),
                  inbox.inbox.keys.allSatisfy(AccountStore.isPublicHandle),
                  inbox.notes.allSatisfy({ AccountStore.isPublicHandle($0.key) && !$0.value.isEmpty && $0.value.count <= InboxNote.limit }),
                  (inbox.noteDetails ?? [:]).allSatisfy({ inbox.notes[$0.key] != nil && $0.value.isValid })
            else { throw StudioError.invalid("Invalid messages or notes.") }
            for messages in inbox.conversations.values {
                guard Set(messages.map(\.id)).count == messages.count, messages.count <= 100_000,
                      messages.allSatisfy({ message in
                          guard let mediaID = message.sharedContent?.mediaID else { return true }
                          return IDs.contains(mediaID)
                      })
                else { throw StudioError.invalid("Conversation data is invalid.") }
            }
        }
    }

    private func metadata(accounts: AccountStore, social: PreviewSocialStore) throws -> Data {
        try JSONEncoder().encode(StudioBackup(studio: state, accounts: accounts.archive(), social: social.archive(),
            haptics: defaults.object(forKey: "instagramlike.haptics.enabled") as? Bool ?? true, files: [:]))
    }
    func exportSave(accounts: AccountStore, social: PreviewSocialStore, destination: URL? = nil) async throws -> URL {
        guard unreadableArchives.isEmpty else {
            throw StudioError.invalid("Local data could not be read. Restore a backup before exporting.")
        }
        let metadata = try metadata(accounts: accounts, social: social)
        let names = Set(state.media.flatMap { [$0.reference, $0.poster].compactMap { $0 } })
        let media = mediaDirectory
        let url: URL
        if let destination { url = destination }
        else {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("InstagramLike-" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            url = folder.appendingPathComponent("InstagramLike-Save.json")
        }
        do {
            try await Task.detached(priority: .userInitiated) {
                try StreamingSave.write(metadata: metadata, names: names, directory: media, destination: url)
            }.value
            return url
        } catch {
            if destination == nil { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            throw error
        }
    }
    func restoreSave(_ url: URL, accounts: AccountStore, social: PreviewSocialStore) async throws {
        guard !replacingSave else { throw StudioError.invalid("Another restore is in progress.") }
        replacingSave = true
        defer { replacingSave = false }
        let selectionID = UUID().uuidString
        let destination = root.appendingPathComponent("Saves", isDirectory: true).appendingPathComponent(selectionID, isDirectory: true)
        let staging = destination.appendingPathComponent("Media", isDirectory: true)
        var committed = false
        defer { if !committed { try? FileManager.default.removeItem(at: destination) } }

        let result = try await Task.detached(priority: .userInitiated) {
            try StreamingSave.readDocument(source: url, staging: staging)
        }.value
        let snapshot = try JSONDecoder().decode(StudioBackup.self, from: result.metadata)
        guard snapshot.version == 1 || result.verified else {
            throw StudioError.invalid("The save is missing its integrity checks.")
        }
        try Self.validate(snapshot, fileSizes: result.sizes)
        let selection = StorageSelection(directory: selectionID, haptics: snapshot.haptics)
        var restored = snapshot.studio
        restored.scopeActivity(owner: snapshot.accounts.selected, profiles: snapshot.accounts.profiles, legacySeen: false)
        try Self.writeArchive(restored, to: destination.appendingPathComponent("studio.json"))
        try Self.writeArchive(snapshot.accounts, to: destination.appendingPathComponent("accounts.json"))
        let scopedSocial = snapshot.social.scoped(to: snapshot.accounts.selected)
        try Self.writeArchive(scopedSocial, to: destination.appendingPathComponent("social.json"))

        if unreadableArchives.isEmpty {
            try await makeRecoveryCopy(accounts: accounts, social: social)
        }
        // This is the only commit point. A termination before it leaves the old
        // store intact; afterwards all three archives already exist together.
        try Self.writeArchive(selection, to: root.appendingPathComponent("current-save.json"))
        committed = true
        activeDirectory = destination
        unreadableArchives.removeAll()
        errorMessage = nil
        state = restored
        social.apply(scopedSocial, owner: snapshot.accounts.selected)
        accounts.apply(snapshot.accounts)
        migrateRelationships(owner: snapshot.accounts.selected)
        applyHaptics(selection)
    }

    func makeRecoveryCopy(accounts: AccountStore, social: PreviewSocialStore) async throws {
        let revision = storageRevision
        let checkpoint = root.appendingPathComponent("Checkpoint-" + UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: checkpoint) }
        _ = try await exportSave(accounts: accounts, social: social, destination: checkpoint)
        guard revision == storageRevision else {
            throw StudioError.invalid("Your local data changed during backup. Please try again.")
        }
        try Self.publishCheckpoint(checkpoint, to: recoveryURL)
    }

    private static func publishCheckpoint(_ source: URL, to target: URL) throws {
        // Both paths are in the same directory. POSIX rename atomically replaces the old checkpoint.
        if Darwin.rename(source.path, target.path) != 0 {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    func recoverPrevious(accounts: AccountStore, social: PreviewSocialStore) async throws {
        guard hasRecovery else { throw StudioError.invalid("No previous save is available.") }
        try await restoreSave(recoveryURL, accounts: accounts, social: social)
    }
}
