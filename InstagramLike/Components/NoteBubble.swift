import SwiftUI

extension NoteTone {
    var color: Color {
        switch self {
        case .charcoal: return Palette.surface
        case .cobalt: return Color(red: 0.119, green: 0.169, blue: 0.696)
        case .iris: return Color(red: 0.77, green: 0.67, blue: 1)
        case .seafoam: return Color(red: 0.55, green: 0.9, blue: 0.81)
        case .peach: return Color(red: 1, green: 0.8, blue: 0.6)
        case .rose: return Color(red: 1, green: 0.7, blue: 0.8)
        }
    }

    var ink: Color {
        self == .charcoal || self == .cobalt ? .white : Color(red: 0.09, green: 0.065, blue: 0.15)
    }
}

struct NoteBubble: View {
    let note: InboxNote
    var expanded = false
    var placeholder = "Add a note"
    var onProfile = false
    private var tone: NoteTone { note.details.tone }
    private var music: Bool { note.details.isMusic }
    private var subtitle: Bool { music && !note.details.artist.isEmpty }
    private var twoLines: Bool { placeholder.contains("\n") }
    private var compactWidth: CGFloat { music ? 94 : (note.isEmpty && twoLines ? 64 : 55) }

    var body: some View {
        if onProfile && !music && !expanded {
            compactProfileText
        } else {
            decorated(regularText)
                .padding(.top, onProfile ? 4 : 0)
        }
    }

    private func decorated<Content: View>(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: expanded ? 24 : 17, style: .continuous)
        return content
        .background {
            shape.fill(tone.color)
                .overlay(shape.fill(LinearGradient(colors: [.white.opacity(tone == .charcoal ? 0.089 : 0.03), .clear, .clear],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.38), .white.opacity(0.045), .clear],
                                                           startPoint: .topLeading, endPoint: .bottom), lineWidth: 0.85))
                .overlay {
                    GeometryReader { frame in
                        let x = onProfile ? 19 : min(frame.size.width * 0.3, expanded ? 42 : 19)
                        Circle().fill(tone.color).frame(width: 16, height: 15)
                            .position(x: x, y: frame.size.height - 1.5)
                        Circle().fill(tone.color).frame(width: 6, height: 6)
                            .position(x: x + 3, y: frame.size.height + 11)
                    }
                }
                .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
        }
        .overlay(alignment: .topLeading) {
            if let emoji = note.details.emoji, !emoji.isEmpty {
                Text(verbatim: emoji).font(.system(size: expanded ? 27 : 18))
                    .rotationEffect(.degrees(-13)).offset(x: expanded ? -9 : -6, y: expanded ? -13 : -10)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var compactProfileText: some View {
        let message = note.isEmpty ? placeholder : note.text
        return ViewThatFits(in: .horizontal) {
            if !message.contains("\n") {
                decorated(Text(verbatim: message).font(.system(size: 12))
                    .lineLimit(1).fixedSize().padding(.horizontal, 10.5).frame(minWidth: 55, minHeight: 31))
            }
            decorated(Text(verbatim: message).font(.system(size: 11)).lineLimit(2)
                .truncationMode(.tail).multilineTextAlignment(.center)
                .padding(.horizontal, 7).frame(width: 69, height: 42))
                .padding(.top, 4)
        }
        .foregroundStyle(note.isEmpty && tone == .charcoal ? Palette.muted : tone.ink)
    }

    private var regularText: some View {
        VStack(spacing: expanded ? 4 : 1) {
            HStack(spacing: 4) {
                if music { NoteWaveform().frame(width: expanded ? 14 : 9, height: expanded ? 14 : 9) }
                Text(verbatim: note.isEmpty ? placeholder : note.text)
                    .font(.system(size: expanded ? 17 : (twoLines ? 11 : 12), weight: music ? .semibold : .regular))
                    .lineLimit(expanded ? nil : (subtitle ? 1 : 2)).truncationMode(.tail)
                    .minimumScaleFactor(expanded ? 1 : 0.93)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(note.isEmpty && tone == .charcoal ? Palette.muted : tone.ink)
            }
            if subtitle {
                Text(verbatim: note.details.artist).font(.system(size: expanded ? 14 : 11))
                    .foregroundStyle(tone.ink.opacity(0.7)).lineLimit(expanded ? nil : 1)
                    .multilineTextAlignment(.center)
            }
        }
        .foregroundStyle(tone.ink)
        .padding(.horizontal, expanded ? 18 : (twoLines ? 8 : 9)).padding(.vertical, expanded ? 13 : 6)
        .frame(minWidth: expanded ? 105 : compactWidth, minHeight: expanded ? 50 : (subtitle ? 48 : (twoLines ? 42 : 31)))
        .fixedSize(horizontal: false, vertical: true)
    }
}

// Lay out the picture below the real height of the note. Its tail always
// overlaps the same corner, whether the caption needs one or two lines.
extension View {
    func profileNote(note: InboxNote, isOwn: Bool = true, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: -19.5) {
            Button(action: action) {
                NoteBubble(note: note, placeholder: "Inspo\nneeded…", onProfile: true)
                    .frame(maxWidth: 84.5, alignment: .leading)
            }
            .buttonStyle(SubtlePressStyle()).accessibilityLabel(isOwn ? "Edit your note" : "View note")
            .accessibilityValue(note.summary)
            .padding(.leading, 1.5).zIndex(1)
            self
        }.frame(width: 86, alignment: .leading)
    }
}

