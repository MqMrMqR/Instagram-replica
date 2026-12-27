import SwiftUI

struct ConnectionsScreen: View {
    @State var selection: Int
    var username: String? = nil
    @ObservedObject private var studio = PreviewStudio.shared
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var router: PreviewRouter
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var reversed = false
    @State private var panel: String?
    private var owner: String { username ?? accounts.current.username }
    private var isOwn: Bool { owner == accounts.current.username }
    private var tabs: [(Int, String)] {
        let counts = accounts.profile(for: owner).map { studio.counts($0) } ?? studio.localCounts(owner)
        let followers = "\(FeedNumber.engagement(counts.followers)) \(isOwn ? "followers" : "Followers")"
        let following = "\(FeedNumber.engagement(counts.following)) \(isOwn ? "following" : "Following")"
        if isOwn { return [(0, followers), (1, following), (2, "Subscriptions"), (3, "Flagged")] }
        let mutual = studio.connectionHandles(username: owner, selection: 2, viewer: accounts.current.username).count
        return [(2, "\(mutual) Mutual"), (0, followers), (1, following), (3, "For you")]
    }
    private var visible: [String] {
        let source = studio.connectionHandles(username: owner, selection: selection, viewer: accounts.current.username)
        var seen = Set<String>()
        let values = source.filter { name in
            let profile = accounts.profile(for: name)
            return seen.insert(name).inserted && (query.isEmpty || (name + " " + (profile?.name ?? "")).localizedCaseInsensitiveContains(query))
        }
        return reversed ? values.reversed() : values
    }
    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(tabs, id: \.0) { item in
                        Button { selection = item.0 } label: {
                            Text(item.1).font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(selection == item.0 ? .white : Palette.muted)
                                .padding(.horizontal, 14).frame(height: 46)
                                .overlay(alignment: .bottom) { Rectangle().fill(selection == item.0 ? .white : .clear).frame(height: 1.5) }
                        }.buttonStyle(.plain).id(item.0)
                    }
                }
            }.overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.07)).frame(height: 0.5) }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if isOwn || selection != 3 { search }
                    if isOwn && selection == 1 { categories }
                    if selection < 2 {
                        HStack {
                            Text("Sort by ") + Text(reversed ? "Latest" : "Default").fontWeight(.semibold)
                            Spacer()
                            Button { reversed.toggle() } label: { InstagramIcon(symbol: "arrow.up.arrow.down", size: 23).frame(width: 40, height: 44) }.accessibilityLabel("Change sort order")
                        }.font(.system(size: 15)).padding(.horizontal, 16).padding(.vertical, 8)
                    }
                    ForEach(visible, id: \.self) { connectionRow($0) }
                    if visible.isEmpty {
                        ContentUnavailableView(emptyTitle, systemImage: "person.2")
                    }
                }.padding(.bottom, 20)
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        }.background(Palette.background).toolbar(.hidden, for: .navigationBar)

            .sheet(isPresented: Binding(get: { panel != nil }, set: { if !$0 { panel = nil } })) {
                DemoSheet(title: panel ?? "", message: "Manage saved connections in Settings → Accounts. Changes apply to this preview.")
            }
    }
    private var emptyTitle: String {
        if isOwn && selection == 2 { return "No subscriptions" }
        if isOwn && selection == 3 { return "No flagged accounts" }
        return "No accounts yet"
    }
    private var header: some View {
        ZStack {
            Text(owner).font(.system(size: 17, weight: .semibold)).lineLimit(1).padding(.horizontal, 65)
            HStack {
                if isOwn { GlassCircleButton(symbol: "chevron.left", label: "Back") { dismiss() } }
                else { IconButton(symbol: "chevron.left", label: "Back") { dismiss() } }
                Spacer()
                if isOwn { GlassCircleButton(symbol: "person.badge.plus", label: "Discover people") { panel = "Discover people" } }
            }
        }.frame(height: 52).padding(.horizontal, 16).padding(.bottom, 6)
    }
    private var search: some View {
        HStack(spacing: 10) {
            InstagramIcon(symbol: "magnifyingglass", size: 20).foregroundStyle(Palette.muted)
            TextField("Search", text: $query).autocorrectionDisabled()
        }.padding(.horizontal, 16).frame(height: 44).background(Palette.surface, in: Capsule()).padding(.horizontal, 14).padding(.vertical, 11)
    }
    private var categories: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Categories").font(.system(size: 16, weight: .semibold))
            ForEach(["Least interacted with", "Most shown in feed"], id: \.self) { title in
                Button { panel = title } label: {
                    HStack(spacing: 14) {
                        AvatarView(size: 50)
                        Text(title).font(.system(size: 14, weight: .semibold))
                        Spacer()
                    }
                }.buttonStyle(.plain)
            }
            Divider().overlay(.white.opacity(0.06))
        }.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
    }
    private func connectionRow(_ name: String) -> some View {
        let profile = accounts.profile(for: name)
        let following = studio.follows(name, owner: accounts.current.username)
        let messageAction = isOwn && (selection == 1 || following)
        let actionTitle = messageAction ? "Message" : following ? "Following" : studio.followButtonTitle(name, owner: accounts.current.username)
        return HStack(spacing: 12) {
            Button { router.open(.profile(name)) } label: {
                HStack(spacing: 12) {
                    AccountAvatar(profile: profile, size: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 3) {
                            Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                            if profile?.verified == true { VerificationBadge(size: 13) }
                        }
                        if let displayName = profile?.name, !displayName.isEmpty {
                            Text(displayName).font(.system(size: 14)).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if name != accounts.current.username {
                Button {
                    if messageAction { router.open(.chat(name)) }
                    else { studio.toggleFollowing(name, owner: accounts.current.username) }
                } label: {
                    Text(actionTitle).font(.system(size: 14, weight: .semibold)).frame(width: 104, height: 32)
                        .background(messageAction || following ? Palette.surface : Color(red: 0.28, green: 0.35, blue: 1), in: RoundedRectangle(cornerRadius: 8))
                }.buttonStyle(.plain)
            }
            if isOwn {
                Button { panel = name } label: { InstagramIcon(symbol: "ellipsis", size: 19).frame(width: 24, height: 44) }.buttonStyle(.plain).accessibilityLabel("Account options")
            }
        }.padding(.horizontal, 16).padding(.vertical, 8)
    }
}
#Preview("Connections") { NavigationStack { ConnectionsScreen(selection: 0) }.environmentObject(AccountStore()).environmentObject(PreviewRouter()).preferredColorScheme(.dark) }
