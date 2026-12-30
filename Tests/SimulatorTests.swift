import Foundation
import UIKit

// Exercise the same account selection, persistence and restore paths as the app.
@main
struct SimulatorTests {
    @MainActor static func main() async throws {
        let key = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(key)
        let defaults = UserDefaults(suiteName: key)!
        defer {
            defaults.removePersistentDomain(forName: key)
            try? FileManager.default.removeItem(at: root)
        }
        let studio = PreviewStudio(root: root, defaults: defaults)
        let accounts = AccountStore(defaults: defaults, studio: studio)
        let social = PreviewSocialStore(defaults: defaults, studio: studio, accounts: accounts)
        studio.migrateSamples()
        let author = accounts.current
        let viewer = PublicProfile(username: "reader", name: "Reader", source: "Local customization")
        let note = social.note(for: author.username)
        precondition(studio.showsProfileNote(author.username))
        studio.toggleProfileNote(author.username)
        precondition(!studio.showsProfileNote(author.username) && studio.showsProfileNote(viewer.username))
        precondition(social.note(for: author.username) == note)

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10))
        let image = renderer.pngData { context in context.fill(CGRect(x: 0, y: 0, width: 10, height: 10)) }
        let files = ["one.png", "invalid.png", "two.png"].map { root.appendingPathComponent($0) }
        try image.write(to: files[0])
        try Data("invalid".utf8).write(to: files[1])
        try image.write(to: files[2])
        var steps: [Int] = []
        let result = await MediaImportSource.save(files.map(MediaImportSource.file), to: studio) { steps.append($0) }
        precondition(steps == [1, 2, 3] && result.failures.count == 1)
        precondition(result.items.map(\.title) == ["one.png", "two.png"])
        let images = result.items.map(\.id)
        let library = studio.allMedia
        func filtered(_ filter: MediaLibraryBrowser.Filter, imagesOnly: Bool = false, query: String = "") -> [String] {
            MediaLibraryBrowser.filtered(library, hidden: [images[0]], filter: filter,
                                         onlyImages: imagesOnly, query: query).map(\.id)
        }
        precondition(filtered(.recent).first == images[1])
        precondition(filtered(.imported) == [images[1]])
        precondition(filtered(.photos, query: "  TWO.pNg ") == [images[1]])
        precondition(filtered(.removed) == [images[0]])
        precondition(filtered(.videos, imagesOnly: true).isEmpty)
        precondition(filtered(.videos).contains("clip0"))
        let positions = FeedScrollState()
        positions.remember(160, in: .messages, for: author.username)
        positions.resetLayout()
        precondition(positions.position(.messages, for: author.username) == 160)
        precondition(positions.position(.home, for: author.username) == 0)
        precondition(positions.position(.messages, for: viewer.username) == 0)
        var order = PostMediaOrder([images[0], "clip0", images[1], images[0]])
        precondition(Set(order.entries.map(\.id)).count == 4)
        order.move(IndexSet(integer: 1), to: 0)
        order.move(IndexSet(integer: 1), to: 3)
        precondition(order.ids == ["clip0", images[1], images[0], images[0]])
        var carousel = StudioPost.draft(.post, author: author.username)
        carousel.mediaIDs = order.ids
        precondition(carousel.type == "post" && carousel.placements == ["home", "profile"])
        precondition(studio.save(carousel))
        let id = studio.nextPostID()
        var post = StudioPost(id: id, username: author.username, placements: Set(StudioPost.locations), closeFriendsOnly: true)
        precondition(studio.save(post))
        precondition(studio.visiblePost(id) != nil)
        precondition(social.commentTotal(id) == 0)
        social.addComment("First", post: id, username: author.username)
        precondition(social.commentTotal(id, configured: 0) == 1)
        let comment = social.commentList(for: id)[0]
        social.likeComment(comment.id, post: id)
        precondition(social.commentList(for: id)[0].isLiked(by: author.username))
        post.overrideCommentCount = true
        precondition(studio.save(post) && social.commentTotal(id) == 0)
        post.comments = 37
        precondition(studio.save(post) && social.commentTotal(id) == 37)
        post.overrideCommentCount = false
        precondition(studio.save(post) && social.commentTotal(id) == 1)
        precondition(social.commentTotal(1) == 6)
        social.addComment("Sample", post: 1, username: author.username)
        precondition(social.commentTotal(1) == 7)

        accounts.select(viewer)
        precondition(studio.visiblePost(carousel.id) != nil)
        func checkAudience(_ visible: Bool) {
            for location in StudioPost.locations {
                precondition(studio.posts(at: location).contains { $0.id == id } == visible, location)
            }
            precondition((studio.visiblePost(id) != nil) == visible)
            precondition(studio.profilePosts(author.username, section: 1).contains { $0.id == id } == visible)
            precondition(studio.galleryPosts(in: [id]).isEmpty != visible)
            precondition(studio.storyEnabled(author.username) == visible)
        }
        checkAudience(false)
        // Adding the author to the viewer's own list must not grant access.
        var reverse = studio.preferences(author.username, viewer: viewer.username)
        reverse.isCloseFriend = true
        precondition(studio.setPreferences(reverse, for: author.username, owner: viewer.username))
        checkAudience(false)
        func grant(_ allowed: Bool) {
            var prefs = studio.preferences(viewer.username, viewer: author.username)
            prefs.isCloseFriend = allowed
            precondition(studio.setPreferences(prefs, for: viewer.username, owner: author.username))
            checkAudience(allowed)
        }
        grant(true)
        studio.toggleSaved(id, by: viewer.username)
        social.sharePost(studio.demo(post), to: author.username)
        let first = social.commentList(for: id)[0]
        precondition(first.likes == 1 && !first.isLiked(by: viewer.username))
        social.likeComment(comment.id, post: id)
        precondition(social.commentList(for: id)[0].likes == 2)
        social.likeComment(comment.id, post: id)
        precondition(social.commentList(for: id)[0].likes == 1)
        grant(false)
        precondition(studio.savedPosts(for: viewer.username).isEmpty)
        precondition(social.displayMessages(for: author.username).last?.text == "Post unavailable")
        grant(true)
        precondition(studio.savedPosts(for: viewer.username).first?.id == id)
        precondition(social.displayMessages(for: author.username).last?.sharedContent?.postID == id)
        accounts.select(author)
        precondition(social.commentList(for: id)[0].isLiked(by: author.username))

        let backup = try await studio.exportSave(accounts: accounts, social: social, destination: root.appendingPathComponent("test.json"))
        studio.removePost(id)
        precondition(social.comments[String(id)] == nil)
        try await studio.restoreSave(backup, accounts: accounts, social: social)
        precondition(!studio.showsProfileNote(author.username) && studio.showsProfileNote(viewer.username))
        precondition(studio.post(carousel.id)?.mediaIDs == order.ids)
        precondition(social.commentTotal(id) == 1 && social.commentList(for: id)[0].isLiked(by: author.username))
        studio.removePost(id)
        accounts.select(viewer)

        let reloaded = PreviewStudio(root: root, defaults: defaults)
        let profiles = AccountStore(defaults: defaults, studio: reloaded)
        let chats = PreviewSocialStore(defaults: defaults, studio: reloaded, accounts: profiles)
        precondition(reloaded.post(carousel.id)?.mediaIDs == order.ids && !reloaded.showsProfileNote(author.username))
        reloaded.toggleProfileNote(author.username)
        precondition(reloaded.showsProfileNote(author.username))
        precondition(profiles.current.username == viewer.username && chats.comments[String(id)] == nil)
        let next = reloaded.nextPostID()
        precondition(next != id && reloaded.save(StudioPost(id: next, username: viewer.username)))
        precondition(chats.commentList(for: next).isEmpty && chats.commentTotal(1) == 7)
        chats.addComment("On the new post", post: next, username: viewer.username)
        var layout = reloaded.preferences(viewer.username)
        layout.display = ProfileDisplayOptions(gridOrder: [next, 1], pins: [next, 1])
        precondition(reloaded.setPreferences(layout, for: viewer.username))
        reloaded.hideMedia("photo1")
        precondition(reloaded.post(next) == nil && chats.comments[String(next)] == nil)
        precondition(reloaded.post(1) != nil && chats.commentTotal(1) == 7)
        precondition(reloaded.preferences(viewer.username).display?.pins == [1])
        precondition(reloaded.resetFeed())
        precondition(reloaded.preferences(viewer.username).display?.pins == nil)
        precondition(reloaded.preferences(viewer.username).display?.gridOrder == nil)

        let legacy = PreviewComment(username: author.username, text: "Old comment", likes: 3, liked: true)
        let oldSave = SocialArchive(conversations: [:], comments: ["1": [legacy]], incomingMode: [:])
        let migrated = oldSave.scoped(to: author.username).scoped(to: viewer.username)
        let row = migrated.comments["1"]![0]
        precondition(row.likes == 3 && row.isLiked(by: author.username) && !row.isLiked(by: viewer.username))
        // Optional real export produced with the previous app, never committed with user data.
        let a = author.username, b = viewer.username
        if let path = ProcessInfo.processInfo.environment["REPLICA_LEGACY_SAVE"] {
            try await studio.restoreSave(URL(fileURLWithPath: path), accounts: accounts, social: social)
            precondition(accounts.current.username == a && accounts.profiles.contains { $0.username == b })
            precondition(!studio.showsProfileNote(a) && studio.preferences(a).requiresApproval != true)
            precondition(studio.state.media.count == 2 && social.commentTotal(1) == 7)
            let restored = studio.state.posts.first { $0.username == a && $0.mediaIDs.count == 4 }!
            precondition(restored.mediaIDs == ["clip0", studio.state.media[1].id, studio.state.media[0].id, studio.state.media[0].id])
            precondition(social.messages(for: b).last?.text == "From 1.0.5")
            accounts.select(viewer)
            precondition(!social.messages(for: a).contains { $0.text == "From 1.0.5" })
            print("Previous release export restored.")
        }
        accounts.select(author)
        precondition(social.send("Ping", to: b))
        let sent = social.messages(for: b).last!
        precondition(sent.linked == true && sent.outgoing && sent.readAt == nil)
        precondition(social.updateMessage(sent.id, in: b, text: sent.text))
        precondition(social.messages(for: b).last?.editedAt == nil)
        precondition(!social.updateMessage(sent.id, in: b, text: "   "))
        precondition(social.updateMessage(sent.id, in: b, text: "Edited"))
        accounts.select(viewer)
        let received = social.messages(for: a).last!
        precondition(received.id == sent.id && !received.outgoing && received.text == "Edited")
        precondition(social.isUnread(a))
        precondition(social.updateMessage(sent.id, in: a, text: "Edited by recipient"))
        precondition(social.messages(for: a).last?.text == "Edited by recipient")
        social.markRead([a])
        precondition(!social.isUnread(a))
        social.react("👍", to: sent.id, in: a)
        precondition(social.send("Reply", to: a, replyTo: "Edited by recipient", replyID: sent.id))
        accounts.select(author)
        let thread = social.messages(for: b)
        let original = thread.first { $0.id == sent.id }!
        precondition(original.readAt != nil && original.reaction == "👍")
        precondition(original.outgoing && original.text == "Edited by recipient" && original.date == sent.date)
        precondition(social.updateMessage(sent.id, in: b, text: "Revised"))
        precondition(social.messages(for: b).last?.replyTo == "Revised")
        precondition(thread.last?.replyID == sent.id && thread.last?.outgoing == false)
        social.customizeChat(b) { $0.manualOnly = true }
        precondition(social.send("Local only", to: b))
        social.customizeChat(b) { $0.manualOnly = false }
        social.setIncoming(true, username: b)
        precondition(social.send("Simulated", to: b))
        social.setIncoming(false, username: b)
        var privacy = studio.preferences(a)
        privacy.requiresApproval = true
        precondition(studio.setPreferences(privacy, for: a))
        accounts.select(viewer)
        precondition(social.messages(for: a).last?.text == "Reply")
        studio.setFollowing(false, username: a, owner: b)
        precondition(studio.profilePosts(a, section: 0).isEmpty && studio.visiblePost(1) == nil)
        for accept in [false, true] {
            studio.toggleFollowing(a, owner: b)
            precondition(studio.requested(a, by: b) && !studio.follows(a, owner: b))
            let request = studio.activities(for: a).first { $0.pendingRequest == true && $0.username == b }!
            studio.resolveRequest(request.id, accept: true) // Wrong account
            precondition(!studio.follows(a, owner: b))
            accounts.select(author)
            studio.resolveRequest(request.id, accept: accept)
            accounts.select(viewer)
            precondition(!studio.requested(a, by: b) && studio.follows(a, owner: b) == accept)
        }
        let publicPost = studio.profilePosts(a, section: 0).first!
        studio.setEngagement(.like, active: true, postID: publicPost.id, by: b)
        social.addComment("Nice", post: publicPost.id, username: b)
        let notifications = studio.activities(for: a).filter { $0.automatic == true && $0.username == b }
        precondition(Set(notifications.map(\.type)).isSuperset(of: ["like", "follow", "comment"]))
        studio.setEngagement(.like, active: false, postID: publicPost.id, by: b)
        precondition(!studio.activities(for: a).contains {
            $0.automatic == true && $0.type == "like" && $0.username == b && $0.postID == publicPost.id
        })
        accounts.select(author)
        let manual = social.messages(for: b).last!
        precondition(manual.linked != true)
        precondition(social.send("Reply to a local message", to: b, replyTo: manual.text, replyID: manual.id))
        let reply = social.messages(for: b).last!
        social.react("👍", to: reply.id, in: b)
        accounts.select(viewer)
        let otherReply = social.messages(for: a).last!
        precondition(otherReply.id == reply.id && otherReply.replyTo == nil && otherReply.replyID == nil)
        social.deleteMessage(otherReply.id, in: a)
        let synced = try await studio.exportSave(accounts: accounts, social: social, destination: root.appendingPathComponent("synced.json"))
        accounts.select(author)
        try await studio.restoreSave(synced, accounts: accounts, social: social)
        precondition(accounts.current.username == b && social.messages(for: a).last?.text == "Reply")
        precondition(studio.preferences(a).requiresApproval == true && studio.follows(a, owner: b))
        try Data(Data(contentsOf: synced).prefix(200)).write(to: synced)
        do {
            try await studio.restoreSave(synced, accounts: accounts, social: social)
            preconditionFailure("Truncated save was accepted")
        } catch {
            precondition(accounts.current.username == b && social.messages(for: a).last?.text == "Reply")
        }
        // Local removal must survive restoring the archive. Later edits must
        // not recreate a previously deleted copy in the other inbox.
        precondition(social.messages(for: a).last?.replyTo == "Revised")
        accounts.select(author)
        precondition(social.messages(for: b).contains { $0.id == reply.id })
        precondition(social.updateMessage(reply.id, in: b, text: "Visible to sender only"))
        accounts.select(viewer)
        precondition(!social.messages(for: a).contains { $0.id == reply.id })
        let replyID = social.messages(for: a).last!.id
        let earlier = sent.date.addingTimeInterval(-7200)
        precondition(social.setMessageDate(replyID, in: a, to: earlier))
        precondition(social.messages(for: a).last?.id == sent.id)
        let persisted = PreviewSocialStore(defaults: defaults, studio: studio, accounts: accounts)
        precondition(persisted.messages(for: a).first { $0.id == replyID }?.date == earlier)
        accounts.select(author)
        let ordered = social.messages(for: b)
        precondition(ordered.firstIndex { $0.id == replyID }! < ordered.firstIndex { $0.id == sent.id }!)
        precondition(ordered.first { $0.id == replyID }?.date == earlier)
        precondition(ordered.first { $0.id == replyID }?.editedAt == nil)
        accounts.select(viewer)
        precondition(social.deleteMessage(sent.id, in: a, forEveryone: true))
        precondition(!social.messages(for: a).contains { $0.id == sent.id })
        precondition(social.messages(for: a).first { $0.id == replyID }?.replyTo == "Message unavailable")
        accounts.select(author)
        precondition(!social.messages(for: b).contains { $0.id == sent.id })
        precondition(social.messages(for: b).first { $0.id == replyID }?.replyID == nil)
        precondition(social.messages(for: b).first { $0.id == replyID }?.replyTo == "Message unavailable")
        precondition(!social.deleteMessage(sent.id, in: b, forEveryone: true))
        precondition(!social.send("Stale quote", to: b, replyTo: "Old text", replyID: sent.id))
        precondition(social.deleteMessage(reply.id, in: b, forEveryone: true))
        precondition(social.messages(for: b).contains { $0.id == manual.id })
        let sunday = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 6, minute: 1))!
        let midnight = Calendar.current.startOfDay(for: sunday)
        precondition(ConversationTimestamp.startsGroup(midnight, after: midnight.addingTimeInterval(-60)))
        precondition(!ConversationTimestamp.startsGroup(sunday.addingTimeInterval(60), after: sunday))
        precondition(ConversationTimestamp.startsGroup(sunday.addingTimeInterval(1200), after: sunday))
        precondition(ConversationTimestamp.label(for: sunday, now: sunday) == "6:01 AM")
        precondition(ConversationTimestamp.label(for: sunday, now: sunday.addingTimeInterval(172800)) == "SUN 6:01 AM")
        print("Simulator account, audience, messaging, activity and restore checks passed.")
    }
}
