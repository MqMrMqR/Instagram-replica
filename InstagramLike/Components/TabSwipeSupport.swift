import SwiftUI
import Combine

// Native page navigation handles horizontal swipes without installing a competing drag
// gesture over the vertical scroll views in Home, Reels, and Messages.
struct MainTabPages: View {
    @Binding var selection: AppTab
    var atRoot: Bool
    var commentsVisible: Bool
    let safeArea: EdgeInsets
    let pageHeight: CGFloat
    let keyboardInset: CGFloat
    var body: some View {
        GeometryReader { viewport in
            // Expand from the safe rectangle explicitly. Centering a pager
            // across unequal insets shifts its origin when the keyboard moves.
            let top = safeArea.top
            let size = CGSize(width: viewport.size.width,
                              height: pageHeight)
            TabView(selection: $selection) {
                page(size) {
                    HomeScreen(isActive: selection == .home && atRoot && !commentsVisible, headerInset: top)
                }.tag(AppTab.home)
                page(size) {
                    ReelsScreen(isActive: selection == .reels && atRoot, headerInset: top)
                }.tag(AppTab.reels)
                page(size) {
                    MessagesScreen(isActive: selection == .messages)
                        .padding(.top, top).padding(.bottom, selection == .messages ? keyboardInset : 0)
                }.tag(AppTab.messages)
                page(size) {
                    ExploreScreen(headerInset: top)
                        .padding(.bottom, selection == .explore ? keyboardInset : 0)
                }.tag(AppTab.explore)
                page(size) { ProfileScreen().padding(.top, top) }.tag(AppTab.profile)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(width: size.width, height: size.height)
            .offset(y: -top)
        }
    }

    // Size all pages from the same stationary viewport. Neither the scrolling
    // content nor a transitioning page's global origin determines its inset.
    private func page<Content: View>(_ size: CGSize, @ViewBuilder content: () -> Content) -> some View {
        content().frame(width: size.width, height: size.height, alignment: .top).clipped()
    }
}

// Accumulate travel, not instantaneous velocity. This avoids flutter on a
// stationary finger and avoids publishing a view update for every scroll tick.
final class ScrollChromeTracker {
    private var anchor: CGFloat = 0
    private var hidden = false

    func update(offset: CGFloat, limit: CGFloat) -> Bool {
        let range = max(0, limit)
        let distance = min(range, max(0, offset))
        let threshold = min(34, max(4, range * 0.55))
        if distance < min(12, threshold * 0.4) {
            hidden = false
            anchor = distance
        } else if hidden {
            // Elastic overscroll at the bottom must not count as a reversal.
            anchor = max(min(anchor, range), distance)
            if anchor - distance > min(21, threshold * 0.75) {
                hidden = false
                anchor = distance
            }
        } else {
            anchor = min(anchor, distance)
            if distance > threshold && distance - anchor > min(17, threshold * 0.55) {
                hidden = true
                anchor = distance
            }
        }
        return hidden
    }
}

private struct ScrollReading: Equatable {
    let offset: CGFloat
    let limit: CGFloat
}

private struct ScrollOwnerKey: EnvironmentKey {
    static let defaultValue = ""
}

extension EnvironmentValues {
    var scrollOwner: String {
        get { self[ScrollOwnerKey.self] }
        set { self[ScrollOwnerKey.self] = newValue }
    }
}

private struct DockScrollModifier: ViewModifier {
    @Environment(\.scrollOwner) private var owner
    @EnvironmentObject private var accounts: AccountStore
    let tab: AppTab
    var raised: Binding<Bool>?
    @EnvironmentObject private var feed: FeedScrollState
    @State private var tracker = ScrollChromeTracker()

    func body(content: Content) -> some View {
        content.modifier(DockScrollReader(initial: feed.position(tab, for: owner), update: update))
    }

    private func update(_ reading: ScrollReading) {
        guard accounts.current.username == owner else { return }
        if reading.limit > 0 {
            feed.remember(min(reading.limit, reading.offset), in: tab, for: owner)
        }
        feed.setCompact(tracker.update(offset: reading.offset, limit: reading.limit), for: tab)
        if let raised, raised.wrappedValue != (reading.offset > 14) {
            raised.wrappedValue = reading.offset > 14
        }
    }
}

// One observer per page, including List on iOS 17. Individual rows can
// leave the window without releasing the current scroll position.
private struct DockScrollReader: ViewModifier {
    let initial: CGFloat
    let update: (ScrollReading) -> Void
    @StateObject private var observation = DockObservation()

