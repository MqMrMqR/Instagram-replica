import SwiftUI
import Combine

// Native page navigation handles horizontal swipes without installing a competing drag
// gesture over the vertical scroll views in Home, Reels, and Messages.
struct MainTabPages: View {
    @Binding var selection: AppTab
    var atRoot: Bool
    var commentsVisible: Bool
    let safeArea: EdgeInsets
    let keyboardInset: CGFloat
    var body: some View {
        GeometryReader { viewport in
            // Expand from the safe rectangle explicitly. Centering a pager
            // across unequal insets shifts its origin when the keyboard moves.
            let top = safeArea.top
            let size = CGSize(width: viewport.size.width,
                              height: viewport.size.height + top + safeArea.bottom)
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

private struct DockScrollModifier: ViewModifier {
    let tab: AppTab
    var raised: Binding<Bool>?
    @EnvironmentObject private var feed: FeedScrollState
    @State private var tracker = ScrollChromeTracker()

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollGeometryChange(for: ScrollReading.self) { geometry in
                let insets = geometry.contentInsets
                return ScrollReading(offset: geometry.contentOffset.y + insets.top,
                                     limit: geometry.contentSize.height + insets.top + insets.bottom - geometry.containerSize.height)
            } action: { _, reading in
                update(reading)
            }
        } else {
            content.modifier(LegacyDockScroll(update: update))
        }
    }

    private func update(_ reading: ScrollReading) {
        feed.setCompact(tracker.update(offset: reading.offset, limit: reading.limit), for: tab)
        if let raised, raised.wrappedValue != (reading.offset > 14) {
            raised.wrappedValue = reading.offset > 14
        }
    }
}

// iOS 17 has no scroll geometry callback. Retain the observation at the
// page level, so scrolling a List's first row offscreen doesn't stop it.
private struct LegacyDockScroll: ViewModifier {
    let update: (ScrollReading) -> Void
    @StateObject private var observation = LegacyDockObservation()

    func body(content: Content) -> some View {
        content.environmentObject(observation)
            .onReceive(observation.readings.removeDuplicates(), perform: update)
            .onDisappear { observation.stop() }
    }
}

private final class LegacyDockObservation: ObservableObject {
    let readings = PassthroughSubject<ScrollReading, Never>()
    private weak var scroll: UIScrollView?
    private var token: NSKeyValueObservation?

    func connect(_ view: UIView) {
        var ancestor = view.superview
        while let parent = ancestor, !(parent is UIScrollView) { ancestor = parent.superview }
        guard let found = ancestor as? UIScrollView, found !== scroll else { return }
        scroll = found
        token = found.observe(\.contentOffset, options: [.initial, .new]) { [weak self] source, _ in
            DispatchQueue.main.async { [weak self, weak source] in
                guard let self, let source, source === self.scroll else { return }
                let insets = source.adjustedContentInset
                self.readings.send(ScrollReading(offset: source.contentOffset.y + insets.top,
                    limit: source.contentSize.height + insets.top + insets.bottom - source.bounds.height))
            }
        }
    }

    func stop() {
        token?.invalidate()
        token = nil
        scroll = nil
    }
}

private struct LegacyDockMarker: UIViewRepresentable {
    @EnvironmentObject private var observation: LegacyDockObservation

    final class Marker: UIView {
        weak var observation: LegacyDockObservation?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { observation?.connect(self) }
        }
    }

    func makeUIView(context: Context) -> Marker {
        let marker = Marker()
        marker.isUserInteractionEnabled = false
        marker.observation = observation
        return marker
    }

    func updateUIView(_ marker: Marker, context: Context) {
        marker.observation = observation
        if marker.window != nil { observation.connect(marker) }
    }
}

extension View {
    @ViewBuilder func trackDock(_ tab: AppTab?, raised: Binding<Bool>? = nil) -> some View {
        if let tab { modifier(DockScrollModifier(tab: tab, raised: raised)) }
        else { self }
    }

    @ViewBuilder func dockScrollSource(enabled: Bool = true) -> some View {
        if #available(iOS 18, *) { self }
        else if enabled { background { LegacyDockMarker() } }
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
