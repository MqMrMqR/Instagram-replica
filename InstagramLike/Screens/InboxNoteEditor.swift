import SwiftUI

struct InboxNoteEditor: View {
    let selection: NoteSelection
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft: InboxNote
    @State private var editing: Bool
    @State private var reply = ""
    @State private var choosingPlace = false
    @State private var confirmDelete = false
    @State private var confirmDiscard = false
    @State private var saveFailed = false
    @FocusState private var focused: Field?
    private enum Field { case text, artist, emoji, reply }

    init(selection: NoteSelection, edit: Bool = false) {
        self.selection = selection
        _draft = State(initialValue: selection.note)
        _editing = State(initialValue: edit || selection.username == selection.owner || selection.note.isEmpty)
    }

    private var profile: PublicProfile? { accounts.profile(for: selection.username) }
    private var hasChanges: Bool { draft != selection.note || !reply.isEmpty }
    private var canReply: Bool { !reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    NotePortrait(profile: profile, note: draft, diameter: 92, expanded: true,
                                 placeholder: draft.details.isMusic ? "Song title" : "What's on your mind?")
                        .onTapGesture { if editing { focused = .text } }
                        .padding(.top, 10)
                    if editing { editor } else { preview }
                }
                .padding(.horizontal, 20).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(selection.owner == selection.username ? "Your note" : "@" + selection.username)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(editing ? "Cancel" : "Close") {
                        if hasChanges { confirmDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if editing {
                        Button("Save") { save(draft) }.disabled(draft.isEmpty || draft == selection.note)
                    } else {
                        Button("Edit") {
                            editing = true
                            focused = .text
                        }.disabled(!reply.isEmpty)
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = nil }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents(editing ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(hasChanges)
        .onChange(of: accounts.current.username) { _, _ in dismiss() }
        .fullScreenCover(isPresented: $choosingPlace) {
            NotePlacePicker(initial: draft.details.place) { place in draft.details.place = place }
        }
        .confirmationDialog("Delete this note and its pin?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete note", role: .destructive) { save(InboxNote()) }
        }
        .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { dismiss() }
        }
        .alert("Couldn’t save changes", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check available storage and confirm the original account and note are still open.")
        }
    }

