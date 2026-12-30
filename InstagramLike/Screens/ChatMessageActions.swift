import SwiftUI

enum MessageAction {
    case dismiss, reply, copy, edit, time, delete(everyone: Bool), reaction(String)
}

struct MessageSelection {
    let message: PreviewMessage
    let centerY: CGFloat?
    let editable: Bool
}

struct MessageRemoval {
    let id: UUID
    let everyone: Bool
    var title: String { everyone ? "Delete for everyone" : "Delete for you" }
}

struct ChatMessageActions: View {
    let selection: MessageSelection
    let bubble: Color
    let action: (MessageAction) -> Void

    @State private var more = false
    @State private var moreEmoji = false
    @State private var panelHeight: CGFloat = 0
    private var message: PreviewMessage { selection.message }
    private let quick = ["❤️", "😂", "😮", "😢", "😡", "👍"]
    private let extra = ["😍", "🤣", "🥹", "😎", "🤔", "😭", "😅", "🥰", "😬", "🙃", "😘", "🫡",
                         "🔥", "👏", "💯", "🙏", "🫶", "✨", "👀", "💔", "💜", "💙", "🤍", "🎉"]

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 570
            let rowHeight = max(38, min(55, (geo.size.height - 220) / 6))
            let edge: Alignment = message.outgoing ? .trailing : .leading
            let anchor = (selection.centerY ?? geo.frame(in: .global).midY) - geo.frame(in: .global).minY
            let top = max(4, min(anchor - 96, geo.size.height - panelHeight - 8))
            ZStack(alignment: .top) {
                Color.black.opacity(0.34).background(.ultraThinMaterial)
                    .ignoresSafeArea().onTapGesture { action(.dismiss) }
                    .accessibilityHidden(true)
                VStack(alignment: message.outgoing ? .trailing : .leading, spacing: compact ? 7 : 12) {
                    reactions(compact: compact)
                    HStack(spacing: 6) {
                        if message.attachment != nil { Image(systemName: "photo.on.rectangle") }
                        Text(verbatim: message.text).lineLimit(compact ? 1 : 3)
                    }
                    .font(.system(size: 16)).padding(.horizontal, 13).padding(.vertical, 10)
                    .background(bubble, in: RoundedRectangle(cornerRadius: 21))
                    .frame(maxWidth: geo.size.width * 0.77, alignment: edge)
                    if moreEmoji {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 5) {
                            ForEach(extra, id: \.self) { emoji in reaction(emoji, size: 28) }
                        }.padding(10).background(Palette.chatBackground, in: RoundedRectangle(cornerRadius: 24))
                    } else {
                        menu(rowHeight: rowHeight)
                    }
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 2)
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { size in
                        Color.clear.onChange(of: size.size.height, initial: true) { _, value in
                            // Keep the message and quick reactions anchored when More opens.
                            if !more && !moreEmoji { panelHeight = value }
                        }
                    }
                }
                .offset(y: top)
                .opacity(panelHeight > 0 ? 1 : 0)
            }
        }
        .buttonStyle(.plain).foregroundStyle(.white)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { action(.dismiss) }
    }

    private func reaction(_ emoji: String, size: CGFloat) -> some View {
        Button { action(.reaction(emoji)) } label: {
            Text(emoji).font(.system(size: size)).minimumScaleFactor(0.65).lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(.white.opacity(message.reaction == emoji ? 0.16 : 0), in: Circle())
                .contentShape(Rectangle())
        }.accessibilityLabel((message.reaction == emoji ? "Remove " : "React with ") + emoji)
    }

    private func reactions(compact: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(quick, id: \.self) { emoji in reaction(emoji, size: compact ? 26 : 31) }
            Button { moreEmoji.toggle() } label: {
                Image(systemName: moreEmoji ? "xmark" : "plus").font(.system(size: 22, weight: .light))
                    .foregroundStyle(Palette.muted).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }.accessibilityLabel(moreEmoji ? "Show actions" : "More reactions")
        }
        .padding(.horizontal, 13).frame(height: compact ? 52 : 64)
        .background(Palette.chatBackground, in: Capsule())
    }

    private func menu(rowHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(ConversationTimestamp.time(message.date))
                .font(.system(size: 12)).foregroundStyle(Palette.muted)
                .padding(.leading, 18).frame(height: 33)
            if more {
                row("More", "ellipsis", rowHeight, arrow: "chevron.down") { more = false }
                Divider().padding(.horizontal, 15)
                row("Edit time", "clock", rowHeight) { action(.time) }
                if let emoji = message.reaction {
                    row("Remove reaction", "face.smiling", rowHeight) { action(.reaction(emoji)) }
                }
            } else {
                row("Reply", "arrowshape.turn.up.left", rowHeight) { action(.reply) }
                row("Copy", "doc.on.doc", rowHeight) { action(.copy) }
                if selection.editable {
                    row("Edit", "pencil", rowHeight) { action(.edit) }
                }
                row("Delete for you", "trash", rowHeight) { action(.delete(everyone: false)) }
                row("Delete for everyone", "arrow.uturn.backward.circle", rowHeight, destructive: true) {
                    action(.delete(everyone: true))
                }
                row("More", "ellipsis", rowHeight, arrow: "chevron.right") { more = true }
            }
        }
        .padding(.bottom, 5).frame(width: 222)
        .background(Color(red: 0.224, green: 0.237, blue: 0.257).opacity(0.94), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.14), lineWidth: 0.7))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
    }

    private func row(_ title: String, _ symbol: String, _ height: CGFloat, arrow: String? = nil,
                     destructive: Bool = false, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 19)).frame(width: 23)
                Text(title).font(.system(size: 16)).lineLimit(1).minimumScaleFactor(0.9)
                Spacer(minLength: 0)
                if let arrow { Image(systemName: arrow).font(.system(size: 13)) }
            }.padding(.horizontal, 17).frame(height: height).contentShape(Rectangle())
                .foregroundStyle(destructive ? Color(red: 1, green: 0.34, blue: 0.45) : .white)
        }
    }
}

struct MessageTimeEditor: View {
    let username: String
    let message: PreviewMessage
    let saved: () -> Void
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var failed = false

    init(username: String, message: PreviewMessage, saved: @escaping () -> Void) {
        self.username = username
        self.message = message
        self.saved = saved
        _date = State(initialValue: message.date)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(verbatim: message.text).lineLimit(3)
                    DatePicker("Sent", selection: $date, displayedComponents: [.date, .hourAndMinute])
                } footer: {
                    Text("Changing the date or time moves the message to its new position in the conversation.")
                }
            }
            .navigationTitle("Edit time").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if social.setMessageDate(message.id, in: username, to: date) {
                            dismiss()
                            saved()
                        } else { failed = true }
                    }
                }
            }
            .alert("Could not save the time", isPresented: $failed) { Button("OK") {} }
        }
        .preferredColorScheme(.dark).presentationDetents([.medium, .large])
    }
}