private struct NoteWaveform: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playing = false
    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: proxy.size.width * 0.15) {
                ForEach(0..<3, id: \.self) { index in
                    let high = index == 1 ? playing : !playing
                    Capsule().frame(width: proxy.size.width * 0.18, height: proxy.size.height * (high ? 0.96 : 0.44))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.38 + 0.08 * Double(index)).repeatForever(autoreverses: true), value: playing)
                }
            }.frame(width: proxy.size.width, height: proxy.size.height)
        }.onAppear { playing = !reduceMotion }.onChange(of: reduceMotion) { _, value in playing = !value }
            .accessibilityHidden(true)
    }
}

struct NotePortrait: View {
    let profile: PublicProfile?
    let note: InboxNote
    var diameter: CGFloat = 78
    var expanded = false
    var placeholder = "Add a note"
    var showPin = true

    var body: some View {
        Group {
            if expanded {
                VStack(spacing: 6) {
                    NoteBubble(note: note, expanded: true, placeholder: placeholder).frame(maxWidth: 268).zIndex(1)
                    picture
                }
            } else {
                picture.frame(width: 96, height: diameter + 32, alignment: .bottom)
                    .overlay(alignment: .top) {
                        NoteBubble(note: note, placeholder: placeholder)
                            .frame(maxWidth: 94).offset(x: note.isEmpty ? -5 : -2)
                    }
            }
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel(note.isEmpty ? placeholder : note.summary)
    }
    private var picture: some View {
        AccountAvatar(profile: profile, size: diameter)
            .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
            .overlay(alignment: .bottomTrailing) {
                if showPin && !expanded && note.details.place != nil {
                    Image(systemName: "mappin").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white).frame(width: 21, height: 21)
                        .background(Color.indigo, in: Circle()).overlay(Circle().stroke(Palette.background, lineWidth: 2))
                }
            }
    }
}

