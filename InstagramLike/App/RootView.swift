import SwiftUI

enum AppTab: Int, CaseIterable {
    case home, reels, messages, explore, profile
    var label: String { ["Home", "Reels", "Messages", "Explore", "Profile"][rawValue] }
    var symbol: String { ["house", "play.rectangle", "paperplane", "magnifyingglass", "person.crop.circle"][rawValue] }
}
@MainActor private final class PreviewSession: ObservableObject {
    let accounts: AccountStore
    let social: PreviewSocialStore

    init() {
        accounts = AccountStore()
        social = PreviewSocialStore(accounts: accounts)
    }
}

struct RootView: View {
    @StateObject private var session = PreviewSession()

    var body: some View {
        // Measure the top edge outside the navigation stack. Its child safe area
        // can briefly collapse when a keyboard or a pushed chat is dismissed.
        GeometryReader { root in
            PreviewRootContent(accounts: session.accounts, social: session.social,
                               safeArea: root.safeAreaInsets,
                               pageHeight: root.size.height + root.safeAreaInsets.top + root.safeAreaInsets.bottom)
        }
    }
}

private struct PreviewRootContent: View {
    @ObservedObject var accounts: AccountStore
    let social: PreviewSocialStore
    let safeArea: EdgeInsets
    let pageHeight: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab: AppTab = .home
    @State private var toast: String?
    @State private var toastTimer: Task<Void, Never>?
    @StateObject private var router = PreviewRouter()
    @StateObject private var feed = FeedScrollState()
    @StateObject private var comments = CommentPresenter()
    var body: some View {
        NavigationStack(path: $router.path) {
            GeometryReader { window in
                let compact = feed.isCompact(tab)
                let keyboard = safeArea.bottom > 90
                let bottom = keyboard ? CGFloat.zero : safeArea.bottom
                ZStack(alignment: .top) {
                    Palette.background.ignoresSafeArea()
                    ZStack {
                        MainTabPages(selection: $tab, atRoot: router.path.isEmpty && !feed.creating,
                                 commentsVisible: comments.post != nil, safeArea: safeArea, pageHeight: pageHeight,
                                 keyboardInset: keyboard ? safeArea.bottom : 0)
                        .environment(\.scrollOwner, accounts.current.username)
                        .id(accounts.current.username)
                        .transition(reduceMotion ? .identity : .asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)))
                    }.animation(reduceMotion ? nil : Motion.account, value: accounts.current.username)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .overlay(alignment: .bottom) {
                    if !keyboard && !(tab == .explore && feed.searchPresented) {
                        FloatingTabBar(selection: $tab, compact: compact)
                            .padding(.bottom, (bottom > 0 ? 22 : 10) - bottom)
                            .transition(.opacity)
                            .zIndex(10)
                    }
                }
                .overlay(alignment: .top) {
                    if let toast {
                        HStack(spacing: 8) {
                            AccountAvatar(profile: accounts.current, size: 27)
                            Text("Switched to \(toast)").lineLimit(1).font(.system(size: 13, weight: .medium))
                        }
                        .padding(.leading, 9).padding(.trailing, 15).frame(height: 44)
                        .modifier(FloatingGlass()).padding(.horizontal, 55).padding(.top, 3)
                        .transition(.offset(y: -55).combined(with: .opacity))
                        .allowsHitTesting(false)
                    }
                }
            }.toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: PreviewRoute.self) { route in
                RouteScreen(route: route)
            }
        }.fullWidthComments(comments)
            // An import can change the selected username and replace the entire
            // tab hierarchy. Keep the restore result above that boundary.
            .sheet(isPresented: $router.settingsPresented) { InteractionSettingsSheet() }
            .modifier(CreationPresentation(presented: $feed.creating, canSwipe: tab == .home && router.path.isEmpty && comments.post == nil))
            .foregroundStyle(.white).preferredColorScheme(.dark)
            .environment(\.locale, Locale(identifier: "en_US")).environment(\.layoutDirection, .leftToRight).environmentObject(accounts).environmentObject(router).environmentObject(social).environmentObject(feed).environmentObject(comments)
            .onOpenURL { url in
                guard url.scheme == "instagramlike" else { return }
                if url.host == "post", let id = Int(url.lastPathComponent) { router.open(.localPost(id)) }
                else if url.host == "profile" { router.open(.profile(url.lastPathComponent)) }
            }
            .onChange(of: tab) { _, _ in KeyboardDismissal.dismiss() }
            .onChange(of: accounts.current.username, initial: true) { previous, username in
                social.switchInbox(to: username)
                router.path = []
                guard previous != username else { return }
                feed.resetLayout()
                toastTimer?.cancel()
                withAnimation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.13)) { toast = username }
                toastTimer = Task { @MainActor in
                    do { try await Task.sleep(for: .seconds(2.1)) } catch { return }
                    withAnimation(reduceMotion ? nil : .easeIn(duration: 0.19)) { toast = nil }
                }
            }
            .onChange(of: router.path.count) { _, _ in KeyboardDismissal.dismiss() }
            .transaction { transaction in if reduceMotion { transaction.animation = nil; transaction.disablesAnimations = true } }
            .onAppear { PreviewStudio.shared.migrateSamples() }
    }

}
enum Motion {
    static let tab = Animation.timingCurve(0.36, 0.04, 0.19, 1, duration: 0.25)
    static let chrome = Animation.timingCurve(0.19, 0.76, 0.22, 1, duration: 0.28)
    static let account = Animation.timingCurve(0.3, 0, 0.19, 1, duration: 0.36)
    static let search = Animation.timingCurve(0.24, 0.8, 0.25, 1, duration: 0.23)
}

