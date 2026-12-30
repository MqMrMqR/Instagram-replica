import SwiftUI

struct ChatScreen: View {
    let username: String
    @EnvironmentObject private var social: PreviewSocialStore
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var router: PreviewRouter
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var replyTo: String?
    @State private var replyID: UUID?
    @State private var focusMessage: UUID?
    @Namespace private var mediaSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var panel: String?
    @State private var mediaPreview: Int?
    @State private var attachmentAsReel = false
    @State private var showJump = false
    @State private var followKeyboard = false
    @GestureState private var backTravel: CGFloat = 0
    @State private var positionedAtLatest = false
    @State private var editing: PreviewMessage?
    @State private var deleting: MessageRemoval?
    @State private var retiming: PreviewMessage?
    @State private var selection: MessageSelection?
    @State private var messageFrames = MessageFrames()
    @State private var actionFailed = false
    @State private var selectedNote: NoteSelection?
    @FocusState private var typing: Bool
    private var contact: PreviewContact { PreviewContact.find(username) }
    private var profile: PublicProfile? { accounts.profile(for: username) }
    private var name: String { social.chatSettings(username).nickname ?? profile?.name ?? contact.name }
    private var night: Bool { social.chatSettings(username).nightSky == true }
    private var theme: ConversationAppearance { ConversationAppearance(night: night) }
    var body: some View {
        let messages = social.displayMessages(for: username)
        ZStack(alignment: .top) {
            GeometryReader { viewport in
                ScrollViewReader { proxy in
                    ZStack(alignment: .bottomTrailing) {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            introduction.padding(.top, 63)
                            ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                                if needsDate(index, in: messages) { timestamp(message.date) }
                                messageRow(at: index, in: messages, availableWidth: viewport.size.width).id(message.id)
                            }
                            if let last = messages.last, last.outgoing {
                                TimelineView(.periodic(from: .now, by: 60)) { context in Text((last.readAt == nil ? "Sent · " : "Seen · ") + PreviewTime.age(last.readAt ?? last.date, now: context.date)) }.font(.system(size: 11)).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 16).padding(.top, 5)
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }.padding(.bottom, 5).background {
                            GeometryReader { geometry in
                                Color.clear.preference(key: ChatFramesKey.self, value: ChatFrames(contentBottom: geometry.frame(in: .global).maxY))
                            }
                        }
                    }.background {
                        GeometryReader { geometry in
                            Color.clear.preference(key: ChatFramesKey.self, value: ChatFrames(viewportBottom: geometry.frame(in: .global).maxY))
                        }
                    }
                        .task(id: username) {
                            positionedAtLatest = false; showJump = false
                            social.prepareConversation(username)
                            await Task.yield()
                            var transaction = Transaction(); transaction.disablesAnimations = true
                            withTransaction(transaction) { proxy.scrollTo("bottom", anchor: .bottom) }
                            await Task.yield(); positionedAtLatest = true
                        }
                        .scrollDismissesKeyboard(.interactively)
                        .contentShape(Rectangle()).onTapGesture { typing = false; KeyboardDismissal.dismiss() }
                        .onPreferenceChange(ChatFramesKey.self) { frames in
                            guard positionedAtLatest, let bottom = frames.contentBottom, let viewportBottom = frames.viewportBottom else { return }
                            let distance = ChatScrollMetrics.distanceToBottom(contentBottom: bottom, viewportBottom: viewportBottom)
                            showJump = ChatScrollMetrics.shouldShowJump(distance: distance, wasVisible: showJump)
                        }
                        .onChange(of: messages.last?.id) { _, _ in
                            social.markUnread(false, username: username)
                            withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                        }
                        .onChange(of: focusMessage) { _, target in
                            guard let target else { return }
                            withAnimation(reduceMotion ? nil : Motion.chrome) { proxy.scrollTo(target, anchor: .center) }
                            focusMessage = nil
                        }
                        .onChange(of: typing) { _, focused in
                            followKeyboard = focused && !showJump
                        }
                        .task(id: viewport.size.height) {
                            // The focus event precedes the keyboard resize. Anchor
                            // after layout, unless reading an older message.
                            guard positionedAtLatest, typing, followKeyboard else { return }
                            await Task.yield()
                            guard !Task.isCancelled else { return }
                            var transaction = Transaction()
                            transaction.disablesAnimations = true
                            withTransaction(transaction) { proxy.scrollTo("bottom", anchor: .bottom) }
                        }
                        .onChange(of: showJump) { _, visible in
                            if !visible && typing { followKeyboard = true }
                        }
                    if showJump {
                        HStack {
                            Spacer()
                            Button {
                                showJump = false
                                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom", anchor: .bottom) }
                            } label: {
                                Image(systemName: "arrow.down").font(.system(size: 21, weight: .semibold)).foregroundStyle(Palette.background)
                                    .frame(width: 40, height: 40).background(.white, in: Circle())
                            }.buttonStyle(.plain).accessibilityLabel("Jump to latest message")
                        }.padding(.horizontal, 16).padding(.vertical, 5).transition(.scale(scale: 0.65, anchor: .bottomTrailing).combined(with: .opacity))
                    }
                    }.animation(reduceMotion ? nil : .easeOut(duration: 0.17), value: showJump)
                }
            }
            header
        }
        .contentShape(Rectangle())
        .onPreferenceChange(MessageFrameKey.self) { messageFrames.rects = $0 }
        .simultaneousGesture(conversationSwipe)
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
            .background { ConversationBackdrop(night: night).ignoresSafeArea() }
            .offset(x: reduceMotion ? 0 : min(96, backTravel * 0.42))
            .animation(reduceMotion || backTravel > 0 ? nil : .easeOut(duration: 0.16), value: backTravel)
            .allowsHitTesting(selection == nil)
            .accessibilityHidden(selection != nil)
            .overlay {
                if let selection {
                    ChatMessageActions(selection: selection, bubble: selection.message.outgoing ? theme.sent : theme.bubble) {
                        perform($0, on: selection.message)
                    }
                    .transition(.opacity)
                }
            }
            .accessibilityAction(.escape) {
                if selection != nil { selection = nil } else { dismiss() }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editing) { item in
                EditChatMessageSheet(username: username, message: item) { newText in
                    if replyID == item.id { replyTo = newText }
                }
            }
            .sheet(item: $retiming) { item in
                MessageTimeEditor(username: username, message: item) { focusMessage = item.id }
            }
            .sheet(item: $selectedNote) { InboxNoteEditor(selection: $0) }
            .confirmationDialog((deleting?.title ?? "Delete message") + "?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible, presenting: deleting) { removal in
                Button(removal.title, role: .destructive) {
                    if social.deleteMessage(removal.id, in: username, forEveryone: removal.everyone) {
                        if replyID == removal.id { replyID = nil; replyTo = nil }
                    } else { actionFailed = true }
                }
                Button("Cancel", role: .cancel) {}
            } message: { removal in
                Text(removal.everyone ? "This also removes the linked copy from the other local inbox." : "Only your copy will be removed.")
            }
            .alert("Could not save the change", isPresented: $actionFailed) { Button("OK") {} }
            .onChange(of: panel) { _, value in if value != nil { typing = false; KeyboardDismissal.dismiss() } }
            .onDisappear { typing = false; KeyboardDismissal.dismiss() }

            .fullScreenCover(isPresented: Binding(get: { mediaPreview != nil }, set: { if !$0 { mediaPreview = nil } })) {
                if let index = mediaPreview, messages.indices.contains(index) {
                    ChatMediaViewer(username: username, message: messages[index], originalIndex: index)
                        .previewZoom(from: messages[index].id, in: mediaSpace, disabled: reduceMotion)
                }
            }
            .sheet(isPresented: Binding(get: { panel != nil }, set: { if !$0 { panel = nil } })) {
                if panel == "Photos" {
                    attachmentPicker
                } else if panel == "More" || panel == "Labels" {
                    ChatControlsSheet(username: username)
                } else if panel == "Stickers" {
                    quickEmoji
                } else {
                    DemoSheet(title: panel ?? "", message: "This control is a local preview. No call, recording or media upload will start.")
                }
            }
    }
    private var header: some View {
        GeometryReader { bounds in
            let narrow = bounds.size.width < 390
            HStack(spacing: narrow ? 7 : 12) {
                GlassCircleButton(symbol: "chevron.left", label: "Back") { dismiss() }
                Button { router.open(.chatDetails(username)) } label: {
                    HStack(spacing: narrow ? 6 : 10) {
                        AccountAvatar(profile: profile, size: 32)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 4) {
                                Text(name).font(.system(size: 15, weight: .bold)).lineLimit(1).minimumScaleFactor(0.82)
                                if profile?.verified == true { VerificationBadge(size: 11) }
                                Image(systemName: "chevron.right").font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.77))
                            }
                            Text(username).font(.system(size: 12)).foregroundStyle(.white.opacity(0.9)).lineLimit(1)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Conversation details for " + name)
                HStack(spacing: narrow ? 6 : 12) {
                    if bounds.size.width >= 355 {
                        GlassCircleButton(symbol: "direct.blend", label: "View or edit note") {
                            typing = false
                            selectedNote = social.selectNote(username)
                        }
                    }
                    GlassCircleButton(symbol: "phone", label: "Call preview") { panel = "Audio call" }
                    GlassCircleButton(symbol: "tag", label: "Conversation labels") { panel = "Labels" }
                }.fixedSize()
            }
            .padding(.leading, narrow ? 10 : 20).padding(.trailing, narrow ? 10 : 16).padding(.top, 6)
        }.frame(height: 56)
            .background {
                Rectangle().fill(.ultraThinMaterial)
                    .overlay(LinearGradient(colors: [.black.opacity(0.76), .black.opacity(0.08), .clear],
                                            startPoint: .top, endPoint: .bottom))
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.57), .init(color: .clear, location: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .padding(.top, -74).padding(.bottom, -24).allowsHitTesting(false)
            }
    }

    private func showActions(for message: PreviewMessage) {
        typing = false
        KeyboardDismissal.dismiss()
        let original = social.messages(for: username).first { $0.id == message.id }
        let editable = original?.sharedContent == nil || message.sharedContent != nil
        let value = MessageSelection(message: message, centerY: messageFrames.rects[message.id]?.midY, editable: editable)
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) { selection = value }
    }

    private func perform(_ action: MessageAction, on message: PreviewMessage) {
        selection = nil
        switch action {
        case .dismiss: break
        case .reply: beginReply(message)
        case .copy: UIPasteboard.general.string = message.text
        case .edit: editing = message
        case .time: retiming = message
        case .delete(let everyone): deleting = MessageRemoval(id: message.id, everyone: everyone)
        case .reaction(let emoji):
            if !social.react(emoji, to: message.id, in: username) { actionFailed = true }
        }
    }

    // The hidden navigation bar can disable the system edge recognizer.
    // Observe the entire thread once, excluding the editable composer.
    private var conversationSwipe: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($backTravel) { value, distance, _ in
                guard ChatSwipe.isHorizontal(value.translation),
                      distance > 0 || !messageFrames.contains(value.startLocation) else { return }
                let allowance: CGFloat = value.startLocation.x <= ChatSwipe.edge ? 0 : 64
                distance = max(0, value.translation.width - allowance)
            }
            .onChanged { _ in followKeyboard = false }
            .onEnded { value in
                guard ChatSwipe.goesBack(value, onMessage: messageFrames.contains(value.startLocation)),
                      selection == nil, retiming == nil, panel == nil, mediaPreview == nil,
                      editing == nil, selectedNote == nil, deleting == nil else { return }
                typing = false
                dismiss()
            }
    }

    private func beginReply(_ message: PreviewMessage) {
        replyID = message.id
        replyTo = message.text
        typing = true
    }
    private func send(_ value: String) {
        guard social.send(value, to: username, replyTo: replyTo, replyID: replyID) else { return }
        draft = ""
        replyID = nil
        replyTo = nil
    }
    private var quickEmoji: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 18) {
            ForEach(["❤️", "😂", "🔥", "💯", "🥹", "😮", "😍", "🤣", "😭", "🫶", "🙌", "💙", "😎", "👏", "✨"], id: \.self) { emoji in
                Button { draft += emoji; panel = nil } label: { Text(emoji).font(.system(size: 34)) }
            }
        }.padding().presentationDetents([.height(250)]).presentationDragIndicator(.visible)
    }
    private var introduction: some View {
        VStack(spacing: 8) {
            if !social.note(for: username).isEmpty {
                Button { typing = false; selectedNote = social.selectNote(username) } label: {
                    NotePortrait(profile: profile, note: social.note(for: username), diameter: 88)
                }.buttonStyle(SubtlePressStyle()).padding(.bottom, 4)
            } else {
                AccountAvatar(profile: profile, size: 88).padding(.bottom, 4)
            }
            HStack(spacing: 5) { Text(name).font(.system(size: 21, weight: .semibold)); if profile?.verified == true { VerificationBadge(size: 15) } }
            Text(username).font(.system(size: 16)).foregroundStyle(Palette.muted)
            Button { router.open(.profile(username)) } label: {
                Text("View profile").font(.system(size: 14, weight: .semibold)).padding(.horizontal, 17).padding(.vertical, 9).background(Palette.surface, in: RoundedRectangle(cornerRadius: 8))
            }.buttonStyle(.plain).padding(.top, 11)
        }.frame(maxWidth: .infinity).padding(.top, 20).padding(.bottom, 24)
    }
    private func needsDate(_ index: Int, in messages: [PreviewMessage]) -> Bool {
        index == 0 || ConversationTimestamp.startsGroup(messages[index].date, after: messages[index - 1].date)
    }
    private func timestamp(_ date: Date) -> some View {
        Text(ConversationTimestamp.label(for: date))
            .font(.system(size: 12)).foregroundStyle(night ? Color(red: 0.68, green: 0.77, blue: 0.85) : Palette.muted)
            .frame(maxWidth: .infinity).padding(.vertical, 17)
    }
    private func messageRow(at index: Int, in messages: [PreviewMessage], availableWidth: CGFloat) -> some View {
        let message = messages[index]
        let previousSame = index > 0 && !needsDate(index, in: messages) && messages[index - 1].outgoing == message.outgoing
        let nextSame = index + 1 < messages.count && !needsDate(index + 1, in: messages) && messages[index + 1].outgoing == message.outgoing
        return HStack(alignment: .bottom, spacing: 12) {
            if message.outgoing { Spacer(minLength: message.attachment == nil ? 48 : 8) }
            else if !nextSame {
                // SwiftUI can resolve a short, cancelled edge pan as a tap
                // when the avatar moves with the thread. Check screen travel.
                AccountAvatar(profile: profile, size: 28)
                    .contentShape(Circle())
                    .simultaneousGesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                        .onEnded { value in
                            guard value.startLocation.x >= 12,
                                  hypot(value.translation.width, value.translation.height) < 10 else { return }
                            router.open(.profile(username))
                        })
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Open sender profile")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { router.open(.profile(username)) }
            }
            else { Color.clear.frame(width: 28, height: 28) }
            VStack(alignment: message.outgoing ? .trailing : .leading, spacing: 4) {
                if let quote = message.replyTo {
                    let source = message.replyID.flatMap { id in messages.first { $0.id == id } }
                    Text(message.outgoing ? "You replied" : "\(name) replied").font(.system(size: 12))
                        .foregroundStyle(Palette.muted).padding(.horizontal, 16).padding(.bottom, 5)
                    Button {
                        if let source { focusMessage = source.id }
                    } label: {
                        QuotedChatMessage(quote: quote, source: source, maximumWidth: min(180, availableWidth * 0.48))
                            .padding(message.outgoing ? .trailing : .leading, 16)
                            .overlay(alignment: message.outgoing ? .trailing : .leading) {
                                Capsule().fill(Palette.muted.opacity(0.42)).frame(width: 4)
                            }
                    }.buttonStyle(.plain).padding(.bottom, 4)
                }
                if message.editedAt != nil { Text("Edited").font(.system(size: 10)).foregroundStyle(Palette.muted) }
                messageContent(message, index: index, previousSame: previousSame, nextSame: nextSame, availableWidth: availableWidth)
                    .previewZoomSource(message.id, in: mediaSpace, disabled: reduceMotion || message.attachment == nil)
                    .overlay(alignment: .bottomLeading) {
                        if let reaction = message.reaction {
                            Button { social.react(reaction, to: message.id, in: username) } label: {
                                Text(reaction).font(.system(size: 14)).padding(.horizontal, 7).padding(.vertical, 3)
                                    .background(theme.bubble, in: Capsule()).overlay(Capsule().stroke(theme.base, lineWidth: 2))
                            }.buttonStyle(.plain).offset(x: message.outgoing && message.sharedContent != nil ? 46 : 6, y: 15)
                                .transition(.scale(scale: 0.35).combined(with: .opacity)).accessibilityLabel("Remove reaction")
                        }
                    }
                    .animation(reduceMotion ? nil : .spring(duration: 0.26, bounce: 0.25), value: message.reaction)
                    .modifier(SwipeToReply(outgoing: message.outgoing) { beginReply(message) })
                    .contentShape(Rectangle())
                    .simultaneousGesture(LongPressGesture(minimumDuration: 0.38, maximumDistance: 12)
                        .onEnded { _ in showActions(for: message) })
                    .accessibilityAction(named: "Message actions") { showActions(for: message) }
                    .background {
                        GeometryReader { bounds in
                            Color.clear.preference(key: MessageFrameKey.self, value: [message.id: bounds.frame(in: .global)])
                        }
                    }
            }.padding(.bottom, message.reaction == nil ? 0 : 14)
            if !message.outgoing { Spacer(minLength: message.attachment == nil ? 22 : 0) }
        }.padding(.leading, 16).padding(.trailing, 8).padding(.top, previousSame ? 0 : 4)
    }
    @ViewBuilder private func messageContent(_ message: PreviewMessage, index: Int, previousSame: Bool, nextSame: Bool, availableWidth: CGFloat) -> some View {
        if let type = message.attachment {
            let shared = message.sharedContent ?? .sample(index: index)
            if type == "image" || type == "video" {
                Button { if selection == nil { typing = false; mediaPreview = index } } label: {
                    MediaThumbnail(content: ConversationMediaItem(message: message, originalIndex: index).content)
                        .frame(width: min(180, max(130, availableWidth - 160)), height: type == "video" ? 260 : 200)
                        .clipShape(RoundedRectangle(cornerRadius: 15))
                        .overlay { if type == "video" { Image(systemName: "play.fill").font(.system(size: 26)) } }
                }.buttonStyle(.plain)
            } else {
                SharedChatCard(type: type, content: shared, outgoing: message.outgoing, maximumWidth: max(125, availableWidth - 120), theme: theme,
                    openMedia: { if selection == nil { typing = false; KeyboardDismissal.dismiss(); mediaPreview = index } },
                    remix: { panel = "Remix" })
            }
        } else {
            LinkedText(value: message.text).font(.system(size: 16)).foregroundStyle(.white)
                .padding(.horizontal, 13).padding(.vertical, 10)
                .background(message.outgoing ? theme.sent : theme.bubble, in: UnevenRoundedRectangle(
                    topLeadingRadius: !message.outgoing && previousSame ? 5 : 22,
                    bottomLeadingRadius: !message.outgoing && nextSame ? 5 : 22,
                    bottomTrailingRadius: message.outgoing && nextSame ? 5 : 22,
                    topTrailingRadius: message.outgoing && previousSame ? 5 : 22))
        }
    }
    private var attachmentPicker: some View {
        StudioMediaPicker(sendingAsReel: $attachmentAsReel) { item in
            social.sendMedia(item, to: username, asReel: attachmentAsReel); panel = nil
        }
    }
    private var composer: some View {
        VStack(spacing: 4) {
            if social.isIncoming(username) {
                Text("Sending as this person · Chat controls").font(.system(size: 11)).foregroundStyle(.orange).padding(.vertical, 4)
            }
            if let replyTo {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Replying to").font(.system(size: 12, weight: .semibold))
                        Text(replyTo).font(.system(size: 13)).lineLimit(1).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    Button { self.replyTo = nil; replyID = nil } label: {
                        InstagramIcon(symbol: "xmark", size: 16).frame(width: 32, height: 32)
                    }.accessibilityLabel("Cancel reply")
                }.padding(.horizontal, 16).padding(.vertical, 6)
            }
            HStack(spacing: 9) {
                Button { panel = "Camera" } label: {
                    Image(systemName: "camera.fill").font(.system(size: 18))
                        .frame(width: 34, height: 34).background(theme.camera, in: Circle())
                }.accessibilityLabel("Camera preview")
                TextField("", text: $draft, prompt: Text("Message...").foregroundColor(Palette.muted), axis: .vertical)
                    .lineLimit(1...4).font(.system(size: 16)).focused($typing).accessibilityLabel("Message")
                if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack(spacing: 0) {
                        tool("mic", "Voice message", "Voice message")
                        tool("photo", "Photos", "Photos")
                        tool("note.chat", "Stickers", "Stickers")
                        tool("plus.circle", "More message options", "More")
                    }.foregroundStyle(night ? Color(red: 0.77, green: 0.91, blue: 0.94) : .white)
                        .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .trailing)))
                } else {
                    Button { send(draft) } label: {
                        InstagramIcon(symbol: "paperplane.fill", size: 20).frame(width: 51, height: 34)
                            .background(theme.camera, in: Capsule())
                    }.accessibilityLabel("Send locally").transition(.opacity.combined(with: .scale(scale: 0.83)))
                }
            }.buttonStyle(.plain).padding(.leading, 5).padding(.trailing, 9).padding(.vertical, 5)
                .background(theme.composer, in: RoundedRectangle(cornerRadius: 22))
                .padding(.horizontal, 8).padding(.bottom, 8)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.17), value: draft.isEmpty)
        }.background(theme.base.opacity(night ? 0.15 : 1)).lightFeedback(trigger: social.conversations[username]?.count ?? 0)
            .animation(reduceMotion ? nil : Motion.search, value: replyID)
    }
    private func tool(_ symbol: String, _ label: String, _ destination: String) -> some View {
        Button { panel = destination } label: {
            InstagramIcon(symbol: symbol, size: 24).frame(width: 39, height: 34).contentShape(Rectangle())
        }.accessibilityLabel(label)
    }
}
private struct ChatFrames: Equatable {
    var contentBottom: CGFloat?
    var viewportBottom: CGFloat?
}
private struct ChatFramesKey: PreferenceKey {
    static var defaultValue = ChatFrames()
    static func reduce(value: inout ChatFrames, nextValue: () -> ChatFrames) {
        let next = nextValue()
        if let bottom = next.contentBottom { value.contentBottom = bottom }
        if let bottom = next.viewportBottom { value.viewportBottom = bottom }
    }
}
#Preview("Chat") { NavigationStack { ChatScreen(username: DemoIdentity.pixel.handle) }.environmentObject(PreviewSocialStore()).environmentObject(AccountStore()).environmentObject(PreviewRouter()).preferredColorScheme(.dark) }

