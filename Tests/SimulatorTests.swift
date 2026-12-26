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
        print("Simulator account, audience, comment and restore checks passed.")
    }
}
