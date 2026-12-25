import SwiftUI
import UIKit

@MainActor enum KeyboardDismissal {
    @discardableResult static func dismiss() -> Bool {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
extension View {
    func selectionFeedback<T: Equatable>(trigger: T) -> some View { modifier(InteractionFeedback(value: trigger, feedback: .selection)) }
    func lightFeedback<T: Equatable>(trigger: T) -> some View { modifier(InteractionFeedback(value: trigger, feedback: .impact(weight: .light, intensity: 0.5))) }
}
private struct InteractionFeedback<T: Equatable>: ViewModifier {
    let value: T
    let feedback: SensoryFeedback
    @AppStorage("instagramlike.haptics.enabled") private var enabled = true
    func body(content: Content) -> some View { content.sensoryFeedback(feedback, trigger: value, condition: { _, _ in enabled }) }
}
struct SubtlePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
struct InboxRowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(configuration.isPressed ? Color.white.opacity(0.045) : .clear)
    }
}
struct InteractionSettingsSheet: View { var body: some View { StudioSettingsScreen() } }
struct RepostBadge: View {
    let profile: PublicProfile
    let thought: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: -3) {
                NoteBubble(note: InboxNote(text: thought, details: NoteDetails()), placeholder: "Add a\nthought…")
                    .frame(maxWidth: 86).zIndex(1)
                AccountAvatar(profile: profile, size: 39).overlay(alignment: .bottomTrailing) {
                    InstagramIcon(symbol: "arrow.2.squarepath", size: 13).foregroundStyle(.white)
                        .frame(width: 21, height: 21).background(Color(red: 0.53, green: 0.18, blue: 1), in: Circle()).offset(x: 3, y: 2)
                }
            }
        }.buttonStyle(SubtlePressStyle()).accessibilityLabel("Add a thought to this local repost")
    }
}
struct RepostThoughtSheet: View {
    let postID: Int
    let owner: String
    @State private var thought: String
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var accounts: AccountStore
    @FocusState private var focused: Bool

    init(postID: Int, owner: String) {
        self.postID = postID
        self.owner = owner
        _thought = State(initialValue: PreviewStudio.shared.post(postID)?.repostThoughts?[owner] ?? "")
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 15) {
                TextField("Add a thought…", text: $thought, axis: .vertical).lineLimit(3...6).focused($focused)
                    .padding(14).background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                    .onChange(of: thought) { _, new in
                        if new.count > InboxNote.limit { thought = String(new.prefix(InboxNote.limit)) }
                    }
                HStack {
                    Text("Saved with this local repost")
                    Spacer()
                    Text("\(thought.count)/\(InboxNote.limit)").monospacedDigit()
                }.font(.caption).foregroundStyle(Palette.muted)
                Spacer()
            }.padding(20).background { Color.clear.contentShape(Rectangle()).onTapGesture { focused = false } }
                .navigationTitle("Reposted").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            guard accounts.current.username == owner,
                                  PreviewStudio.shared.saveThought(thought, postID: postID, by: owner) else {
                                failed = true
                                return
                            }
                            focused = false
                            dismiss()
                        }
                    }
                }
                .alert("Couldn’t save your thought", isPresented: $failed) { Button("OK", role: .cancel) {} }
        }.preferredColorScheme(.dark).presentationDetents([.medium])
            .onAppear { focused = true }
            .onDisappear { focused = false; KeyboardDismissal.dismiss() }
    }
}

private struct LocalRefreshKey: EnvironmentKey {
    static let defaultValue = 0
}

extension EnvironmentValues {
    var localRefresh: Int {
        get { self[LocalRefreshKey.self] }
        set { self[LocalRefreshKey.self] = newValue }
    }
}

private struct LocalFeedRefresh: ViewModifier {
    @State private var revision = 0

    func body(content: Content) -> some View {
        content
            .environment(\.localRefresh, revision)
            .scrollBounceBehavior(.always, axes: .vertical)
            .refreshable {
                // The active in-memory save is authoritative. Recompute lists
                // and reload this scroll view's media without resetting its ID,
                // replaying migrations or discarding uncommitted edits.
                await MainActor.run {
                    PreviewStudio.shared.objectWillChange.send()
                    revision += 1
                }
                // Keep the native indicator visible even for a fast local read.
                try? await Task.sleep(for: .milliseconds(420))
            }
    }
}

extension View {
    func localFeedRefresh() -> some View { modifier(LocalFeedRefresh()) }
}