private struct SharedChatCard: View {
    let type: String
    let content: SharedChatContent
    let outgoing: Bool
    let maximumWidth: CGFloat
    let theme: ConversationAppearance
    let openMedia: () -> Void
    let remix: () -> Void
    @State private var sharing = false
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var router: PreviewRouter
    private var isReel: Bool { type == "reel" }
    private var sharedMedia: MediaContent {
        if let id = content.mediaID { return PreviewStudio.shared.content(id) }
        return isReel ? SampleMedia.reel(content.mediaIndex) : SampleMedia.photo(content.mediaIndex)
    }
    private var sharedPost: DemoPost {
        if let id = content.postID, let value = PreviewStudio.shared.visiblePost(id) { return PreviewStudio.shared.demo(value) }
        return DemoPost(id: content.postID ?? 0, username: content.authorUsername, location: "Original audio", caption: content.caption, likes: 0, media: sharedMedia)
    }
    private var author: PublicProfile? { accounts.profile(for: content.authorUsername) }
    var body: some View {
        HStack(spacing: 8) {
            if outgoing { tools }
            Group {
                if isReel { reelCard }
                else { postCard }
            }.frame(width: min(isReel ? 160 : 240, maximumWidth)).clipShape(RoundedRectangle(cornerRadius: 16))
            if !outgoing { tools }
        }
            .fullScreenCover(isPresented: $sharing) { PreviewShareSheet(post: sharedPost) }
    }
    private var authorLabel: some View {
        Button { router.open(.profile(content.authorUsername)) } label: {
            HStack(spacing: 10) {
                AccountAvatar(profile: author, size: isReel ? 20 : 32)
                Text(content.authorUsername).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                if author?.verified == true { VerificationBadge(size: 12, color: isReel ? .white : Palette.verifiedBlue) }
                Spacer(minLength: 0)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Open shared content author")
    }
    private var reelCard: some View {
        Button(action: openMedia) {
            MediaThumbnail(content: sharedMedia).aspectRatio(1.0 / 1.8, contentMode: .fit)
                .overlay {
                    Image(systemName: "play.fill").font(.system(size: 30, weight: .bold)).shadow(color: .black.opacity(0.2), radius: 3)
                }
                .overlay(alignment: .top) {
                    LinearGradient(colors: [.black.opacity(0.42), .clear], startPoint: .top, endPoint: .bottom).frame(height: 70)
                }
                .overlay(alignment: .bottomLeading) { InstagramIcon(symbol: "play.rectangle.fill", size: 22).padding(13) }
        }.buttonStyle(.plain).accessibilityLabel("Open shared reel")
            .overlay(alignment: .topLeading) { authorLabel.padding(12) }
    }
    private var postCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            authorLabel.padding(.horizontal, 10).frame(height: 56)
            Button(action: openMedia) {
                MediaThumbnail(content: sharedMedia).aspectRatio(min(1.91, max(0.75, sharedPost.aspectRatio)), contentMode: .fit)
            }.buttonStyle(.plain).accessibilityLabel("Open shared post")
            (Text(content.authorUsername).fontWeight(.semibold) + Text(" " + content.caption))
                .font(.system(size: 14)).lineLimit(2).padding(.horizontal, 12).padding(.vertical, 10)
        }.background(theme.bubble)
    }
    private var tools: some View {
        VStack(spacing: 10) {
            Button { sharing = true } label: {
                InstagramIcon(symbol: "paperplane", size: 16).frame(width: 32, height: 32).background(theme.bubble, in: Circle())
            }.accessibilityLabel("Share attachment preview")
            Button(action: remix) {
                Image(systemName: "scissors").font(.system(size: 16)).frame(width: 32, height: 32).background(theme.bubble, in: Circle())
            }.buttonStyle(.plain).accessibilityLabel("Remix attachment preview")
        }.foregroundStyle(.white)
    }
}