// The capsule moves independently of TabView. A jump across several tabs
// changes the selected page immediately and never plays the intervening reels.
struct FloatingTabBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selection: AppTab
    var compact = false
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @EnvironmentObject private var feed: FeedScrollState
    @State private var dragIndex: Int?
    @State private var showAccounts = false
    @GestureState private var panning = false

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width, 485)
            let length = width * (compact ? 0.756 : 0.9)
            let inset = length * 0.025
            let stride = (length - inset * 2) / CGFloat(AppTab.allCases.count)
            let active = dragIndex ?? selection.rawValue
            let height: CGFloat = compact ? 50 : 60
            let unreadElsewhere = social.hasOtherUnread(accounts.profiles, excluding: accounts.current.username)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.21))
                    .frame(width: stride * 1.14, height: height * 0.83)
                    .scaleEffect(panning ? 1.06 : 1)
                    .offset(x: inset + stride * (CGFloat(active) - 0.07))
                    .animation(reduceMotion ? nil : (panning ? .easeOut(duration: 0.10) : Motion.tab), value: active)
                    .allowsHitTesting(false)
                HStack(spacing: 0) {
                    ForEach(AppTab.allCases, id: \.rawValue) { item in
                        let selected = active == item.rawValue
                        Button { select(item) } label: {
                            let diameter: CGFloat = compact ? 20 : 24
                            Group {
                                if item == .profile {
                                    AccountAvatar(profile: accounts.current, size: diameter)
                                        .overlay(Circle().stroke(.white, lineWidth: selected ? 1.45 : 0).padding(-0.7))
                                } else {
                                    InstagramIcon(symbol: item.symbol + (selected ? ".fill" : ""), size: diameter)
                                }
                            }
                            .overlay(alignment: .bottomTrailing) {
                                if (item == .messages && social.hasUnreadMessages) || (item == .profile && unreadElsewhere) {
                                    Circle().fill(Palette.notification).frame(width: diameter * 0.25, height: diameter * 0.25)
                                        .offset(x: diameter * 0.1, y: diameter * 0.02)
                                }
                            }
                            .frame(width: stride, height: height)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(SubtlePressStyle())
                        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4, maximumDistance: 10).onEnded { _ in
                            if item == .profile && !panning {
                                KeyboardDismissal.dismiss()
                                showAccounts = true
                            }
                        })
                        .accessibilityLabel(item.label)
                        .accessibilityAddTraits(selection == item ? [.isSelected] : [])
                    }
                }.padding(.horizontal, inset)
            }
            .frame(width: length, height: height)
            .modifier(FloatingGlass())
            .contentShape(Capsule())
            .simultaneousGesture(DragGesture(minimumDistance: 9)
                .updating($panning) { _, value, _ in value = true }
                .onChanged { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    dragIndex = max(0, min(4, Int((value.location.x - inset) / max(1, stride))))
                }.onEnded { _ in
                    if let index = dragIndex, let item = AppTab(rawValue: index), item != selection { select(item) }
                    dragIndex = nil
                })
            .onChange(of: panning) { _, isPanning in if !isPanning { dragIndex = nil } }
            .frame(width: proxy.size.width, height: 60)
            .animation(reduceMotion ? nil : Motion.chrome, value: compact)
        }
        .frame(height: 60).selectionFeedback(trigger: selection)
        .accountSwitcher(isPresented: $showAccounts)
    }
    private func select(_ item: AppTab) {
        guard !showAccounts else { return }
        KeyboardDismissal.dismiss()
        guard item == selection else {
            withTransaction(Transaction(animation: nil)) { selection = item }
            return
        }
        feed.setCompact(false, for: item)
        switch item {
        case .home: feed.homeReset &+= 1
        case .reels: feed.reelsReset &+= 1
        case .messages: feed.messagesReset &+= 1
        case .explore: feed.exploreReset &+= 1
        case .profile: feed.profileReset &+= 1
        }
    }
}
private struct FloatingGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(Palette.background.opacity(0.55)), in: .capsule)
        } else {
            content.background(.ultraThinMaterial, in: Capsule())
        }
    }
}
#Preview("Instagram • Full app") { RootView() }
