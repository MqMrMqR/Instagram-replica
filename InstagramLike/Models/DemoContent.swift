import SwiftUI

// Sources may be bundled images, local video files, or an unavailable-media fallback.
enum MediaContent { case placeholder(String), imageAsset(String), localVideo(URL), localImage(URL) }
struct DemoPost: Identifiable {
    let id: Int
    let username: String
    let location: String
    let caption: String
    let likes: Int
    let media: MediaContent
    var pageCount = 1
    var aspectRatio: CGFloat = 1.125
    var reposts = 116
    var shares = 1540
    var saves = 35
    var commentCount: Int?
    var views = 0
    var closeFriendsOnly = false
}
// Stable, fictional local identities shared by the directory, feed and inbox.
enum DemoIdentity: String, CaseIterable {
    case orbit, prism, canvas, cinema, melody, lens, pixel, echo
    case comet, fern, indigo, lagoon, mist, nova, opal, petal
    case quartz, ripple, solstice, tide, umber, velvet, willow, xenon
    case yonder, zenith, ember, dune

    var handle: String { "wp1_demo_" + rawValue }
    static let handles = allCases.map(\.handle)
    static let invitation = "Follow @" + PublicProfile.owner.username
    static let reply = "I Will Do!"
}

enum DemoContent {
    static let people = ["your story", DemoIdentity.orbit.handle, DemoIdentity.prism.handle, DemoIdentity.pixel.handle, DemoIdentity.lens.handle, DemoIdentity.melody.handle]
    static let posts = [
        DemoPost(id: 1, username: "_.wp1", location: "A little inspiration", caption: "Finding beauty in the everyday. ✨\nA creative journal of small moments, thoughtful details and new ideas.\n\nThis is a longer sample caption so you can try expanding and collapsing it, just like the reference. Your own words and media can replace this content later.\n\n#creativejournal #everydaymoments", likes: 1248, media: SampleMedia.photo(0), pageCount: 3, aspectRatio: 0.8),
        DemoPost(id: 2, username: DemoIdentity.prism.handle, location: "Somewhere peaceful", caption: "Slow mornings, new perspectives.", likes: 386, media: SampleMedia.reel(0), aspectRatio: 0.8),
        DemoPost(id: 3, username: DemoIdentity.pixel.handle, location: "Creative journal", caption: "Something new is taking shape.", likes: 752, media: SampleMedia.photo(3), pageCount: 4, aspectRatio: 0.8)
    ]
}


// Metadata only. No credentials, private endpoints or remote post/video loading.
struct PublicProfile: Identifiable, Codable, Equatable {
    var id: String { username }
    var username: String
    var name: String
    var bio: String?
    var pronouns: String?
    var category: String?
    var website: String?
    var posts: String?
    var followers: String?
    var following: String?
    var countOffsets: ProfileTotals?
    var localAvatar: String?
    var verified = false
    var updatedAt: Date?
    var source: String
    static let owner = PublicProfile(username: "_.wp1", name: "MqMr",
        bio: "A Nobel Peace Prize winner and a contributor to WW3.", category: "Software",
        posts: "31", followers: "16.8K", following: "28", localAvatar: "OwnerAvatar", verified: true,
        updatedAt: nil, source: "Built-in demo profile")
}
enum PreviewLinks {
    static func website(_ raw: String) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: { $0.isWhitespace }) else { return nil }
        let value = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: value), ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host, host.contains("."), url.user == nil, url.password == nil else { return nil }
        return url
    }
}


enum FeedNumber {
    static func engagement(_ value: Int) -> String {
        if value >= 10_000 { return compact(value) }
        return max(0, value).formatted(.number.locale(Locale(identifier: "en_US")))
    }
    static func compact(_ value: Int) -> String {
        let value = max(0, value)
        let unit: (Double, String)
        if value >= 1_000_000_000 { unit = (1_000_000_000, "B") }
        else if value >= 1_000_000 { unit = (1_000_000, "M") }
        else if value >= 1_000 { unit = (1_000, "K") }
        else { return String(value) }
        let scaled = (Double(value) / unit.0 * 10).rounded(.down) / 10
        let digits = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), scaled)
        return (digits.hasSuffix(".0") ? String(digits.dropLast(2)) : digits) + unit.1
    }
}

enum PostDateLabel {
    static func text(date: Date?, style: String?, custom: String?, now: Date = Date()) -> String {
        if style == "custom", let custom, !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return custom }
        guard let date else { return "" }
        if style == "date" {
            let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US")
            formatter.dateFormat = "MMMM d, yyyy"
            return formatter.string(from: date)
        }
        let formatter = RelativeDateTimeFormatter(); formatter.locale = Locale(identifier: "en_US")
        formatter.unitsStyle = .full; formatter.dateTimeStyle = .numeric
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
enum PreviewMentions {
    static func matches(in value: String) -> [(username: String, range: NSRange)] {
        guard let regex = try? NSRegularExpression(pattern: #"(?<![A-Za-z0-9_./])@([A-Za-z0-9._]{1,30})(?![A-Za-z0-9._])"#) else { return [] }
        let source = value as NSString
        return regex.matches(in: value, range: NSRange(location: 0, length: source.length)).compactMap { match in
            var username = source.substring(with: match.range(at: 1)).lowercased()
            while username.last == "." { username.removeLast() }
            guard !username.isEmpty, username.contains(where: { $0 != "." }) else { return nil }
            return (username, NSRange(location: match.range.location, length: username.utf16.count + 1))
        }
    }
}

extension PublicProfile {
    subscript(_ metric: ProfileMetric) -> String? {
        get {
            switch metric {
            case .posts: posts
            case .followers: followers
            case .following: following
            }
        }
        set {
            switch metric {
            case .posts: posts = newValue
            case .followers: followers = newValue
            case .following: following = newValue
            }
        }
    }

    // Older archives stored the demo snapshot in the same fields as manual
    // edits. Preserve other custom values, including an explicit zero.
    @MainActor private static let ownerSamplePosts = PreviewStudio.samplePosts().filter {
        $0.username == PublicProfile.owner.username && !$0.placements.isDisjoint(with: ["home","reels","profile","explore"])
    }.count
    @MainActor var countDraft: Self {
        guard countOffsets == nil else { return self }
        var result = self
        var offsets = ProfileTotals()
        if username == Self.owner.username {
            if posts == Self.owner.posts {
                offsets.posts = 31 - Self.ownerSamplePosts
                result.posts = nil
            }
            if followers == Self.owner.followers { offsets.followers = 16_800; result.followers = nil }
            if following == Self.owner.following { result.following = nil }
        }
        result.countOffsets = offsets
        return result
    }

    func totals(local: ProfileTotals) -> ProfileTotals {
        var result = local.automatic(adding: countOffsets ?? ProfileTotals())
        for key in ProfileMetric.allCases {
            if let raw = self[key], let value = ProfileMetric.parse(raw) { result[key] = value }
        }
        return result
    }
}