struct ChatDetailsScreen: View {
    let username: String
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @EnvironmentObject private var router: PreviewRouter
    @Environment(\.dismiss) private var dismiss
    @State private var panel: String?
    private var muted: Bool { social.chatSettings(username).muted == true }
    @State private var tab = 0
    @State private var media: Int?
    private var profile: PublicProfile? { accounts.profile(for: username) }
    private var name: String { social.chatSettings(username).nickname ?? profile?.name ?? PreviewContact.find(username).name }
    private var sharedItems: [ConversationMediaItem] {
        social.displayMessages(for: username).enumerated().compactMap { index, message in
            guard let type = message.attachment, tab == 1 || type == "reel" else { return nil }
            return ConversationMediaItem(message: message, originalIndex: index)
        }
    }
    private let rows: [(String, String, String?)] = [
        ("Customize", "paintpalette", "Theme and font"),
        ("Nicknames", "person.text.rectangle", nil),
        ("Disappearing messages", "timer", "Off"),
        ("Chat controls", "bubble", nil),
        ("Privacy & safety", "lock", nil),
        ("Create a group chat", "person.2.badge.plus", nil),
        ("Something isn't working", "exclamationmark.bubble", nil)
    ]
    var body: some View {
        VStack(spacing: 0) {
            HStack { GlassCircleButton(symbol: "chevron.left", label: "Back to chat") { dismiss() }; Spacer() }
                .padding(.horizontal, 20).padding(.vertical, 8)
            ScrollView {
                VStack(spacing: 0) {
                    AccountAvatar(profile: profile, size: 96).padding(.top, 4)
                    HStack(spacing: 5) { Text(name).font(.system(size: 21, weight: .bold)); if profile?.verified == true { VerificationBadge(size: 15) } }.padding(.top, 19)
                    HStack(spacing: 0) {
                        detailAction("Profile", symbol: "person") { router.open(.profile(username)) }
                        detailAction("Search", symbol: "magnifyingglass") { panel = "Search" }
                        detailAction(muted ? "Unmute" : "Mute", symbol: muted ? "bell.slash" : "bell") { social.customizeChat(username) { $0.muted = !muted } }
                        detailAction("Options", symbol: "ellipsis") { panel = "Options" }
                    }.padding(.horizontal, 32).padding(.top, 24).padding(.bottom, 33)
                    ForEach(rows, id: \.0) { title, symbol, subtitle in
                        Button { panel = title } label: {
                            HStack(spacing: 15) {
                                if title == "Customize" {
                                    Circle().fill(LinearGradient(colors: [.pink, .indigo, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 24, height: 24)
                                } else { InstagramIcon(symbol: symbol, size: 24).frame(width: 24) }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(title).font(.system(size: 16))
                                    if let subtitle { Text(subtitle).font(.system(size: 13)).foregroundStyle(Palette.muted) }
                                }
                                Spacer()
                                InstagramIcon(symbol: "chevron.right", size: 17).foregroundStyle(Palette.muted)
                            }.padding(.horizontal, 16).frame(minHeight: subtitle == nil ? 47 : 63).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    HStack(spacing: 0) {
                        mediaTab("Shared reels", symbol: "arrow.2.squarepath", index: 0)
                        mediaTab("Shared media", symbol: "photo.on.rectangle", index: 1)
                    }.padding(.top, 13)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 3), spacing: 1) {
                        ForEach(Array(sharedItems.enumerated()), id: \.element.id) { index, item in
                            Button { media = index } label: {
                                MediaThumbnail(content: item.content)
                                    .aspectRatio(0.75, contentMode: .fit)
                                    .overlay(alignment: .topTrailing) { if item.message.attachment == "reel" { InstagramIcon(symbol: "play.rectangle.fill", size: 18).padding(6) } }
                            }.buttonStyle(.plain).accessibilityLabel("Open shared media \(index + 1)")
                        }
                    }
                }
            }.scrollIndicators(.hidden)
        }.foregroundStyle(.white).background(Palette.background.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar)

            .selectionFeedback(trigger: tab).lightFeedback(trigger: muted)
            .sheet(isPresented: Binding(get: { media != nil }, set: { if !$0 { media = nil } })) {
                if let index = media, sharedItems.indices.contains(index) { SampleMediaDetail(content: sharedItems[index].content) }
            }
            .sheet(isPresented: Binding(get: { panel != nil }, set: { if !$0 { panel = nil } })) {
                if panel == "Search" { ConversationSearchSheet(username: username) }
                else if panel == "Chat controls" || panel == "Options" { ChatControlsSheet(username: username) }
                else if panel == "Customize" || panel == "Nicknames" { ChatAppearanceSheet(username: username) }
                else { DemoSheet(title: panel ?? "", message: "This section is a local interface preview.") }
            }
    }
    private func detailAction(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 15) { InstagramIcon(symbol: symbol, size: 25); Text(title).font(.system(size: 12)) }
                .frame(maxWidth: .infinity).frame(height: 63).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func mediaTab(_ title: String, symbol: String, index: Int) -> some View {
        Button { withAnimation(Motion.tab) { tab = index } } label: {
            InstagramIcon(symbol: symbol, size: 25).foregroundStyle(tab == index ? .white : Palette.muted)
                .frame(maxWidth: .infinity).frame(height: 48)
                .overlay(alignment: .bottom) { Rectangle().fill(tab == index ? .white : .clear).frame(width: 40, height: 2) }
        }.buttonStyle(.plain).accessibilityLabel(title)
    }
}

private struct ConversationSearchSheet: View {
    let username: String
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private var results: [PreviewMessage] {
        social.displayMessages(for: username).filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) }
    }
    var body: some View {
        NavigationStack {
            List(results) { message in
                VStack(alignment: .leading, spacing: 6) {
                    Text(message.outgoing ? "You" : PreviewContact.find(username).name).font(.caption).foregroundStyle(Palette.muted)
                    Text(message.attachment == "reel" ? "Shared reel" : message.text)
                }.listRowBackground(Palette.surface)
            }.scrollContentBackground(.hidden).background(Palette.chatBackground)
                .searchable(text: $query, prompt: "Search in conversation")
                .navigationTitle("Search").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.preferredColorScheme(.dark)
    }
}