    private var editor: some View {
        VStack(spacing: 18) {
            Picker("Note type", selection: $draft.details.isMusic) {
                Label("Text", systemImage: "textformat").tag(false)
                Label("Music", systemImage: "music.note").tag(true)
            }.pickerStyle(.segmented)
                .onChange(of: draft.details.isMusic) { _, music in
                    if music && draft.details.tone == .charcoal { draft.details.tone = .cobalt }
                }

            VStack(spacing: 10) {
                TextField(draft.details.isMusic ? "Song title" : "Write a note", text: $draft.text, axis: .vertical)
                    .lineLimit(1...4).focused($focused, equals: .text)
                    .onChange(of: draft.text) { _, text in
                        if text.count > InboxNote.limit { draft.text = String(text.prefix(InboxNote.limit)) }
                    }
                if draft.details.isMusic {
                    Divider()
                    TextField("Artist", text: $draft.details.artist)
                        .focused($focused, equals: .artist)
                        .onChange(of: draft.details.artist) { _, name in
                            if name.count > InboxNote.limit { draft.details.artist = String(name.prefix(InboxNote.limit)) }
                        }
                }
                HStack {
                    if draft.details.isMusic { Text("Song label only").font(.caption) }
                    Spacer()
                    Text("\(draft.text.count)/\(InboxNote.limit)").font(.caption.monospacedDigit())
                }.foregroundStyle(Palette.muted)
            }.padding(15).background(Palette.surface.opacity(0.66), in: RoundedRectangle(cornerRadius: 18))

            HStack(spacing: 10) {
                Text("Bubble emoji").font(.system(size: 14, weight: .medium))
                Spacer()
                TextField("🙂", text: Binding(get: { draft.details.emoji ?? "" }, set: { value in
                    draft.details.emoji = value.trimmingCharacters(in: .whitespacesAndNewlines).last.map(String.init)
                })).multilineTextAlignment(.center).font(.system(size: 22)).focused($focused, equals: .emoji)
                    .frame(width: 50, height: 42).background(Palette.field, in: Capsule())
                if draft.details.emoji != nil {
                    Button { draft.details.emoji = nil } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted)
                    }.accessibilityLabel("Remove bubble emoji")
                }
            }.padding(.horizontal, 4)
            HStack(spacing: 2) {
                ForEach(NoteTone.allCases, id: \.self) { tone in
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) { draft.details.tone = tone }
                    } label: {
                        Circle().fill(tone.color).frame(width: 31, height: 31)
                            .overlay(Circle().strokeBorder(.white.opacity(0.2), lineWidth: 1))
                            .overlay {
                                if tone == draft.details.tone {
                                    Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(tone.ink)
                                }
                            }
                            .frame(width: 44, height: 44).contentShape(Circle())
                    }.buttonStyle(SubtlePressStyle())
                        .accessibilityLabel(tone.rawValue.capitalized)
                        .accessibilityAddTraits(tone == draft.details.tone ? [.isSelected] : [])
                }
            }.selectionFeedback(trigger: draft.details.tone)

            HStack(spacing: 12) {
                Button {
                    focused = nil
                    choosingPlace = true
                } label: {
                    HStack(spacing: 12) {
                        NotesMapBadge(diameter: 35)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(draft.details.place?.label ?? "Add a map pin").font(.system(size: 15, weight: .semibold)).lineLimit(1)
                            Text(draft.details.place == nil ? "Choose a place manually" : "Change place")
                                .font(.system(size: 13)).foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 0)
                        if draft.details.place == nil {
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
                        }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                if draft.details.place != nil {
                    Button { draft.details.place = nil } label: {
                        Image(systemName: "xmark.circle.fill").font(.title3).frame(width: 44, height: 44)
                    }.buttonStyle(.plain).foregroundStyle(Palette.muted).accessibilityLabel("Remove pin")
                }
            }.padding(14).background(Palette.surface.opacity(0.66), in: RoundedRectangle(cornerRadius: 18))

            if selection.owner != selection.username {
                Text("Edits only affect how this note appears in your current account.")
                    .font(.caption).foregroundStyle(Palette.muted)
            }
            if social.hasLocalNote(for: selection.username) {
                Button("Delete note", role: .destructive) { confirmDelete = true }.frame(minHeight: 44)
            }
        }
    }

    private var preview: some View {
        VStack(spacing: 18) {
            if let place = draft.details.place {
                Label(place.label, systemImage: "mappin").font(.subheadline).foregroundStyle(Palette.muted)
            }
            HStack(spacing: 12) {
                ForEach(["❤️", "😂", "🔥", "👏", "🥹"], id: \.self) { emoji in
                    Button { reply.append(emoji) } label: { Text(emoji).font(.title2).frame(width: 44, height: 44) }
                        .buttonStyle(SubtlePressStyle())
                }
            }
            HStack(spacing: 8) {
                TextField("Reply to this note", text: $reply, axis: .vertical)
                    .focused($focused, equals: .reply).lineLimit(1...4)
                Button {
                    if social.replyToNote(selection, text: reply) { dismiss() } else { saveFailed = true }
                } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
                        .foregroundStyle(canReply ? NoteTone.iris.color : Palette.muted)
                        .frame(width: 44, height: 44)
                }.buttonStyle(.plain).disabled(!canReply).accessibilityLabel("Send local reply")
            }.padding(.leading, 16).padding(.trailing, 3).padding(.vertical, 3)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 24))
            Text("Replies appear in this account’s local chat.").font(.caption).foregroundStyle(Palette.muted)
        }
    }

    private func save(_ note: InboxNote) {
        if social.saveNote(note, selection: selection) { dismiss() } else { saveFailed = true }
    }
}