    func body(content: Content) -> some View {
        content.environmentObject(observation)
            .environment(\.initialOffset, initial)
            .onReceive(observation.readings.removeDuplicates(), perform: update)
    }
}

private struct InitialOffsetKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private extension EnvironmentValues {
    var initialOffset: CGFloat {
        get { self[InitialOffsetKey.self] }
        set { self[InitialOffsetKey.self] = newValue }
    }
}

private final class DockObservation: ObservableObject {
    let readings = PassthroughSubject<ScrollReading, Never>()
    private weak var scroll: UIScrollView?
    private var token: NSKeyValueObservation?

    func connect(_ view: UIView, initial: CGFloat) {
        var ancestor = view.superview
        while let parent = ancestor, !(parent is UIScrollView) { ancestor = parent.superview }
        guard let found = ancestor as? UIScrollView, found !== scroll else { return }
        scroll = found
        // Wait for layout, then apply a bookmark once. Never fight a drag or
        // repeatedly jump to an obsolete offset as a lazy stack measures rows.
        DispatchQueue.main.async { [weak self, weak found] in
            guard let self, let found, self.scroll === found else { return }
            if initial > 0, !found.isTracking, !found.isDecelerating {
                found.layoutIfNeeded()
                let inset = found.adjustedContentInset
                let limit = found.contentSize.height + inset.top + inset.bottom - found.bounds.height
                if limit > 0 {
                    found.setContentOffset(CGPoint(x: found.contentOffset.x, y: min(initial, limit) - inset.top), animated: false)
                }
            }
            self.token = found.observe(\.contentOffset, options: [.initial, .new]) { [weak self] source, _ in
                DispatchQueue.main.async { [weak self, weak source] in
                    guard let self, let source, source === self.scroll, source.window != nil else { return }
                    let insets = source.adjustedContentInset
                    self.readings.send(ScrollReading(offset: source.contentOffset.y + insets.top,
                        limit: source.contentSize.height + insets.top + insets.bottom - source.bounds.height))
                }
            }
        }
    }
}

private struct DockMarker: UIViewRepresentable {
    @Environment(\.initialOffset) private var initial
    @EnvironmentObject private var observation: DockObservation

    final class Marker: UIView {
        var initial: CGFloat = 0
        weak var observation: DockObservation?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { observation?.connect(self, initial: initial) }
        }
    }

    func makeUIView(context: Context) -> Marker {
        let marker = Marker()
        marker.isUserInteractionEnabled = false
        marker.initial = initial
        marker.observation = observation
        return marker
    }

    func updateUIView(_ marker: Marker, context: Context) {
        marker.initial = initial
        marker.observation = observation
        if marker.window != nil { observation.connect(marker, initial: initial) }
    }
}

extension View {
    @ViewBuilder func trackDock(_ tab: AppTab?, raised: Binding<Bool>? = nil) -> some View {
        if let tab { modifier(DockScrollModifier(tab: tab, raised: raised)) }
        else { self }
    }

    @ViewBuilder func dockScrollSource(enabled: Bool = true) -> some View {
        if enabled { background { DockMarker() } }
        else { self }
    }

    @ViewBuilder func previewZoomSource<ID: Hashable>(_ id: ID, in space: Namespace.ID, disabled: Bool = false) -> some View {
        if #available(iOS 18, *), !disabled { matchedTransitionSource(id: id, in: space) }
        else { self }
    }
    @ViewBuilder func previewZoom<ID: Hashable>(from id: ID, in space: Namespace.ID, disabled: Bool = false) -> some View {
        if #available(iOS 18, *), !disabled { navigationTransition(.zoom(sourceID: id, in: space)) }
        else { self }
    }
}

// Reserve only the leading edge for dismissal so paging a carousel and
// dragging a video scrubber still work across the rest of the screen.
private struct MediaSwipeBack: ViewModifier {
    let enabled: Bool
    let dismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var distance: CGFloat = 0

    private func isBackSwipe(_ value: DragGesture.Value) -> Bool {
        enabled && value.startLocation.x < 24 &&
            value.translation.width > abs(value.translation.height) * 1.5
    }

    func body(content: Content) -> some View {
        content
            .offset(x: reduceMotion ? 0 : min(90, distance * 0.42))
            .animation(reduceMotion || distance > 0 ? nil : .easeOut(duration: 0.18), value: distance)
            .simultaneousGesture(DragGesture(minimumDistance: 14, coordinateSpace: .global)
                .updating($distance) { value, state, _ in
                    if isBackSwipe(value) { state = value.translation.width }
                }
                .onEnded { value in
                    guard isBackSwipe(value) else { return }
                    if value.translation.width > 80 ||
                        (value.translation.width > 35 && value.predictedEndTranslation.width > 145) {
                        dismiss()
                    }
                })
    }
}

extension View {
    func mediaSwipeBack(enabled: Bool, dismiss: @escaping () -> Void) -> some View {
        modifier(MediaSwipeBack(enabled: enabled, dismiss: dismiss))
    }
}
