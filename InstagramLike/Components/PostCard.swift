import SwiftUI

struct PostCard: View {
    let post: DemoPost
    var isActive = true
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var showShare = false
    @State private var visible = false
    @State private var muted = true
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @EnvironmentObject private var router: PreviewRouter
    @EnvironmentObject private var comments: CommentPresenter
    @State private var page = 0
    @State private var showOptions = false
    @State private var openCommentsWhenClosed = false
    @State private var editWhenClosed: Int?
    @State private var showThought = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var owner: String { accounts.current.username }
    private var value: StudioPost? { studio.post(post.id) }
    private var pageCount: Int { max(1, value?.mediaIDs.count ?? post.pageCount) }
    private var liked: Bool { value?.likedBy?.contains(owner) == true }
    private var saved: Bool { studio.isSaved(post.id, by: owner) }
    private var reposted: Bool { value?.repostedBy?.contains(owner) == true }
    private var otherLikes: [String] { value?.likedBy?.filter { $0 != owner } ?? [] }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                author
                Spacer(minLength: 0)
                if studio.showsFollowAction(post.username, owner: accounts.current.username) {
                    Button(studio.followButtonTitle(post.username, owner: accounts.current.username)) { studio.toggleFollowing(post.username, owner: accounts.current.username) }
                        .font(.system(size: 13, weight: .semibold)).padding(.horizontal, 13).padding(.vertical, 7).background(Palette.surface, in: RoundedRectangle(cornerRadius: 7))
                }
                IconButton(symbol: "line.3.horizontal.decrease", label: "Post options") { showOptions = true }
            }.padding(.leading, 7).padding(.trailing, 2).padding(.vertical, 4)
            Group {
                if pageCount > 1 {
                    TabView(selection: $page) {
                        ForEach(0..<pageCount, id: \.self) { index in
                            mediaPage(index).tag(index)
                        }
                    }.tabViewStyle(.page(indexDisplayMode: .never))
                } else { mediaPage(0) }
            }.aspectRatio(post.aspectRatio, contentMode: .fit).clipped()
                .overlay(alignment: .bottomLeading) {
                    HStack(alignment: .bottom, spacing: 12) {
                        if reposted { RepostBadge(profile: accounts.current, thought: value?.repostThoughts?[owner] ?? "") { showThought = true }.transition(.opacity) }
                        PostEngagementBubbles(postID: post.id, excluding: owner)
                    }.padding(14)
                }
                .overlay(alignment: .topTrailing) { if pageCount > 1 { Text("\(page + 1)/\(pageCount)").font(.system(size: 11, weight: .medium)).padding(.horizontal, 9).padding(.vertical, 5).background(.black.opacity(0.65), in: Capsule()).padding(12) } }
            if pageCount > 1 {
                carouselIndicator
            }
            ViewThatFits(in: .horizontal) {
                actionRow(spacing: 13, font: 14, icon: 23)
                actionRow(spacing: 8, font: 13, icon: 22)
                actionRow(spacing: 5, font: 12, icon: 19)
                actionRow(spacing: 4, font: 11, icon: 17)
            }.padding(.horizontal, 12)
            VStack(alignment: .leading, spacing: 7) {
                if !otherLikes.isEmpty {
                    AccountContextLine(prefix: "Liked by", usernames: otherLikes, additionalPeople: (value?.likes ?? post.likes) > otherLikes.count)
                }
                if !post.caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ExpandableCaption(value: post.caption, author: post.username)
                }
                ForEach(social.commentList(for: post.id).filter { $0.pinned == true }) { comment in
                    let liked = comment.isLiked(by: owner)
                    HStack(alignment: .top, spacing: 8) {
                        LinkedText(value: comment.text, author: comment.username).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button { social.likeComment(comment.id, post: post.id) } label: {
                            InstagramIcon(symbol: liked ? "heart.fill" : "heart", size: 14).foregroundStyle(liked ? .red : Palette.muted).frame(width: 26, height: 24)
                        }.buttonStyle(.plain).accessibilityLabel(liked ? "Unlike pinned comment" : "Like pinned comment")
                    }.contextMenu { Button("Unpin from Post", systemImage: "pin.slash") { social.setCommentPinned(comment.id, post: post.id, pinned: false) } }
                }
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let value = studio.post(post.id)
                    let date = PostDateLabel.text(date: value?.publishedAt, style: value?.dateStyle, custom: value?.customDateLabel, now: context.date)
                    if !date.isEmpty { Text(date).font(.system(size: 12)).foregroundStyle(Palette.muted) }
                }
            }.font(.system(size: 14)).padding(.horizontal, 12).padding(.bottom, 18)
        }.playbackVisibility($visible)
        .fullScreenCover(isPresented: $showOptions, onDismiss: {
            // The options panel belongs to a lazy row. Present the editor from
            // the stable navigation stack after the panel has closed.
            if let id = editWhenClosed {
                editWhenClosed = nil
                router.open(.editPost(id))
            } else if openCommentsWhenClosed {
                openCommentsWhenClosed = false
                comments.show(post.id)
            }
        }) {
            PostOptionsSheet(authorUsername: post.username, postID: post.id,
                             editPost: { editWhenClosed = $0.id }, openComments: { openCommentsWhenClosed = true })
        }
        .fullScreenCover(isPresented: $showShare) { PreviewShareSheet(post: post) }
        .sheet(isPresented: $showThought) { RepostThoughtSheet(postID: post.id, owner: owner) }
        .onChange(of: value?.mediaIDs) { _, _ in page = 0 }
        .onChange(of: pageCount) { _, count in page = min(page, count - 1) }
        .lightFeedback(trigger: liked).lightFeedback(trigger: saved).lightFeedback(trigger: reposted)
        .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8), value: liked)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: reposted)
    }
    private var author: some View {
        let profile = accounts.profile(for: post.username)
        return Button { router.open(.profile(post.username)) } label: {
            HStack(spacing: 6) {
                AccountAvatar(profile: profile, size: 32)
                    .frame(width: 40, height: 40)
                    .overlay {
                        if studio.storyEnabled(post.username) {
                            let close = studio.posts(at: "story", username: post.username).first?.closeFriendsOnly == true
                            Circle().strokeBorder(close ? AnyShapeStyle(Palette.closeFriends) : AnyShapeStyle(Palette.story), lineWidth: 1.7)
                        }
                    }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text(post.username).font(.system(size: 14, weight: .semibold))
                            .lineLimit(1).minimumScaleFactor(0.82)
                        if profile?.verified == true { VerificationBadge(size: 12) }
                    }
                    if post.closeFriendsOnly {
                        Label("Close Friends", systemImage: "star.fill").font(.system(size: 10.5)).foregroundStyle(Palette.closeFriends)
                    }
                    if !post.location.isEmpty && (!post.location.hasPrefix("Original audio") || value?.type == "reel" || value?.mediaIDs.first.flatMap({ studio.media($0) })?.kind == "video") {
                        HStack(spacing: 4) {
                            if post.location.hasPrefix("Original audio") { Image(systemName: "music.note").font(.system(size: 10, weight: .semibold)) }
                            Text(post.location).font(.system(size: 11.5)).lineLimit(1)
                        }.foregroundStyle(.white.opacity(0.9))
                    }
                }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Open @" + post.username)
    }
    private var carouselIndicator: some View {
        let count = pageCount
        let first = max(0, min(page - 3, count - 7))
        let end = min(first + 7, count)
        return HStack(spacing: 4) {
            ForEach(first..<end, id: \.self) { index in
                let edge = (index == first && first > 0) || (index == end - 1 && end < count)
                Circle().fill(index == page ? Color(red: 0.32, green: 0.43, blue: 1) : Color.gray.opacity(0.52))
                    .frame(width: 5, height: 5).scaleEffect(edge ? 0.62 : 1)
            }
        }
        .frame(maxWidth: .infinity).padding(.top, 10).padding(.bottom, 4)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: page)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Item \(page + 1) of \(count)")
        .accessibilityAdjustableAction { direction in
            page = min(count - 1, max(0, page + (direction == .increment ? 1 : -1)))
        }
    }
    private func actionRow(spacing: CGFloat, font: CGFloat, icon: CGFloat) -> some View {
        HStack(spacing: spacing) {
            metricButton(symbol: liked ? "heart.fill" : "heart", count: value?.likes ?? post.likes, label: liked ? "Unlike" : "Like", font: font, icon: icon, color: liked ? .red : .white) {
                studio.setEngagement(.like, active: !liked, postID: post.id, by: owner)
            }
            metricButton(symbol: "bubble", count: social.commentTotal(post.id, configured: post.commentCount), label: "Comments", font: font, icon: icon) { comments.show(post.id) }
            metricButton(symbol: reposted ? "repost.checked" : "arrow.2.squarepath", count: value?.reposts ?? post.reposts, label: reposted ? "Remove repost" : "Repost", font: font, icon: icon) {
                studio.setEngagement(.repost, active: !reposted, postID: post.id, by: owner)
            }
            metricButton(symbol: "paperplane", count: post.shares, label: "Share post", font: font, icon: icon) { showShare = true }
            Spacer(minLength: 0)
            IconButton(symbol: saved ? "bookmark.fill" : "bookmark", label: saved ? "Unsave" : "Save") {
                studio.toggleSaved(post.id, by: owner)
            }
        }
    }
    private func metricButton(symbol: String, count: Int, label: String, font: CGFloat, icon: CGFloat, color: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: icon < 19 ? 3 : 5) {
                InstagramIcon(symbol: symbol, size: icon).foregroundStyle(color)
                if count > 0 {
                    Text(FeedNumber.engagement(count)).font(.system(size: font, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.76).fixedSize(horizontal: icon >= 19, vertical: true)
                }
            }.frame(minWidth: count == 0 ? 30 : nil, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(SubtlePressStyle()).accessibilityLabel(label).accessibilityValue(String(count))
    }
    private func mediaPage(_ index: Int) -> some View {
        let custom = studio.post(post.id)
        let content = custom.flatMap { $0.mediaIDs.indices.contains(index) ? studio.content($0.mediaIDs[index]) : nil } ?? (index == 0 ? post.media : SampleMedia.photo(post.id + index - 1))
        return MediaView(content: content, isActive: isActive && visible && page == index && !showShare && !showOptions && !showThought && comments.post == nil, isMuted: muted)
            .id(custom?.mediaIDs.indices.contains(index) == true ? custom?.mediaIDs[index] : nil)
            .doubleTapLike { studio.setEngagement(.like, active: true, postID: post.id, by: owner) }
            .overlay(alignment: .bottomTrailing) {
                if case .localVideo = content {
                    Button { muted.toggle() } label: {
                        Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 13)).frame(width: 30, height: 30).background(.black.opacity(0.55), in: Circle())
                    }.buttonStyle(.plain).accessibilityLabel(muted ? "Unmute video" : "Mute video").padding(12)
                }
            }
    }

}

