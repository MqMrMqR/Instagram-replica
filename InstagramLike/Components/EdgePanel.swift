import SwiftUI
import UIKit

// A transparent full-screen presentation avoids iOS 26's inset floating-sheet margins.
struct EdgePanel<Content: View>: View {
    var height: CGFloat
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { KeyboardDismissal.dismiss(); dismiss() }
                VStack(spacing: 0) {
                    Capsule().fill(Palette.muted).frame(width: 34, height: 2).padding(.top, 14).padding(.bottom, 13)
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                        .gesture(DragGesture().onEnded { if $0.translation.height > 55 { dismiss() } })
                    content().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }.padding(.bottom, max(12, geometry.safeAreaInsets.bottom))
                    .frame(width: geometry.size.width, height: min(height + geometry.safeAreaInsets.bottom, geometry.size.height))
                    .background(Palette.commentsBackground)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 27, topTrailingRadius: 27))
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.ignoresSafeArea(.container).presentationBackground(.clear).preferredColorScheme(.dark).foregroundStyle(.white)
    }
}
struct PreviewShareSheet: View {
    let post: DemoPost
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selected: Set<String> = []
    @State private var note = ""
    @State private var copied = false
    @State private var storyAdded = false
    @ObservedObject private var studio = PreviewStudio.shared
    private var contacts: [PreviewContact] {
        let names = Set(PreviewContact.examples.map(\.username) + accounts.savedProfiles.map(\.username) + Array(social.conversations.keys))
        return names.sorted().map(PreviewContact.find).filter { contact in
            if post.closeFriendsOnly && !studio.canViewCloseFriends(of: post.username, as: contact.username) { return false }
            return query.isEmpty || (contact.username + " " + (accounts.profile(for: contact.username)?.name ?? contact.name)).localizedCaseInsensitiveContains(query)
        }
    }
    var body: some View {
        EdgePanel(height: 490) {
            VStack(spacing: 14) {
                HStack(spacing: 9) {
                    HStack { InstagramIcon(symbol: "magnifyingglass", size: 20).foregroundStyle(Palette.muted); TextField("Search", text: $query).textInputAutocapitalization(.never).autocorrectionDisabled() }
                        .padding(.horizontal, 14).frame(height: 44).background(Palette.surface, in: Capsule())
                    IconButton(symbol: "person.2.badge.plus", label: "Select recipients") { selected = Set(contacts.prefix(3).map(\.username)) }
                }.padding(.horizontal, 14)
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), alignment: .center, spacing: 16) {
                        ForEach(contacts) { contact in
                            Button {
                                if selected.contains(contact.username) { selected.remove(contact.username) } else { selected.insert(contact.username) }
                            } label: {
                                VStack(spacing: 9) {
                                    AccountAvatar(profile: accounts.profile(for: contact.username), size: 72)
                                        .overlay(alignment: .bottomTrailing) { if selected.contains(contact.username) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .blue).font(.system(size: 23)) } }
                                    Text(accounts.profile(for: contact.username)?.name ?? contact.name).font(.system(size: 12)).multilineTextAlignment(.center).lineLimit(2).frame(height: 30)
                                }.frame(maxWidth: .infinity).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 12).padding(.top, 8)
                }.scrollDismissesKeyboard(.interactively)
                if selected.isEmpty && post.closeFriendsOnly {
                    Label("Only the author and their close friends can view this.", systemImage: "star.fill")
                        .font(.footnote).foregroundStyle(Palette.muted).padding()
                } else if selected.isEmpty { externalActions }
                else {
                    VStack(spacing: 9) {
                        TextField("Add a message…", text: $note).padding(12).background(Palette.surface, in: Capsule())
                        Button("Send (\(selected.count))") {
                            for name in selected.sorted() { social.sharePost(post, to: name); if !note.isEmpty { social.send(note, to: name) } }
                            dismiss()
                        }.fontWeight(.semibold).frame(maxWidth: .infinity).padding(13).background(Palette.verifiedBlue, in: Capsule())
                    }.padding(.horizontal, 16)
                }
            }
        }
    }
    private var externalActions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 16) {
                footerAction(storyAdded ? "Added" : "Add to story", symbol: "plus.circle") {
                    let id = studio.mediaID(for: post.media) ?? "photo1"
                    let value = StudioPost(id: studio.nextPostID(), username: accounts.current.username, caption: post.caption, mediaIDs: [id], placements: ["story"])
                    studio.save(value); var prefs = studio.preferences(accounts.current.username); prefs.hasStory = true; prefs.storyCustomized = true; studio.setPreferences(prefs, for: accounts.current.username); storyAdded = true
                }
                ForEach(["WhatsApp", "WhatsApp Status"], id: \.self) { title in
                    ShareLink(item: "@\(post.username)\n\(post.caption)") {
                        VStack(spacing: 9) { Image(systemName: title == "WhatsApp" ? "phone.bubble" : "circle.dashed.inset.filled").font(.system(size: 26)).frame(width: 62, height: 62).background(Color.green, in: Circle()); Text(title).font(.system(size: 11)).multilineTextAlignment(.center).frame(width: 78) }
                    }.accessibilityHint("Choose WhatsApp in the system share menu")
                }
                ShareLink(item: "@\(post.username)\n\(post.caption)") {
                    VStack(spacing: 9) { Image(systemName: "square.and.arrow.up").font(.system(size: 25)).frame(width: 62, height: 62).background(Palette.surface, in: Circle()); Text("Share to…").font(.system(size: 11)) }
                }
                footerAction(copied ? "Copied" : post.id == 0 ? "Copy profile" : "Copy link", symbol: "link") {
                    UIPasteboard.general.string = post.id == 0 ? "instagramlike://profile/\(post.username)" : "instagramlike://post/\(post.id)"; copied = true
                }
            }.padding(.horizontal, 16).padding(.top, 15).padding(.bottom, 4)
        }.overlay(alignment: .top) { Divider() }
    }
    private func footerAction(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { VStack(spacing: 9) { InstagramIcon(symbol: symbol, size: 25).frame(width: 62, height: 62).background(Palette.surface, in: Circle()); Text(title).font(.system(size: 11)).frame(width: 85) } }.buttonStyle(.plain)
    }
}
