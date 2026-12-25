import SwiftUI

private let worldView = AtlasCamera()

struct NotesMapScreen: View {
    @EnvironmentObject private var social: PreviewSocialStore
    @EnvironmentObject private var accounts: AccountStore
    @ObservedObject private var studio = PreviewStudio.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = worldView
    @State private var centered: String?
    @State private var query = ""
    @State private var expanded = false
    @State private var filter: Filter = .everyone
    @State private var selection: NoteSelection?
    @FocusState private var searching: Bool
    private enum Filter: String, CaseIterable {
        case everyone = "Everyone"
        case notes = "With notes"
        case pinned = "On map"
    }

    private var owner: String { accounts.current.username }
    private var pins: [NotePin] {
        social.noteUsernames.compactMap { name in
            guard let place = social.note(for: name).details.place, place.isValid else { return nil }
            return NotePin(id: name, place: place)
        }
    }

    private var people: [String] {
        let saved = accounts.savedProfiles.map(\.username)
        let chats = Array(social.conversations.keys)
        let examples = social.usesSampleInbox ? PreviewContact.examples.map(\.username) : []
        let preferences = studio.preferences(owner)
        let related = preferences.followers + preferences.following
        let contacts = Set(saved + chats + examples + related).filter(AccountStore.isPublicHandle).sorted()
        let term = AccountStore.normalized(query)
        var seen = Set<String>()
        return ([owner] + social.noteUsernames + contacts).filter { name in
            guard seen.insert(name).inserted else { return false }
            if filter == .notes && social.note(for: name).isEmpty { return false }
            if filter == .pinned && social.note(for: name).details.place == nil { return false }
            if term.isEmpty { return true }
            let note = social.note(for: name)
            let searchable = [name, displayName(name), note.summary, note.details.place?.name ?? ""]
            return searchable.contains { $0.localizedCaseInsensitiveContains(term) }
        }
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                header
                if !expanded {
                    map.frame(height: min(415, geometry.size.height * 0.44))
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .padding(.horizontal, 10)
                        .transition(.opacity)
                }
                drawer
            }
        }
        .background(Palette.background.ignoresSafeArea())
        .foregroundStyle(.white).preferredColorScheme(.dark)
        .onChange(of: pins, initial: true) { _, _ in showAllPins() }
        .onChange(of: searching) { _, focused in if focused { setExpanded(true) } }
        .onChange(of: owner) { _, _ in dismiss() }
        .sheet(item: $selection) { InboxNoteEditor(selection: $0, edit: true) }
        .accessibilityAction(.escape) { dismiss() }
    }

    private var header: some View {
        HStack {
            GlassCircleButton(symbol: "xmark", label: "Close map") { dismiss() }
            Spacer()
            VStack(spacing: 2) {
                Text("Notes map").font(.system(size: 17, weight: .bold))
                Text("Local pins · @" + owner).font(.system(size: 12)).foregroundStyle(Palette.muted)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            GlassCircleButton(symbol: "square.and.pencil", label: "Edit your note") { edit(owner) }
        }.padding(.horizontal, 14).padding(.vertical, 8)
    }

    private var map: some View {
        let groups = NotePin.grouped(pins)
        return OfflineMap(position: $position) { transform in
            ForEach(groups, id: \.first?.id) { group in
                if let pin = group.first(where: { $0.id == centered }) ?? group.first {
                    let location = pin.place.worldPoint.applying(transform)
                    pinMarker(group, front: pin, showBubble: centered == pin.id || groups.count <= 2)
                        .frame(width: 100, height: 120, alignment: .bottom)
                        .position(x: location.x, y: location.y - 60)
                        .zIndex(centered == pin.id ? 1 : 0)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            Button { showAllPins() } label: {
                Image(systemName: "scope").font(.system(size: 20, weight: .semibold))
                    .frame(width: 44, height: 44).background(.regularMaterial, in: Circle())
            }.buttonStyle(.plain).padding(12).accessibilityLabel("Show all pins")
        }
        .overlay(alignment: .bottom) {
            if pins.isEmpty {
                Button { edit(owner) } label: {
                    Label("Pin your first note", systemImage: "mappin.and.ellipse")
                        .font(.system(size: 14, weight: .semibold)).padding(.horizontal, 17)
                        .frame(height: 43).foregroundStyle(NoteTone.seafoam.ink)
                        .background(NoteTone.seafoam.color, in: Capsule())
                }.buttonStyle(SubtlePressStyle()).padding(.bottom, 38)
            }
        }
    }

    @ViewBuilder
    private func pinMarker(_ group: [NotePin], front: NotePin, showBubble: Bool) -> some View {
        if group.count == 1 {
            Button { edit(front.id) } label: {
                markerLabel(front, count: 1, showBubble: showBubble)
            }.buttonStyle(SubtlePressStyle())
                .accessibilityLabel(displayName(front.id) + ", " + front.place.label)
        } else {
            Menu {
                ForEach(group) { pin in
                    Button("@" + pin.id) { edit(pin.id) }
                }
            } label: {
                markerLabel(front, count: group.count, showBubble: showBubble)
            }.buttonStyle(.plain).accessibilityLabel("\(group.count) notes here. Choose an account")
        }
    }

    private func markerLabel(_ pin: NotePin, count: Int, showBubble: Bool) -> some View {
        let note = social.note(for: pin.id)
        let accent = note.details.tone == .charcoal ? Color.white : note.details.tone.color
        return VStack(spacing: 0) {
            if showBubble {
                NoteBubble(note: note).frame(width: 94).padding(.bottom, 5).zIndex(1)
            }
            AccountAvatar(profile: accounts.profile(for: pin.id), size: 44)
                .overlay(Circle().stroke(accent, lineWidth: 2))
                .overlay(alignment: .topTrailing) {
                    if count > 1 {
                        Text(count > 99 ? "99+" : String(count)).font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white).padding(.horizontal, 5).frame(minWidth: 20, minHeight: 20)
                            .background(Color.indigo, in: Capsule()).overlay(Capsule().stroke(.white, lineWidth: 1))
                            .offset(x: 7, y: -4)
                    }
                }
            Circle().fill(accent).frame(width: 7, height: 7).padding(.top, 3)
        }
        .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
    }

    private var drawer: some View {
        VStack(spacing: 0) {
            Button { setExpanded(!expanded) } label: {
                Capsule().fill(.white.opacity(0.28)).frame(width: 38, height: 4)
                    .frame(maxWidth: .infinity).frame(height: 23).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(expanded ? "Show map" : "Expand accounts")
            .simultaneousGesture(DragGesture(minimumDistance: 8).onEnded { event in
                if abs(event.translation.height) > 12 { setExpanded(event.translation.height < 0) }
            })
            HStack(spacing: 10) {
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                    TextField("Search accounts, notes or places", text: $query)
                        .focused($searching).font(.system(size: 15)).submitLabel(.search)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onSubmit { searching = false }
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .foregroundStyle(Palette.muted).accessibilityLabel("Clear search")
                    }
                }.padding(.horizontal, 14).frame(height: 42).background(Palette.surface, in: Capsule())
                Button { setExpanded(!expanded) } label: {
                    Image(systemName: expanded ? "map" : "list.bullet")
                        .font(.system(size: 18, weight: .medium)).frame(width: 44, height: 44)
                        .background(Palette.surface, in: Circle())
                }.buttonStyle(.plain).accessibilityLabel(expanded ? "Show map" : "Expand accounts")
            }.padding(.horizontal, 14)
            Picker("Filter accounts", selection: $filter) {
                ForEach(Filter.allCases, id: \.self) { filter in Text(filter.rawValue).tag(filter) }
            }.pickerStyle(.segmented).padding(.horizontal, 15).padding(.vertical, 12)
            let matches = people
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(matches, id: \.self) { username in row(username) }
                    if matches.isEmpty && filter == .everyone && AccountStore.isPublicHandle(AccountStore.normalized(query)) {
                        let username = AccountStore.normalized(query)
                        Button { edit(username) } label: {
                            Label("Add a local note for @" + username, systemImage: "plus.circle")
                                .font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.linkBlue)
                                .padding(.vertical, 16).frame(maxWidth: .infinity)
                        }.buttonStyle(.plain)
                    } else if matches.isEmpty {
                        Text(filter == .pinned && query.isEmpty ? "Add a place when editing a note to pin it here." : "No matching accounts")
                            .font(.subheadline).foregroundStyle(Palette.muted)
                            .multilineTextAlignment(.center).padding(24)
                    }
                }.padding(.horizontal, 16).padding(.bottom, 16)
            }.scrollDismissesKeyboard(.immediately).scrollIndicators(.hidden)
        }
    }

    private func row(_ username: String) -> some View {
        let note = social.note(for: username)
        let profile = accounts.profile(for: username)
        return HStack(spacing: 12) {
            Button { edit(username) } label: {
                HStack(spacing: 12) {
                    AccountAvatar(profile: profile, size: 47)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Text(displayName(username)).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                            if profile?.verified == true { VerificationBadge(size: 13) }
                        }
                        Text(note.isEmpty ? "Add a note" : note.summary)
                            .font(.system(size: 14)).foregroundStyle(Palette.muted)
                            .lineLimit(1)
                        if let place = note.details.place {
                            HStack(spacing: 4) {
                                Image(systemName: "mappin")
                                Text(place.label).lineLimit(1)
                            }.font(.system(size: 12, weight: .medium)).foregroundStyle(NoteTone.seafoam.color)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: note.isEmpty ? "plus" : "pencil")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(note.isEmpty ? Palette.muted : note.details.tone == .charcoal ? .white : note.details.tone.color)
                        .frame(width: 30)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if let place = note.details.place {
                Button { center(username, at: place) } label: {
                    Image(systemName: "mappin.circle.fill").font(.system(size: 25))
                        .foregroundStyle(NoteTone.seafoam.color).frame(width: 44, height: 44)
                }.buttonStyle(.plain).accessibilityLabel("Show " + place.label + " on map")
            }
        }.padding(.vertical, 9)
    }

    private func displayName(_ username: String) -> String {
        if username == owner { return "Your note" }
        return accounts.profile(for: username)?.name ?? PreviewContact.find(username).name
    }

    private func setExpanded(_ value: Bool) {
        if !value { searching = false }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { expanded = value }
    }

    private func edit(_ username: String) {
        searching = false
        selection = social.selectNote(username)
    }

    private func center(_ username: String, at place: NotePlace) {
        setExpanded(false)
        centered = username
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { position = place.camera }
    }

    private func showAllPins() {
        centered = nil
        position = .fit(pins.map(\.place))
    }
}