struct ConversationMediaItem: Identifiable {
    let message: PreviewMessage
    let originalIndex: Int
    var id: UUID { message.id }
    @MainActor var content: MediaContent {
        if let id = message.sharedContent?.mediaID { return PreviewStudio.shared.content(id) }
        let index = message.sharedContent?.mediaIndex ?? originalIndex
        return ["reel", "video"].contains(message.attachment ?? "") ? SampleMedia.reel(index) : SampleMedia.photo(index)
    }
}

private struct ChatControlsSheet: View {
    let username: String
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Message Direction") {
                    if social.canLink(username) {
                        Toggle("Local account sync", isOn: Binding(
                            get: { social.chatSettings(username).manualOnly != true },
                            set: { enabled in social.customizeChat(username) { $0.manualOnly = !enabled } }
                        ))
                        Text(social.syncEnabled(username)
                             ? "New outgoing messages reach the other saved profile. Linked messages share read receipts, edits and reactions. Earlier history stays separate."
                             : "New messages stay in this inbox until both profiles enable sync.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Toggle("Send as This Person", isOn: Binding(get: { social.isIncoming(username) }, set: { social.setIncoming($0, username: username) }))
                    Text("New messages, photos, videos, and Reels appear as incoming from this person. Turn off to send as yourself. Existing messages are unchanged. This setting is saved for this conversation.").font(.footnote).foregroundStyle(.secondary)
                }
            }.navigationTitle("Chat controls").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.preferredColorScheme(.dark)
    }
}

