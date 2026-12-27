import SwiftUI
import UIKit

@MainActor final class CommentPresenter: ObservableObject {
    @Published var post: Int?
    static let sheetFraction: CGFloat = 0.70
    private(set) var overReel = false
    @Published private(set) var reelFraction: CGFloat = 0

    func resizeReel(_ fraction: CGFloat, duration: TimeInterval) {
        guard overReel else { return }
        let value = min(1, max(0, fraction))
        guard value != reelFraction else { return }
        withAnimation(duration > 0 ? .easeOut(duration: duration) : nil) {
            reelFraction = value
        }
    }

    func show(_ post: Int, overReel: Bool = false) {
        self.overReel = overReel
        reelFraction = 0
        KeyboardDismissal.dismiss()
        self.post = post
    }
}
extension View {
    func fullWidthComments(_ presenter: CommentPresenter) -> some View {
        modifier(FullWidthCommentsModifier(presenter: presenter))
    }
}
private struct FullWidthCommentsModifier: ViewModifier {
    @ObservedObject var presenter: CommentPresenter
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @EnvironmentObject private var router: PreviewRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        // A full-screen presentation can make SwiftUI tear down the playing
        // reel. Keep the feed mounted and let the panel own keyboard avoidance.
        content
            .allowsHitTesting(presenter.post == nil)
            .accessibilityHidden(presenter.post != nil)
            .overlay {
                if let post = presenter.post {
                    CommentsPanelHost(post: post, accounts: accounts, social: social, router: router, reduceMotion: reduceMotion, overReel: presenter.overReel, resize: presenter.resizeReel) {
                        presenter.post = nil
                    }
                    .id(post).ignoresSafeArea().transition(.identity)
                }
            }
    }
}

private struct CommentsPanelHost: UIViewControllerRepresentable {
    let post: Int
    let accounts: AccountStore
    let social: PreviewSocialStore
    let router: PreviewRouter
    let reduceMotion: Bool
    let overReel: Bool
    let resize: (CGFloat, TimeInterval) -> Void
    let didClose: () -> Void
    func makeUIViewController(context: Context) -> CommentsPanelController {
        CommentsPanelController(post: post, accounts: accounts, social: social, router: router, reduceMotion: reduceMotion, overReel: overReel, resize: resize, didClose: didClose)
    }
    func updateUIViewController(_ controller: CommentsPanelController, context: Context) {}
}

private final class CommentsPanelController: UIViewController {
    private let post: Int
    private let accounts: AccountStore
    private let social: PreviewSocialStore
    private let router: PreviewRouter
    private let reduceMotion: Bool
    private let overReel: Bool
    private let resize: (CGFloat, TimeInterval) -> Void
    private let didClose: () -> Void
    private let dim = UIButton(type: .custom)
    private let panel = UIView()
    private var hosting: UIHostingController<AnyView>?
    private var height: NSLayoutConstraint!
    private var expanded = false
    private var closing = false
    private var appeared = false
    private var lastWidth: CGFloat = 0
    private var lastHeight: CGFloat = 0

