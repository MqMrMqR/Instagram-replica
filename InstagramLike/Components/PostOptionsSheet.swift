import SwiftUI

struct PostOptionsSheet: View {
    let authorUsername: String
    var postID: Int?
    var openComments: (() -> Void)?
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var editing: StudioPost?
    @State private var selectedNote: NoteSelection?
    @State private var viewingAuthor = false
    private var owner: String { accounts.current.username }
    private var post: StudioPost? { postID.flatMap { studio.post($0) } }

    var body: some View {
        // Keep one presentation for the entire edit. A second sheet can be
        // dismissed together with the options panel during a feed layout change.
        if let editing {
            NavigationStack {
                StudioPostEditor(post: editing, username: editing.username, onClose: { dismiss() })
            }.preferredColorScheme(.dark)
        } else {
            options
        }
    }

    private var options: some View {
        EdgePanel(height: post == nil ? 222 : openComments == nil ? 346 : 396) {
            ScrollView {
                VStack(spacing: 10) {
                    Button { viewingAuthor = true } label: {
                        HStack(spacing: 12) {
                            AccountAvatar(profile: accounts.profile(for: authorUsername), size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(authorUsername).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                                Text("View profile").font(.system(size: 13)).foregroundStyle(Palette.muted)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").foregroundStyle(Palette.muted)
                        }.padding(.horizontal, 16).frame(height: 62).contentShape(Rectangle())
                            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                    VStack(spacing: 0) {
                        if let post {
                            let saved = studio.isSaved(post.id, by: owner)
                            let reposted = post.repostedBy?.contains(owner) == true
                            row(saved ? "Remove from saved" : "Save", saved ? "bookmark.fill" : "bookmark") {
                                studio.toggleSaved(post.id, by: owner)
                                dismiss()
                            }
                            Divider()
                            row(reposted ? "Remove repost" : "Repost", reposted ? "repost.checked" : "arrow.2.squarepath") {
                                studio.setEngagement(.repost, active: !reposted, postID: post.id, by: owner)
                                dismiss()
                            }
                            Divider()
                            if let openComments {
                                row("Comments", "bubble") { openComments(); dismiss() }
                                Divider()
                            }
                            if studio.state.enabled {
                                row(post.type == "reel" ? "Edit reel" : "Edit post", "pencil") { editing = post }
                                Divider()
                            }
                        }
                        row(social.note(for: authorUsername).isEmpty ? "Add a note for this account" : "View account note", "text.bubble") {
                            selectedNote = social.selectNote(authorUsername)
                        }
                    }.background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                    Text("Changes stay in this local preview.").font(.caption).foregroundStyle(Palette.muted)
                }.padding(.horizontal, 16).padding(.vertical, 9)
            }.scrollIndicators(.hidden)
        }
        .preferredColorScheme(.dark).foregroundStyle(.white)
        .sheet(item: $selectedNote) { InboxNoteEditor(selection: $0) }
        .fullScreenCover(isPresented: $viewingAuthor) { LocalProfileHost(username: authorUsername) }
        .accessibilityAction(.escape) { dismiss() }
    }

    private func row(_ title: String, _ symbol: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 15) {
                InstagramIcon(symbol: symbol, size: 22).frame(width: 26)
                Text(title).font(.system(size: 15.5)).frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.horizontal, 17).frame(minHeight: 49).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