struct EditChatMessageSheet: View {
    let username: String
    let message: PreviewMessage
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    let saved: (String) -> Void
    @State private var text: String
    @State private var media: StudioMedia?
    @State private var picker = false
    @State private var failed = false

    init(username: String, message: PreviewMessage, saved: @escaping (String) -> Void) {
        self.username = username
        self.message = message
        self.saved = saved
        _text = State(initialValue: message.text)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField(message.attachment == nil ? "Message" : "Attachment Description", text: $text, axis: .vertical).lineLimit(3...8)
                if message.attachment != nil {
                    Button(media?.title ?? "Replace Media") { picker = true }
                }
            }
            .navigationTitle(message.outgoing ? "Edit your message" : "Edit sender’s message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard social.updateMessage(message.id, in: username, text: text, media: media) else {
                            failed = true
                            return
                        }
                        saved(text)
                        dismiss()
                    }.disabled(message.attachment == nil && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Could not save the message", isPresented: $failed) { Button("OK") {} }
            .sheet(isPresented: $picker) { StudioMediaPicker { media = $0 } }
        }.preferredColorScheme(.dark)
    }
}

private struct QuotedChatMessage: View {
    let quote: String
    let source: PreviewMessage?
    let maximumWidth: CGFloat
    @EnvironmentObject private var accounts: AccountStore

