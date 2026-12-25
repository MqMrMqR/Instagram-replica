import Foundation

enum NoteTone: String, Codable, CaseIterable {
    case charcoal, cobalt, iris, seafoam, peach, rose
}

struct NotePlace: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    var name = ""

    var isValid: Bool {
        (-85...85).contains(latitude) && (-180...180).contains(longitude) && name.count <= 80
    }

    var label: String { name.isEmpty ? "Dropped pin" : name }
}

// Older inboxes store the note text alone. Keep that representation readable,
// and save optional styling and the manually chosen point alongside it.
struct NoteDetails: Codable, Equatable {
    var tone: NoteTone = .charcoal
    var isMusic = false
    var artist = ""
    var emoji: String?
    var place: NotePlace?
    var editedAt: Date?

    var isValid: Bool {
        artist.count <= 60 && (emoji?.count ?? 0) <= 1 && (place?.isValid ?? true)
    }
}

struct InboxNote: Equatable {
    static let limit = 60
    var text = ""
    var details = NoteDetails()

    init(text: String = "", details: NoteDetails? = nil) {
        self.text = text
        if let details {
            self.details = details
        } else if text.hasPrefix("♫ ") && text.count > 2 {
            self.text = String(text.dropFirst(2))
            self.details.isMusic = true
            self.details.tone = .iris
        }
    }

    var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var summary: String {
        guard details.isMusic else { return text }
        return "♫ " + text + (details.artist.isEmpty ? "" : " · " + details.artist)
    }

    // A locally edited contact note can override the author's published note.
    // Never propagate a map pin from one saved inbox to another.
    static func visible(local: Self, published: Self) -> Self {
        guard !published.isEmpty else { return local }
        if !local.isEmpty, let edited = local.details.editedAt,
           edited >= (published.details.editedAt ?? .distantPast) { return local }
        var result = published
        result.details.place = local.details.place
        return result
    }

    func preparedForSaving(now: Date = .now) -> Self {
        var note = self
        note.text = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.limit))
        note.details.artist = details.isMusic
            ? String(details.artist.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.limit)) : ""
        note.details.editedAt = now
        return note
    }
}

struct NoteSelection: Identifiable {
    let owner: String
    let username: String
    let note: InboxNote
    var id: String { owner + "/" + username }
}

struct NotePin: Identifiable, Equatable {
    let id: String
    let place: NotePlace

    // Locations chosen from the same search result should share one marker.
    // Keep all of the original coordinates and labels on the individual notes.
    private var key: String {
        "\(Int((place.latitude * 100_000).rounded()))/\(Int((place.longitude * 100_000).rounded()))"
    }

    static func grouped(_ pins: [NotePin]) -> [[NotePin]] {
        let valid = pins.filter { $0.place.isValid }
        let groups = Dictionary(grouping: valid, by: \.key)
        return groups.keys.sorted().compactMap { groups[$0] }
    }
}

enum InboxFolder: String, Codable, CaseIterable {
    case primary = "Primary"
    case requests = "Requests"
    case general = "General"
}
