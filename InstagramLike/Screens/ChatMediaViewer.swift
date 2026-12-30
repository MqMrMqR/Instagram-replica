import SwiftUI

struct ChatMediaViewer: View {
    let username: String
    let message: PreviewMessage
    let originalIndex: Int
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var studio = PreviewStudio.shared
    @StateObject private var comments = CommentPresenter()
    @State private var playing = true
    @State private var muted = false
    @State private var progress = 0.0
    @State private var seek: MediaSeek?
    @State private var attachmentLiked = false
    @State private var attachmentSaved = false
    @State private var attachmentReposted = false
    private var owner: String { accounts.current.username }
    private var sharedPost: StudioPost? { message.sharedContent?.postID.flatMap { studio.visiblePost($0) } }
    private var liked: Bool { sharedPost.map { $0.likedBy?.contains(owner) == true } ?? attachmentLiked }
    private var saved: Bool { sharedPost.map { studio.isSaved($0.id, by: owner) } ?? attachmentSaved }
    private var reposted: Bool { sharedPost.map { $0.repostedBy?.contains(owner) == true } ?? attachmentReposted }
    private func like(_ active: Bool) {
        if let id = sharedPost?.id { studio.setEngagement(.like, active: active, postID: id, by: owner) }
        else { attachmentLiked = active }
    }
    @State private var draft = ""
    @State private var options = false
    @State private var editWhenClosed: StudioPost?
    @State private var editing: StudioPost?
    @State private var share = false
    @State private var profile = false
    @State private var addMedia = false
    @State private var sent = false
    @FocusState private var typing: Bool
    private var sender: String { message.outgoing ? accounts.current.name : accounts.profile(for: username)?.name ?? PreviewContact.find(username).name }
    private var content: MediaContent { ConversationMediaItem(message: message, originalIndex: originalIndex).content }
    private var post: DemoPost {
        if let sharedPost { return studio.demo(sharedPost) }
        return DemoPost(id: message.sharedContent?.postID ?? 50_000 + originalIndex, username: message.sharedContent?.authorUsername ?? username,
            location: "Original audio", caption: message.sharedContent?.caption ?? "", likes: 0, media: content)
    }
    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { geometry in
                ZStack(alignment: .bottomLeading) {
                    Color.black
                    MediaView(content: content, isActive: !share && !options && editing == nil && !profile && !addMedia, isPlaying: playing && comments.post == nil, isMuted: muted, fit: true, seekRequest: seek, onProgress: { progress = $0 })
                        .doubleTapLike(target: .reel, onSingleTap: { if typing { typing = false } else if case .localVideo = content { playing.toggle() } }) { like(true) }
                    if !playing, case .localVideo = content { Image(systemName: "play.fill").font(.system(size: 44)).frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false) }
                    LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom).allowsHitTesting(false)
                    author.padding(.leading, 16).padding(.trailing, 64).padding(.bottom, 24)
                    controls.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(.trailing, 10).padding(.bottom, 20)
                    if case .localVideo = content {
                        Button { muted.toggle() } label: { Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 35, height: 35).background(.black.opacity(0.4), in: Circle()) }
                            .buttonStyle(.plain).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(10).accessibilityLabel("Toggle sound")
                    }
                    Rectangle().fill(.white.opacity(0.3)).frame(height: 2).overlay(alignment: .leading) { Rectangle().fill(.white).frame(width: geometry.size.width * progress) }
                        .contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { value in
                            progress = min(1, max(0, value.location.x / max(1, geometry.size.width))); seek = MediaSeek(fraction: progress)
                        })
                }
            }
            replyBar.padding(.horizontal, 16).padding(.vertical, 10)
        }.foregroundStyle(.white).background(.black).toolbar(.hidden, for: .navigationBar)
            .mediaSwipeBack(enabled: comments.post == nil && !typing) { dismiss() }
            .accessibilityAction(.escape) { dismiss() }
            .fullWidthComments(comments).environmentObject(comments)
            .fullScreenCover(isPresented: $share) { PreviewShareSheet(post: post) }
            .fullScreenCover(isPresented: $options, onDismiss: {
                editing = editWhenClosed
                editWhenClosed = nil
            }) {
                PostOptionsSheet(authorUsername: post.username, postID: sharedPost?.id, editPost: { editWhenClosed = $0 })
            }
            .fullScreenCover(item: $editing) { value in
                NavigationStack {
                    StudioPostEditor(post: value, username: value.username, onClose: { editing = nil })
                }
            }
            .fullScreenCover(isPresented: $profile) { LocalProfileHost(username: post.username) }
            .sheet(isPresented: $addMedia) { StudioMediaPicker { social.sendMedia($0, to: username) } }
            .onDisappear { typing = false; KeyboardDismissal.dismiss() }
            .lightFeedback(trigger: liked).lightFeedback(trigger: saved)

    }
    private var header: some View {
        HStack(spacing: 13) {
            IconButton(symbol: "chevron.left", label: "Back to conversation") { dismiss() }
            AccountAvatar(profile: message.outgoing ? accounts.current : accounts.profile(for: username), size: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(sender).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(message.date, style: .relative).font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            Spacer()
            IconButton(symbol: "plus", label: "Add media reply") { typing = false; addMedia = true }
        }.padding(.horizontal, 12).padding(.vertical, 8)
    }
    private var author: some View {
        VStack(alignment: .leading, spacing: 13) {
            if let value = studio.post(post.id), !(value.likedBy ?? []).isEmpty || !(value.repostedBy ?? []).isEmpty { PostEngagementBubbles(postID: post.id) }
            HStack(spacing: 8) {
                Button { profile = true } label: {
                    HStack(spacing: 8) {
                        AccountAvatar(profile: accounts.profile(for: post.username), size: 35)
                        Text(post.username).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        if accounts.profile(for: post.username)?.verified == true { VerificationBadge(size: 12, color: .white) }
                    }
                }.buttonStyle(.plain)
                Button(studio.followButtonTitle(post.username, owner: accounts.current.username)) {
                    studio.toggleFollowing(post.username, owner: accounts.current.username)
                }.font(.system(size: 13, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 6).overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.4)))
            }
            LinkedText(value: post.caption).font(.system(size: 14)).lineLimit(2)
        }
    }
    private var controls: some View {
        VStack(spacing: 18) {
            action(liked ? "heart.fill" : "heart", count: post.likes + (attachmentLiked ? 1 : 0), red: liked) { like(!liked) }
            action("bubble", count: social.commentTotal(post.id, configured: post.commentCount)) { comments.show(post.id) }
            action(reposted ? "repost.checked" : "arrow.2.squarepath", count: post.reposts + (attachmentReposted ? 1 : 0)) {
                if let id = sharedPost?.id { studio.setEngagement(.repost, active: !reposted, postID: id, by: owner) }
                else { attachmentReposted.toggle() }
            }
            action("paperplane", count: post.shares) { share = true }
            action(saved ? "bookmark.fill" : "bookmark", count: saved ? min(post.saves, Int.max - 1) + 1 : post.saves) {
                if let id = sharedPost?.id { studio.toggleSaved(id, by: owner) }
                else { attachmentSaved.toggle() }
            }
            IconButton(symbol: "line.3.horizontal.decrease", label: "Post options") { options = true }
        }.frame(width: 40)
    }
    private func action(_ symbol: String, count: Int, red: Bool = false, perform: @escaping () -> Void) -> some View {
        VStack(spacing: 7) {
            Button(action: perform) { InstagramIcon(symbol: symbol, size: 26).foregroundStyle(red ? .red : .white).frame(width: 40, height: 32) }.buttonStyle(.plain).accessibilityLabel(symbol)
            Text(FeedNumber.compact(count)).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
    }
    private var replyBar: some View {
        HStack(spacing: 12) {
            TextField(sent ? "Reply saved" : "Reply to \(sender)…", text: $draft).focused($typing).font(.system(size: 15)).submitLabel(.send).onSubmit(sendReply)
            if draft.isEmpty {
                ForEach(["❤️", "😂", "😮"], id: \.self) { emoji in Button { social.react(emoji, to: message.id, in: username) } label: { Text(emoji).font(.system(size: 22)) }.buttonStyle(.plain) }
                Button { addMedia = true } label: { InstagramIcon(symbol: "plus", size: 21).foregroundStyle(Palette.muted) }
            } else { Button(action: sendReply) { InstagramIcon(symbol: "paperplane.fill", size: 22) }.accessibilityLabel("Send reply locally") }
        }.padding(.horizontal, 20).frame(minHeight: 44).background(Palette.commentsBackground, in: Capsule())
    }
    private func sendReply() {
        guard !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard social.send(draft, to: username, replyTo: "Shared media · @" + post.username, replyID: message.id) else { return }
        draft = ""
        typing = false
        sent = true
    }
}
