import SwiftUI

struct CommentsSheet: View {
    let post: Int
    var onClose: () -> Void = {}
    var onExpand: () -> Void = {}
    var onDrag: (CGFloat) -> Void = { _ in }
    var onDragEnd: (CGFloat, CGFloat) -> Void = { _, _ in }
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @State private var draft = ""
    @State private var info = false
    @State private var gift = false
    @FocusState private var focused: Bool
    private let reactions = ["❤️", "🙌", "🔥", "👏", "😢", "😍", "😮", "😂"]
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 5) {
                Capsule().fill(Palette.muted).frame(width: 34, height: 2).padding(.top, 13)
                HStack {
                Color.clear.frame(width: 44, height: 44)
                Spacer()
                Text("Comments").font(.system(size: 17, weight: .semibold))
                Spacer()
                GlassCircleButton(symbol: "info.circle", label: "Comment information") { info = true }
                }.padding(.horizontal, 12).padding(.bottom, 10)
            }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 5, coordinateSpace: .global)
                .onChanged { value in onDrag(value.translation.height) }
                .onEnded { value in onDragEnd(value.translation.height, value.predictedEndTranslation.height) })
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 18) {
                        ForEach(social.commentList(for: post)) { comment in row(comment) }
                        Color.clear.frame(height: 1).id("bottom")
                    }.padding(.horizontal, 12).padding(.vertical, 13)
                }.scrollDismissesKeyboard(.immediately)
                    .contentShape(Rectangle()).onTapGesture { focused = false; KeyboardDismissal.dismiss() }
                    .onChange(of: social.commentList(for: post).count) { _, _ in withAnimation { proxy.scrollTo("bottom") } }
            }
            VStack(spacing: 13) {
                HStack { ForEach(reactions, id: \.self) { emoji in Button { draft += emoji } label: { Text(emoji).font(.system(size: 25)).frame(maxWidth: .infinity) }.buttonStyle(.plain) } }
                HStack(spacing: 9) {
                    AccountAvatar(profile: accounts.current, size: 44)
                    HStack(spacing: 8) {
                        TextField("Join the conversation…", text: $draft, axis: .vertical).lineLimit(1...4).font(.system(size: 14)).focused($focused)
                        if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Image(systemName: "photo").resizable().scaledToFit().frame(width: 23, height: 23).foregroundStyle(.white)
                            InstagramIcon(symbol: "gif", size: 23).foregroundStyle(.white)
                        } else {
                            Button { social.addComment(draft, post: post, username: accounts.current.username); draft = "" } label: { InstagramIcon(symbol: "paperplane.fill", size: 23).foregroundStyle(.blue) }.accessibilityLabel("Post comment locally")
                        }
                    }.padding(13).overlay(Capsule().stroke(Palette.surface))
                    Button { gift = true } label: { InstagramIcon(symbol: "gift", size: 24) }.accessibilityLabel("Gift preview")
                }
            }.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 15).background(Palette.commentsBackground).overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.06)).frame(height: 0.5) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.commentsBackground).preferredColorScheme(.dark)
            .onAppear { social.prepareComments(for: post) }
            .onDisappear { focused = false; KeyboardDismissal.dismiss() }
            .lightFeedback(trigger: social.commentList(for: post).count)
            .alert("Gifts", isPresented: $gift) { Button("OK", role: .cancel) {} } message: { Text("Gifts are a design preview; no payment is made.") }
            .alert("Comments", isPresented: $info) { Button("OK", role: .cancel) {} } message: { Text("Comments and likes in this preview are stored on this device only.") }
    }
    private func row(_ comment: PreviewComment) -> some View {
        let liked = comment.isLiked(by: accounts.current.username)
        return HStack(alignment: .top, spacing: 9) {
            AccountAvatar(profile: accounts.profile(for: comment.username), size: 31)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) { Text(comment.username).fontWeight(.semibold); Text(comment.age).foregroundStyle(Palette.muted) }.font(.system(size: 12))
                LinkedText(value: comment.text, beforeOpen: onClose).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                if comment.pinned == true { Label("Pinned", systemImage: "pin.fill").font(.system(size: 10)).foregroundStyle(Palette.muted) }
                Button("Reply") { draft = "@" + comment.username + " "; focused = true }.font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
            VStack(spacing: 1) {
                Button { social.likeComment(comment.id, post: post) } label: {
                    InstagramIcon(symbol: liked ? "heart.fill" : "heart", size: 17).frame(width: 30, height: 30).contentShape(Rectangle()).foregroundStyle(liked ? .red : Palette.muted)
                }.accessibilityLabel(liked ? "Unlike comment locally" : "Like comment locally")
                if comment.likes > 0 { Text(FeedNumber.compact(comment.likes)).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Palette.muted).accessibilityLabel(String(comment.likes) + " likes") }
            }.padding(.top, 13).frame(width: 28)
        }.contextMenu {
            Button(comment.pinned == true ? "Unpin from Post" : "Pin Below Post", systemImage: comment.pinned == true ? "pin.slash" : "pin") {
                social.setCommentPinned(comment.id, post: post, pinned: comment.pinned != true)
            }
        }
    }
}
#Preview("Comments") { CommentsSheet(post: 1).environmentObject(AccountStore()).environmentObject(PreviewSocialStore()).environmentObject(PreviewRouter()) }
