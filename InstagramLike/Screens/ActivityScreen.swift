import SwiftUI

struct ActivityScreen: View {
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var router: PreviewRouter
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var social: PreviewSocialStore
    @State private var showAccounts = false
    @State private var filter = "All"
    private let filters = ["All", "People you follow", "Comments", "Professional"]
    @ObservedObject private var studio = PreviewStudio.shared
    private var sections: [(String, [StudioActivity])] {
        let calendar = Calendar.current
        let active = studio.activities(for: accounts.current.username)
        return ["Today", "Yesterday", "Last 30 days", "Older"].compactMap { title in
            let entries = active.filter { item in
                let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: item.date), to: calendar.startOfDay(for: Date())).day ?? 0
                return title == "Today" ? days <= 0 : title == "Yesterday" ? days == 1 : title == "Last 30 days" ? (2...30).contains(days) : days > 30
            }
            return entries.isEmpty ? nil : (title, entries)
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                GlassCircleButton(symbol: "chevron.left", label: "Back") { dismiss() }
                Button { showAccounts = true } label: {
                    HStack(spacing: 5) {
                        Text(accounts.current.username).font(.system(size: 23, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                        if accounts.current.verified { VerificationBadge(size: 17) }
                        InstagramIcon(symbol: "chevron.down", size: 12)
                        if social.hasOtherUnread(accounts.profiles, excluding: accounts.current.username) {
                            Circle().fill(Palette.notification).frame(width: 7, height: 7)
                        }
                    }
                }.buttonStyle(.plain).accessibilityLabel("Switch accounts")
                Spacer()
            }.padding(.horizontal, 16).padding(.vertical, 8)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(filters, id: \.self) { item in
                        Button { filter = item } label: {
                            Text(item).font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 15).frame(height: 33)
                                .background(filter == item ? .white : Palette.surface, in: RoundedRectangle(cornerRadius: 8))
                                .foregroundStyle(filter == item ? .black : .white)
                        }.buttonStyle(.plain).accessibilityAddTraits(filter == item ? .isSelected : [])
                    }
                }.padding(.horizontal, 16)
            }.padding(.vertical, 7)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ForEach(sections, id: \.0) { title, items in
                        let visible = items.filter(matchesFilter)
                        if !visible.isEmpty {
                            Text(title).font(.system(size: 16, weight: .bold)).padding(.top, 9)
                            ForEach(visible) { item in row(item) }
                        }
                    }
                    if sections.flatMap(\.1).filter(matchesFilter).isEmpty {
                        ContentUnavailableView("No activity", systemImage: "bubble", description: Text("Follow requests, likes and comments will appear here."))
                    }
                }.padding(16)
            }.scrollIndicators(.hidden).localFeedRefresh()
        }.background(Palette.background).toolbar(.hidden, for: .navigationBar)
            .accountSwitcher(isPresented: $showAccounts)
            .onAppear { studio.markActivityRead(for: accounts.current.username) }

            .selectionFeedback(trigger: filter)
    }
    private func matchesFilter(_ item: StudioActivity) -> Bool {
        switch filter {
        case "People you follow": return studio.follows(item.username, owner: accounts.current.username)
        case "Comments": return item.type == "comment"
        case "Professional": return item.type == "sharedPost"
        default: return true
        }
    }
    private func row(_ item: StudioActivity) -> some View {
        HStack(spacing: 12) {
            Button { router.open(.profile(item.username)) } label: { AccountAvatar(profile: accounts.profile(for: item.username), size: 56) }.buttonStyle(.plain)
            (Text(item.username).fontWeight(.semibold)
             + (accounts.profile(for: item.username)?.verified == true ? Text(" ") + VerificationBadge.inline() : Text(""))
             + Text(" " + item.text)
             + Text(" " + item.date.formatted(.relative(presentation: .named))).foregroundColor(Palette.muted))
                .font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .leading)
            if item.pendingRequest == true {
                VStack(spacing: 5) {
                    Button("Confirm") { studio.resolveRequest(item.id, accept: true) }
                        .buttonStyle(.borderedProminent).tint(Palette.actionBlue)
                    Button("Delete") { studio.resolveRequest(item.id, accept: false) }
                        .buttonStyle(.bordered)
                }.font(.subheadline.weight(.semibold))
            } else if let id = item.postID, let post = studio.visiblePost(id) {
                Button { router.open(.localPost(id)) } label: {
                    MediaThumbnail(content: studio.content(post.mediaIDs.first ?? "photo1")).frame(width: 40, height: 56).clipShape(RoundedRectangle(cornerRadius: 8))
                }.buttonStyle(.plain)
            } else if item.type == "follow" {
                Button("Message") { router.open(.chat(item.username)) }.font(.system(size: 12, weight: .semibold)).padding(.horizontal, 16).padding(.vertical, 9).background(Palette.surface, in: RoundedRectangle(cornerRadius: 8))
            }
        }.frame(minHeight: 58)
    }
}