struct AccountContextLine: View {
    let prefix: String
    let usernames: [String]
    var maximumNames = 1
    var avatarSize: CGFloat = 19
    var countOthers = false
    var additionalPeople = false
    @EnvironmentObject private var accounts: AccountStore
    private var unique: [String] { var seen = Set<String>(); return usernames.filter { seen.insert($0).inserted } }
    private var line: AttributedString {
        var result = AttributedString(prefix + " ")
        let shown = Array(unique.prefix(maximumNames))
        for (index, username) in shown.enumerated() {
            if index > 0 { result += AttributedString(", ") }
            var name = AttributedString(username)
            name.font = .system(size: 13, weight: .semibold); name.foregroundColor = .white
            name.link = URL(string: "instagramlike://profile/" + username)
            result += name
        }
        let remaining = unique.count - shown.count
        if remaining > 0 || additionalPeople {
            result += AttributedString(countOthers ? " and \(remaining) " + (remaining == 1 ? "other" : "others") : " and others")
        }
        return result
    }
    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: -avatarSize * 0.3) {
                ForEach(Array(unique.prefix(3)), id: \.self) { username in
                    LinkedAvatar(username: username, size: avatarSize)
                }
            }
            LinkedText(value: "", richText: line).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }.font(.system(size: 13))
    }
}
private struct LinkedAvatar: View {
    let username: String
    let size: CGFloat
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var router: PreviewRouter
    var body: some View {
        Button { router.open(.profile(username)) } label: {
            AccountAvatar(profile: accounts.profile(for: username), size: size).overlay(Circle().stroke(Palette.background, lineWidth: 1.5))
        }.buttonStyle(.plain).accessibilityLabel("Open @" + username)
    }
}
struct PostEngagementBubbles: View {
    let postID: Int
    var excluding: String? = nil
    @ObservedObject private var studio = PreviewStudio.shared
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var router: PreviewRouter
    private var entries: [(username: String, repost: Bool)] {
        guard let post = studio.post(postID) else { return [] }
        var seen = Set<String>()
        let all = (post.repostedBy ?? []).map { (username: $0, repost: true) } + (post.likedBy ?? []).map { (username: $0, repost: false) }
        return Array(all.filter { $0.username != excluding && seen.insert($0.username).inserted }.prefix(3))
    }
    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            ForEach(Array(entries.enumerated()), id: \.element.username) { index, entry in
                Button { router.open(.profile(entry.username)) } label: {
                    AccountAvatar(profile: accounts.profile(for: entry.username), size: 40)
                        .overlay(Circle().stroke(.white.opacity(0.15), lineWidth: 1))
                        .overlay(alignment: .bottomTrailing) {
                            if entry.repost {
                                InstagramIcon(symbol: "arrow.2.squarepath", size: 13).foregroundStyle(.white).frame(width: 21, height: 21)
                                    .background(Color(red: 0.53, green: 0.18, blue: 1), in: Circle()).offset(x: 4, y: 3)
                            } else {
                                Image(systemName: "heart.fill").font(.system(size: 19)).foregroundStyle(LinearGradient(colors: [.pink, .red, .orange], startPoint: .top, endPoint: .bottom)).offset(x: 4, y: 3)
                            }
                        }
                }.buttonStyle(SubtlePressStyle()).offset(y: index % 2 == 1 ? -7 : 0)
                    .accessibilityLabel(entry.username + (entry.repost ? " reposted this post" : " liked this post"))
            }
        }
    }
}