    init(post: Int, accounts: AccountStore, social: PreviewSocialStore, router: PreviewRouter, reduceMotion: Bool, overReel: Bool, resize: @escaping (CGFloat, TimeInterval) -> Void, didClose: @escaping () -> Void) {
        self.post = post; self.accounts = accounts; self.social = social
        self.resize = resize
        self.router = router
        self.overReel = overReel
        self.reduceMotion = reduceMotion; self.didClose = didClose
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        dim.backgroundColor = overReel ? .clear : UIColor.black.withAlphaComponent(0.48)
        dim.alpha = 0
        dim.accessibilityLabel = "Close comments"
        dim.addTarget(self, action: #selector(close), for: .touchUpInside)
        view.addSubview(dim); view.addSubview(panel)
        dim.translatesAutoresizingMaskIntoConstraints = false
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.backgroundColor = UIColor(Palette.commentsBackground)
        panel.layer.cornerRadius = 26
        panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panel.clipsToBounds = true
        // With no keyboard this guide reaches the physical bottom, not the home-indicator inset.
        view.keyboardLayoutGuide.usesBottomSafeArea = false
        height = panel.heightAnchor.constraint(equalToConstant: 600)
        height.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            dim.leadingAnchor.constraint(equalTo: view.leadingAnchor), dim.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            dim.topAnchor.constraint(equalTo: view.topAnchor), dim.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            panel.leadingAnchor.constraint(equalTo: view.leadingAnchor), panel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            panel.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor, constant: 8), height
        ])
        let content = CommentsSheet(post: post, onClose: { [weak self] in self?.close() },
            onExpand: { [weak self] in self?.expand() },
            onDrag: { [weak self] value in self?.drag(value) },
            onDragEnd: { [weak self] actual, predicted in self?.finishDrag(actual, predicted) })
            .environmentObject(accounts).environmentObject(social).environmentObject(router)
            .environment(\.layoutDirection, .leftToRight).foregroundStyle(.white).preferredColorScheme(.dark)
        let host = UIHostingController(rootView: AnyView(content))
        // The keyboard layout guide above is the ONLY keyboard avoidance mechanism.
        // Container safe areas still protect the home indicator when the keyboard is hidden.
        host.safeAreaRegions = .container
        host.view.backgroundColor = UIColor(Palette.commentsBackground)
        hosting = host
        addChild(host); panel.addSubview(host.view)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: panel.leadingAnchor), host.view.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: panel.topAnchor), host.view.bottomAnchor.constraint(equalTo: panel.bottomAnchor)
        ])
        host.didMove(toParent: self)
        view.accessibilityViewIsModal = true
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if view.bounds.width != lastWidth || view.bounds.height != lastHeight {
            lastWidth = view.bounds.width; lastHeight = view.bounds.height
            height.constant = restingHeight
        }
        if !appeared { panel.transform = CGAffineTransform(translationX: 0, y: view.bounds.height) }
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !appeared else { return }
        appeared = true
        resize(1, reduceMotion ? 0 : 0.26)
        animate(duration: 0.26) { self.panel.transform = .identity; self.dim.alpha = 1 }
    }
    private var maximumHeight: CGFloat { max(0, view.bounds.height - view.safeAreaInsets.top - 8) }
    private var restingHeight: CGFloat { expanded ? maximumHeight : min(maximumHeight, (view.window?.bounds.height ?? view.bounds.height) * CommentPresenter.sheetFraction) }
    private func expand() { expanded = true; height.constant = restingHeight; animate(duration: 0.25) { self.view.layoutIfNeeded() } }
    private func drag(_ value: CGFloat) {
        guard !closing else { return }
        panel.transform = CGAffineTransform(translationX: 0, y: max(0, value))
        height.constant = min(maximumHeight, restingHeight + max(0, -value))
        view.layoutIfNeeded()
        if overReel && !reduceMotion {
            let collapsed = max(1, view.bounds.height * CommentPresenter.sheetFraction)
            resize((restingHeight - max(0, value)) / collapsed, 0)
        }
    }
    private func finishDrag(_ value: CGFloat, _ projected: CGFloat) {
        if value > 100 || projected > 180 { close() }
        else {
            if value < -40 || projected < -90 { expanded = true }
            height.constant = restingHeight
            resize(1, reduceMotion ? 0 : 0.24)
            animate(duration: 0.24) { self.panel.transform = .identity; self.view.layoutIfNeeded() }
        }
    }
    @objc func close() {
        guard !closing else { return }
        closing = true
        view.endEditing(true)
        // Start the player and sheet together. The completion only removes
        // the panel, so a drag never ends with a second resize or a flash.
        let duration: TimeInterval = reduceMotion ? 0.12 : (overReel ? 0.28 : 0.20)
        resize(0, reduceMotion ? 0 : duration)
        let curve: UIView.AnimationOptions = overReel ? .curveEaseOut : .curveEaseIn
        let travel = max(0, view.bounds.height - panel.frame.minY + panel.transform.ty)
        UIView.animate(withDuration: duration, delay: 0, options: [.beginFromCurrentState, curve], animations: {
            self.dim.alpha = 0
            if self.reduceMotion { self.panel.alpha = 0 }
            else { self.panel.transform = CGAffineTransform(translationX: 0, y: travel) }
        }) { _ in self.didClose() }
    }
    private func animate(duration: TimeInterval, changes: @escaping () -> Void) {
        if reduceMotion { UIView.performWithoutAnimation(changes) }
        else { UIView.animate(withDuration: duration, delay: 0, usingSpringWithDamping: 0.96, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: changes) }
    }
}