    var body: some View {
        if let source, let type = source.attachment {
            let content = source.sharedContent
            let author = content?.authorUsername ?? ""
            let reel = type == "reel" || type == "video"
            let ratio = content?.postID.flatMap { PreviewStudio.shared.post($0)?.aspectRatio } ?? 1.3333
            VStack(alignment: .leading, spacing: 0) {
                if !author.isEmpty && !reel {
                    HStack(spacing: 7) {
                        let profile = accounts.profile(for: author)
                        AccountAvatar(profile: profile, size: 20)
                        Text(author).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        if profile?.verified == true { VerificationBadge(size: 10) }
                    }.frame(height: 36).padding(.horizontal, 8)
                }
                MediaThumbnail(content: ConversationMediaItem(message: source, originalIndex: 0).content)
                    .aspectRatio(reel ? 0.5625 : min(1.91, max(0.75, CGFloat(ratio))), contentMode: .fit)
                    .overlay { if reel { Image(systemName: "play.fill").font(.system(size: 21)) } }
                if let caption = content?.caption, !caption.isEmpty, !reel {
                    (Text(author).fontWeight(.semibold) + Text(" " + caption))
                        .font(.system(size: 13)).lineLimit(1).padding(8)
                }
            }.frame(width: reel ? min(maximumWidth, 107) : maximumWidth)
                .background(Color(white: 0.088)).clipShape(RoundedRectangle(cornerRadius: 12))
                .compositingGroup().opacity(0.5)
        } else {
            Text(verbatim: source?.text ?? quote).font(.system(size: 14)).foregroundStyle(Palette.muted).lineLimit(3)
                .padding(11).background(Palette.surface.opacity(0.62), in: RoundedRectangle(cornerRadius: 15))
        }
    }
}

