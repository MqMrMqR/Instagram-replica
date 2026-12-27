import SwiftUI
import Combine

@MainActor
final class AccountStore: ObservableObject {
    @Published private(set) var profiles: [PublicProfile] = [.owner]
    // The local directory populates search, stories and chat. Only explicitly
    // selected profiles appear in the account switcher.
    @Published private(set) var directory = Dictionary(uniqueKeysWithValues:
        PreviewContact.directory.enumerated().map { index, contact in
            let images = SampleMedia.photoNames
            return (contact.username, PublicProfile(username: contact.username, name: contact.name, bio: DemoIdentity.invitation,
                localAvatar: images[index % images.count], source: "Demo directory"))
        }
    )
    @Published private(set) var selectedUsername = PublicProfile.owner.username
    @Published private(set) var overrides: [String: PublicProfile] = [:]
    private let cacheKey = "instagramlike.publicProfiles.v1"
    private let defaults: UserDefaults
    private let studio: PreviewStudio
    private var customizationObserver: AnyCancellable?
    private var privateProfiles: Set<String> = []
    var current: PublicProfile { studio.state.enabled ? (profile(for: selectedUsername) ?? profiles[0]) : .owner }
    var savedProfiles: [PublicProfile] {
        let entries = studio.state.enabled ? (profiles + Array(directory.values) + Array(overrides.values)) : (profiles + Array(directory.values)).filter { $0.source != "Local customization" }
        let values = Dictionary(entries.map { ($0.username, $0) }, uniquingKeysWith: { _, new in new })
        return values.values.sorted { $0.username < $1.username }
    }
    // Directory entries are display metadata, not accounts added to the account switcher.
    var others: [PublicProfile] { profiles.filter { $0.username != selectedUsername }.map { overrides[$0.username] ?? $0 } }
    init(defaults: UserDefaults = .standard, studio: PreviewStudio? = nil) {
        self.defaults = defaults; self.studio = studio ?? PreviewStudio.shared
        customizationObserver = self.studio.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        do {
            if let archive = try self.studio.loadArchive(AccountArchive.self, name: "accounts.json") {
                apply(archive)
            } else {
                if let data = defaults.data(forKey: cacheKey) {
                    let stored = try JSONDecoder().decode([PublicProfile].self, from: data)
                    if !stored.isEmpty { profiles = stored }
                }
                if let data = defaults.data(forKey: cacheKey + ".directory") {
                    directory = try JSONDecoder().decode([String: PublicProfile].self, from: data)
                }
                if let data = defaults.data(forKey: cacheKey + ".overrides") {
                    overrides = try JSONDecoder().decode([String: PublicProfile].self, from: data)
                }
                if let saved = defaults.string(forKey: cacheKey + ".selected"), profiles.contains(where: { $0.username == saved }) { selectedUsername = saved }
                persist()
            }
        } catch { self.studio.markArchiveUnreadable("accounts.json", error: error) }
        self.studio.accounts = self
        self.studio.migrateRelationships(owner: selectedUsername)
        self.studio.migrateActivity(owner: selectedUsername, profiles: profiles)
        self.studio.observeViewer($selectedUsername)
    }
    func profile(for input: String) -> PublicProfile? {
        let name = Self.normalized(input)
        if !studio.state.enabled {
            if name == PublicProfile.owner.username { return .owner }
            return directory[name] ?? profiles.first { $0.username == name && $0.source != "Local customization" }
        }
        return overrides[name] ?? profiles.first { $0.username == name } ?? directory[name]
    }
    func select(_ profile: PublicProfile) {
        if !profiles.contains(where: { $0.username == profile.username }) { profiles.append(profile) }
        selectedUsername = profile.username; persist()
    }
    @discardableResult func saveLocal(_ profile: PublicProfile, replacing old: String? = nil, privateProfile: Bool = false, activate: Bool = false) -> Bool {
        let previous = archive()
        if let old, old != profile.username {
            overrides.removeValue(forKey: old); directory.removeValue(forKey: old); profiles.removeAll { $0.username == old }
            if privateProfiles.remove(old) != nil { privateProfiles.insert(profile.username) }
            if selectedUsername == old { selectedUsername = profile.username }
        }
        if privateProfile { privateProfiles.insert(profile.username) }
        overrides[profile.username] = profile
        if !profiles.contains(where: { $0.username == profile.username }) { profiles.append(profile) }
        if activate { selectedUsername = profile.username }
        guard persist() else { apply(previous); return false }
        return true
    }
    func archive() -> AccountArchive {
        AccountArchive(profiles: profiles, directory: directory, overrides: overrides, selected: selectedUsername,
                       privateProfiles: privateProfiles.isEmpty ? nil : privateProfiles)
    }

    func apply(_ archive: AccountArchive) {
        profiles = archive.profiles
        directory = archive.directory
        overrides = archive.overrides
        privateProfiles = archive.privateProfiles ?? []
        selectedUsername = archive.selected
    }

    func restore(_ archive: AccountArchive) {
        apply(archive)
        persist()
    }
    func isPrivateProfile(_ username: String) -> Bool { privateProfiles.contains(username) }
    static func normalized(_ input: String) -> String {
        var name = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if name.hasPrefix("@") { name.removeFirst() }
        return name
    }
    static func isPublicHandle(_ name: String) -> Bool {
        name.range(of: #"^[a-z0-9._]{1,30}$"#, options: .regularExpression) != nil
    }
    @discardableResult private func persist() -> Bool {
        studio.saveArchive(archive(), name: "accounts.json")
    }
}