// A dim world map, centered on the Atlantic. No location request or remote
// tiles are needed to draw the small entry point in the messages row.
struct NotesMapBadge: View {
    var diameter: CGFloat = 82
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(red: 0.13, green: 0.25, blue: 0.43),
                                                   Color(red: 0.11, green: 0.20, blue: 0.37)],
                                         startPoint: .top, endPoint: .bottom))
            Canvas { context, size in
                context.scaleBy(x: size.width / 100, y: size.height / 100)
                for (index, coast) in Self.land.enumerated() {
                    var path = Path()
                    path.addLines(coast)
                    path.closeSubpath()
                    let tint = index >= Self.land.count - 2 ? Color(red: 0.27, green: 0.36, blue: 0.41) :
                        Color(red: 0.105, green: 0.199, blue: 0.166)
                    context.fill(path, with: .color(tint.opacity(0.87)))
                    context.stroke(path, with: .color(.black.opacity(0.14)), lineWidth: 0.4)
                }
            }
            Circle().fill(RadialGradient(colors: [.white.opacity(0.035), .clear, .black.opacity(0.19)],
                                         center: UnitPoint(x: 0.4, y: 0.38), startRadius: 0, endRadius: diameter * 0.68))
        }.frame(width: diameter, height: diameter).clipShape(Circle()).accessibilityHidden(true)
    }
    private static let land: [[CGPoint]] = [
        [1,22, 15,10, 20,14, 18,19, 24,17, 28,19, 25,24, 19,24, 22,28, 26,29, 23,32, 19,34, 17,38, 14,39, 13,45, 11,40, 8,41, 9,46, 13,49, 15,52, 11,51, 6,45, 4,37, 0,35],
        [13,51, 17,48, 24,51, 27,55, 33,57, 32,62, 27,68, 24,75, 19,82, 19,75, 21,69, 20,64, 16,61, 13,56],
        [46,38, 52,36, 57,38, 60,38, 62,43, 66,48, 70,48, 68,53, 64,57, 64,64, 59,70, 56,70, 54,62, 52,56, 53,51, 48,49, 44,50, 41,47, 41,43],
        [42,31, 46,30, 47,27, 51,26, 52,24, 55,25, 52,22, 48,23, 49,18, 55,13, 59,14, 56,20, 61,17, 60,12, 71,14, 78,11, 96,16, 100,27, 97,30, 93,27, 95,35, 92,34, 87,38, 85,44, 88,48, 84,48, 81,42, 79,42, 75,48, 72,41, 68,39, 71,45, 67,46, 62,38, 57,35, 57,32, 54,32, 54,36, 51,33, 50,31, 47,32, 46,35, 42,35],
        [43,22, 45,22, 47,28, 44,27], [41,25, 43,24, 42,28, 40,28], [34,17, 38,16, 38,18, 35,18],
        [67,60, 68,58, 68,63, 66,66], [83,49, 87,53, 91,51, 92,55, 90,57, 85,55],
        [92,62, 98,59, 100,73, 93,70, 91,65], [92,35, 94,31, 94,36, 91,38],
        [24,8, 33,1, 44,2, 40,7, 35,8, 31,15, 28,12],
        [16,94, 26,94, 36,91, 45,94, 60,90, 72,88, 87,92, 83,101, 12,102]
    ].map { coordinates in
        stride(from: 0, to: coordinates.count, by: 2).map { CGPoint(x: coordinates[$0], y: coordinates[$0 + 1]) }
    }
}

struct InboxNoteRail: View {
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    let openNote: (String) -> Void
    let openMap: () -> Void
    var mapSpace: Namespace.ID? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var owner: String { accounts.current.username }
    var body: some View {
        let friends = social.noteUsernames.filter { $0 != owner }
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 22) {
                tile(owner)
                Button(action: openMap) {
                    VStack(spacing: 5) {
                        if let mapSpace {
                            NotesMapBadge().previewZoomSource("map", in: mapSpace, disabled: reduceMotion)
                        } else { NotesMapBadge() }
                        Text("Map").font(.system(size: 12))
                    }.frame(width: 96).contentShape(Rectangle())
                }.padding(.top, 30).buttonStyle(SubtlePressStyle()).accessibilityLabel("Map and notes")
                ForEach(friends, id: \.self) { username in tile(username) }
            }.padding(.horizontal, 13).frame(height: 150, alignment: .top).padding(.top, 16)
        }
        .frame(height: 171, alignment: .top)
    }
    private func tile(_ username: String) -> some View {
        let note = social.note(for: username)
        let own = username == owner
        let profile = accounts.profile(for: username)
        let label = own ? "Your note" : (profile?.name ?? PreviewContact.find(username).name)
        return Button { openNote(username) } label: {
            VStack(spacing: 7) {
                NotePortrait(profile: profile, note: note, placeholder: "Today's\nvibe...", showPin: false)
                VStack(spacing: 4) {
                    Text(verbatim: label).font(.system(size: 12)).lineLimit(1)
                        .foregroundStyle(own ? Palette.muted : .white)
                    if own {
                        HStack(spacing: 3) {
                            Image(systemName: note.details.place == nil ? "location.slash.fill" : "location.fill")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(note.details.place == nil ? Palette.notification : Palette.actionBlue)
                            Text(note.details.place?.label ?? "Location off").lineLimit(1)
                        }.font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white)
                    }
                }
            }.frame(width: 96).contentShape(Rectangle())
        }.buttonStyle(SubtlePressStyle())
            .accessibilityLabel(label)
            .accessibilityValue(note.isEmpty ? "Add a note" : note.summary)
            .accessibilityHint(own ? "Edit your note" : "Read or reply to this note")
    }
}