enum ConversationTimestamp {
    static func startsGroup(_ date: Date, after previous: Date) -> Bool {
        !Calendar.current.isDate(date, inSameDayAs: previous) || date.timeIntervalSince(previous) >= 20 * 60
    }

    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute().locale(Locale(identifier: "en_US_POSIX")))
            .replacingOccurrences(of: "\u{202F}", with: " ").uppercased()
    }

    static func label(for date: Date, now: Date = .now) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        let locale = Locale(identifier: "en_US")
        let time = Self.time(date)
        if days == 0 { return time }
        if days == 1 { return "YESTERDAY " + time }
        if (2...6).contains(days) { return date.formatted(.dateTime.weekday(.abbreviated).locale(locale)).uppercased() + " " + time }
        let day = calendar.isDate(date, equalTo: now, toGranularity: .year)
            ? date.formatted(.dateTime.month(.abbreviated).day().locale(locale))
            : date.formatted(.dateTime.month(.abbreviated).day().year().locale(locale))
        return day.uppercased() + " AT " + time
    }
}

// These are hit-test data, not view state. Scrolling should not rebuild the chat.
private final class MessageFrames {
    var rects = [UUID: CGRect]()
    func contains(_ point: CGPoint) -> Bool {
        point.x > ChatSwipe.edge && rects.values.contains { $0.insetBy(dx: -6, dy: -4).contains(point) }
    }
}

private struct MessageFrameKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

private enum ChatSwipe {
    static let edge: CGFloat = 32

    static func isHorizontal(_ delta: CGSize) -> Bool {
        delta.width > abs(delta.height) * 1.55
    }

    static func goesBack(_ value: DragGesture.Value, onMessage: Bool) -> Bool {
        guard !onMessage else { return false }
        let dx = value.translation.width
        guard isHorizontal(value.translation), value.predictedEndTranslation.width >= dx * 0.7 else { return false }
        // The leading edge always navigates. Longer swipes can start in empty space.
        if value.startLocation.x <= edge {
            return dx >= 64 || (dx >= 30 && value.predictedEndTranslation.width > 135)
        }
        return dx >= 112 || (dx >= 86 && value.predictedEndTranslation.width > 210)
    }
}