struct NotePlacePicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var position: AtlasCamera
    @State private var place: NotePlace?
    @State private var query = ""
    @State private var results: [AtlasCity] = []
    @State private var searching = false
    @State private var searchFailed = false
    @State private var searchTask: Task<Void, Never>?
    @FocusState private var searchFocused: Bool
    let choose: (NotePlace) -> Void

    init(initial: NotePlace?, choose: @escaping (NotePlace) -> Void) {
        _place = State(initialValue: initial)
        _position = State(initialValue: initial?.camera ?? worldView)
        self.choose = choose
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchBar
                OfflineMap(position: $position, pick: pick) { transform in
                    if let place {
                        let point = place.worldPoint.applying(transform)
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 32)).symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .indigo).shadow(radius: 4)
                            .position(x: point.x, y: point.y - 16).allowsHitTesting(false)
                            .accessibilityLabel(place.label)
                    }
                }.overlay(alignment: .top) { searchResults }
                if let selected = place {
                    HStack(spacing: 10) {
                        Image(systemName: "mappin.circle.fill").font(.title2).foregroundStyle(NoteTone.seafoam.color)
                        TextField("Place name (optional)", text: Binding(
                            get: { place?.name ?? "" },
                            set: { place?.name = String($0.prefix(80)) }
                        ))
                        Button { place = nil } label: { Image(systemName: "xmark.circle.fill").frame(width: 40, height: 44) }
                            .foregroundStyle(Palette.muted).accessibilityLabel("Clear " + selected.label)
                    }.padding(.horizontal, 16).padding(.vertical, 8)
                } else {
                    Text("Tap the map to drop a pin or search offline.").font(.subheadline).foregroundStyle(Palette.muted).padding(18)
                }
            }.background(Palette.background)
                .navigationTitle("Choose a place").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Set pin") {
                            guard var place, place.isValid else { return }
                            place.name = place.name.trimmingCharacters(in: .whitespacesAndNewlines)
                            choose(place)
                            dismiss()
                        }.disabled(place == nil)
                    }
                }
        }.preferredColorScheme(.dark).onDisappear { searchTask?.cancel() }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
            TextField("Search cities or enter lat, lon", text: $query)
                .submitLabel(.search).focused($searchFocused).onSubmit(search)
                .onChange(of: query) { _, _ in clearResults() }
            if searching { ProgressView() }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .foregroundStyle(Palette.muted).accessibilityLabel("Clear search")
            }
        }.padding(.horizontal, 14).frame(height: 44).background(Palette.surface, in: Capsule())
            .padding(.horizontal, 14).padding(.vertical, 10)
    }

    @ViewBuilder private var searchResults: some View {
        if searchFailed {
            Text("No results. Try another place or tap the map.")
                .font(.footnote).padding(14).background(.regularMaterial, in: Capsule()).padding(.top, 8)
        } else if !results.isEmpty {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(results) { item in
                        Button {
                            pick(item.place)
                            if let place { position = place.camera }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "mappin.and.ellipse").foregroundStyle(NoteTone.seafoam.color)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.place.name).font(.system(size: 15, weight: .medium)).lineLimit(1)
                                    if !item.region.isEmpty {
                                        Text(item.region).font(.caption).foregroundStyle(Palette.muted).lineLimit(2)
                                    }
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 15)
                                .padding(.vertical, 11).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }.frame(maxHeight: 220).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18)).padding(10)
        }
    }

    private func clearResults() {
        searchTask?.cancel()
        results = []
        searchFailed = false
        searching = false
    }

    private func pick(_ value: NotePlace) {
        guard value.isValid else { return }
        clearResults()
        searchFocused = false
        query = ""
        place = value
    }

    private func search() {
        clearResults()
        searchFocused = false
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        searching = true
        searchTask = Task { @MainActor in
            let matches = await Task.detached(priority: .userInitiated) {
                OfflineAtlas.shared.search(term)
            }.value
            guard !Task.isCancelled else { return }
            results = matches
            searchFailed = matches.isEmpty
            searching = false
        }
    }
}