private struct SwipeToReply: ViewModifier {
    let outgoing: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var shift: CGFloat = 0
    private var sign: CGFloat { outgoing ? -1 : 1 }
    func body(content: Content) -> some View {
        content.offset(x: sign * shift)
            .background(alignment: outgoing ? .trailing : .leading) {
                Image(systemName: "arrowshape.turn.up.left.fill")
                    .foregroundStyle(Palette.muted).opacity(min(1, Double(shift) / 44))
                    .scaleEffect(min(1, shift / 44)).padding(.horizontal, 8)
            }
            .animation(reduceMotion || shift != 0 ? nil : .spring(duration: 0.23, bounce: 0.09), value: shift)
            .simultaneousGesture(DragGesture(minimumDistance: 18, coordinateSpace: .global)
                .updating($shift) { value, offset, _ in
                    let dx = sign * value.translation.width
                    if value.startLocation.x > ChatSwipe.edge, dx > abs(value.translation.height) * 1.45 { offset = min(58, dx * 0.8) }
                }
                .onEnded { value in
                    let dx = sign * value.translation.width
                    if value.startLocation.x > ChatSwipe.edge, dx > 55, dx > abs(value.translation.height) * 1.45 { action() }
                })
            .accessibilityAction(named: "Reply", action)
    }
}

private struct ConversationAppearance {
    let night: Bool
    var base: Color { night ? Color(red: 0.035, green: 0.078, blue: 0.147) : Palette.background }
    var bubble: Color { night ? Color(red: 0.155, green: 0.21, blue: 0.326) : Palette.field }
    var sent: Color { night ? Color(red: 0, green: 0.63, blue: 0.87) : Palette.outgoing }
    var camera: Color { night ? Color(red: 0.0, green: 0.68, blue: 0.9) : Color(red: 0.32, green: 0.28, blue: 1) }
    var composer: Color { night ? Color(red: 0.12, green: 0.13, blue: 0.175) : Palette.chatBackground }
}

private struct ConversationBackdrop: View {
    let night: Bool
    @State private var clouds: CGImage?
    var body: some View {
        ConversationAppearance(night: night).base
            .overlay {
                if night, let clouds {
                    Image(decorative: clouds, scale: 1, orientation: .up).resizable().scaledToFill()
                        .accessibilityHidden(true)
                }
            }.clipped()
            .task(id: night) {
                guard night else { return }
                let image = await Task.detached(priority: .userInitiated) { NightClouds.image }.value
                guard !Task.isCancelled else { return }
                clouds = image
            }
    }
}

// Cached, locally generated texture. Message content and photos never enter
// the renderer. The field is sampled once, independently of scrolling.
private enum NightClouds {
    static let image: CGImage? = {
        let width = 384, height = 832
        func hash(_ x: Int, _ y: Int) -> Double {
            var h = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263)
            h = (h ^ (h >> 13)) &* 1274126177
            return Double(h ^ (h >> 16)) / Double(UInt32.max)
        }
        func noise(_ x: Double, _ y: Double) -> Double {
            let a = Int(floor(x)), b = Int(floor(y))
            let xf = x - Double(a), yf = y - Double(b)
            let t = xf * xf * (3 - 2 * xf), u = yf * yf * (3 - 2 * yf)
            let l = hash(a, b) * (1 - t) + hash(a + 1, b) * t
            let r = hash(a, b + 1) * (1 - t) + hash(a + 1, b + 1) * t
            return l * (1 - u) + r * u
        }
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for j in 0..<height {
            for i in 0..<width {
                let x = Double(i) / Double(width), y = Double(j) / Double(height)
                var cloud = 0.0, amp = 0.52, scale = 5.0
                for _ in 0..<6 {
                    cloud += amp * noise(x * scale, y * scale * 2.16)
                    amp *= 0.54
                    scale *= 2.13
                }
                let distance = min(abs(y - 0.17 - 0.1 * x), abs(y - 0.79 + 0.33 * x))
                let edge = max(0, 1 - distance * 4.2) * (1 - 0.76 * x)
                let glow = min(1, pow(max(0, cloud - 0.2) * 1.44, 4.0) * edge * edge)
                let off = (j * width + i) * 4
                bytes[off] = UInt8(9 + 83 * glow * glow)
                bytes[off + 1] = UInt8(20 + 120 * glow)
                bytes[off + 2] = UInt8(37 + 191 * sqrt(glow))
            }
        }
        guard let data = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }()
}

private struct ChatAppearanceSheet: View {
    let username: String
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var night = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Theme") {
                    HStack(spacing: 14) {
                        choice(false, "Default")
                        choice(true, "Night sky")
                    }.padding(.vertical, 6)
                }
                Section("Nickname") {
                    TextField("Name in this chat", text: $name).onChange(of: name) { _, new in
                        if new.count > 60 { name = String(new.prefix(60)) }
                    }
                }
            }.navigationTitle("Customize").navigationBarTitleDisplayMode(.inline)
                .onAppear {
                    let settings = social.chatSettings(username)
                    name = settings.nickname ?? ""
                    night = settings.nightSky == true
                }.toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
                            social.customizeChat(username) {
                                $0.nightSky = night
                                $0.nickname = value.isEmpty ? nil : value
                            }
                            dismiss()
                        }
                    }
                }
        }.preferredColorScheme(.dark)
    }
    private func choice(_ selected: Bool, _ label: String) -> some View {
        let theme = ConversationAppearance(night: selected)
        return Button { night = selected } label: {
            VStack {
                ConversationBackdrop(night: selected).frame(height: 132)
                    .overlay {
                        VStack(spacing: 10) {
                            Capsule().fill(theme.bubble).frame(width: 60, height: 22).frame(maxWidth: .infinity, alignment: .leading)
                            Capsule().fill(theme.sent).frame(width: 57, height: 22).frame(maxWidth: .infinity, alignment: .trailing)
                        }.padding(12)
                    }.clipShape(RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(night == selected ? Palette.linkBlue : .clear, lineWidth: 2))
                Text(label).font(.system(size: 14, weight: .medium))
            }
        }.buttonStyle(.plain).accessibilityAddTraits(night == selected ? .isSelected : [])
    }
}
