import Foundation

@main
enum OfflineTests {
    private static func testBackupImport() throws {
        let manager = FileManager.default
        let scratch = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try manager.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: scratch) }

        // Cross both the base64 and input-buffer boundaries in a real file.
        let attachment = Data(repeating: 0x7c, count: 101_003)
        try attachment.write(to: scratch.appendingPathComponent("sample.mp4"))
        let file = scratch.appendingPathComponent("Save copy.json")
        let stage = scratch.appendingPathComponent("stage")
        let metadata = Data(#"{"version":2,"note":"Saved","files":{}}"#.utf8)
        try StreamingSave.write(metadata: metadata, names: ["sample.mp4"], directory: scratch, destination: file)
        let loaded = try StreamingSave.readDocument(source: file, staging: stage)
        let restored = try Data(contentsOf: stage.appendingPathComponent("sample.mp4"))
        precondition(loaded.verified && restored == attachment && loaded.sizes["sample.mp4"] == attachment.count)

        let original = try Data(contentsOf: file)
        try original.dropLast().write(to: file)
        do {
            _ = try StreamingSave.readDocument(source: file, staging: scratch.appendingPathComponent("broken"))
            preconditionFailure("A truncated backup was accepted")
        } catch is StreamingSave.Failure {}
        try original.write(to: file)
        let retry = try StreamingSave.readDocument(source: file, staging: scratch.appendingPathComponent("retry"))
        precondition(retry.verified && retry.metadata == loaded.metadata)

        let documents = scratch.appendingPathComponent("Documents")
        let empty = try BackupTransfer.files(in: documents)
        precondition(empty.isEmpty)
        let folder = documents.appendingPathComponent(BackupTransfer.folderName)
        let transfer = folder.appendingPathComponent("Backup copy.JSON")
        try original.write(to: transfer)
        try manager.createSymbolicLink(at: folder.appendingPathComponent("link.json"), withDestinationURL: file)
        try manager.createDirectory(at: folder.appendingPathComponent("folder.json"), withIntermediateDirectories: false)
        try attachment.write(to: folder.appendingPathComponent("unrelated.mp4"))
        let choices = try BackupTransfer.files(in: documents)
        precondition(choices.map(\.lastPathComponent) == ["Backup copy.JSON"])
        let choice = try BackupFile(url: choices[0], temporary: false)
        precondition(choice.size == original.count)
        let imported = try StreamingSave.readDocument(source: choice.url, staging: scratch.appendingPathComponent("local"))
        precondition(imported.verified && imported.metadata == loaded.metadata)
        choice.discardPickerCopy()
        let retained = try Data(contentsOf: transfer)
        precondition(retained == original)

        let temporary = scratch.appendingPathComponent("picker.json")
        try original.write(to: temporary)
        do {
            let copy = try BackupFile(url: temporary, temporary: true)
            precondition(copy.size == original.count)
            copy.discardPickerCopy()
            precondition(!manager.fileExists(atPath: temporary.path))
            try original.write(to: temporary)
        }
        precondition(manager.fileExists(atPath: temporary.path))
    }

    static func main() throws {
        try testBackupImport()
        print("PASS  Coordinated backup read, attachment round trip, truncated file rejection and retry")
        struct Tile: Identifiable { let id: Int }
        let tiles = [1, 7, 5, 4].map(Tile.init)
        // A pinned reel is still a post in the main grid. Skip removed and duplicate IDs.
        let sequence = GalleryOrder.resolve([5, 7, 6, 1, 5], from: tiles)
        precondition(sequence.map(\.id) == [5, 7, 1])
        precondition(GalleryOrder.resolve([], from: tiles).isEmpty)

        struct Entry: Identifiable {
            let id: Int
            var published: Date?
        }
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        var entries = [
            Entry(id: 5, published: nil),
            Entry(id: 4, published: day.addingTimeInterval(-730 * 86400)),
            Entry(id: 3, published: day.addingTimeInterval(-365 * 86400)),
            Entry(id: 2, published: day.addingTimeInterval(-365 * 86400)),
            Entry(id: 1, published: nil)
        ]
        let timeline = GalleryOrder.newestFirst(entries, by: \.published)
        precondition(timeline.map(\.id) == [3, 2, 4, 5, 1])
        let layout = GalleryOrder.applyingLayout(to: timeline, pins: [1, 1, 99], order: [5, 3, 3, 2, 1])
        precondition(layout.map(\.id) == [1, 5, 3, 4, 2])
        entries[1].published = day
        precondition(GalleryOrder.newestFirst(entries, by: \.published).map(\.id) == [4, 3, 2, 5, 1])
        print("PASS  Backdating, edits, ties, undated posts, pins and manual ordering")

        precondition(ProfileMetric.parse("0") == 0)
        precondition(ProfileMetric.parse("16.8k") == 16_800)
        precondition(ProfileMetric.parse("2,345") == 2_345)
        precondition(ProfileMetric.parse("1.25M") == 1_250_000)
        for invalid in ["", "-8", "5.8", "5,2", "12a", "1e3", "1001B"] {
            precondition(ProfileMetric.parse(invalid) == nil)
        }
        let base = ProfileTotals(posts: 8, followers: 16_800, following: 0)
        let current = ProfileTotals(posts: 23, followers: 0, following: 28)
        precondition(current.automatic(adding: base) == ProfileTotals(posts: 31, followers: 16_800, following: 28))
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let profile = #"{"profile_user":[{"string_map_data":{"Username":{"value":"Demo.User"},"Name":{"value":"Demo"},"Bio":{"value":"Hello"}}}]}"#
        try Data(profile.utf8).write(to: temp.appendingPathComponent("personal_information.json"))
        for (file, json) in [("followers_1", "[{},{}]"), ("followers_2", "[{}]"),
                             ("following", #"{"relationships_following":[{}]}"#), ("posts_1","[{},{}]")] {
            try Data(json.utf8).write(to: temp.appendingPathComponent(file + ".json"))
        }
        let read = try ProfileSnapshot.fromFiles(temp)
        precondition(read.username == "demo.user" && read.name == "Demo" && read.bio == "Hello")
        precondition(read.followers == 3 && read.following == 1 && read.posts == 2)
        precondition((try? ProfileSnapshot.fromJSON(Data("{}".utf8))) == nil)
        print("PASS  Profile counts, overrides, JSON export and split followers files")
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let atlas = OfflineAtlas(directory: directory)
        precondition(!atlas.coast.isEmpty && !atlas.lakes.isEmpty && !atlas.borders.isEmpty)
        precondition(atlas.cities.count == 7_341)
        precondition(atlas.search("riyadh").first?.place.name == "Riyadh")
        precondition(atlas.search("Jeddah").first?.place.name == "Jeddah")
        precondition(atlas.search("  LoNdOn ").first?.region.contains("United Kingdom") == true)
        precondition(atlas.search("Tokyo").first?.place.name == "Tokyo")
        precondition(atlas.search("24.7, 46.7").first?.place.latitude == 24.7)
        precondition(atlas.search("-33.9, 151.2").first?.place.longitude == 151.2)
        precondition(atlas.search("91, 20").isEmpty && atlas.search("20, -190").isEmpty)
        precondition(atlas.search("  ").isEmpty)
        print("PASS  Offline cities, English search, coordinate input")

        let focus = CGPoint(x: 130, y: 140)
        for size in [CGSize(width: 300, height: 210), CGSize(width: 430, height: 500)] {
            let start = AtlasCamera()
            let point = focus.applying(start.transform(in: size).inverted())
            let closer = start.moved(by: .zero, magnification: 3, anchor: focus, in: size)
            let scaled = point.applying(closer.transform(in: size))
            precondition(abs(scaled.x - focus.x) < 0.00001 && abs(scaled.y - focus.y) < 0.00001)
            let dragged = closer.moved(by: CGSize(width: 5, height: -4), magnification: 1, anchor: focus, in: size)
            let moved = point.applying(dragged.transform(in: size))
            precondition(abs(moved.x - focus.x - 5) < 0.00001 && abs(moved.y - focus.y + 4) < 0.00001)
            for city in atlas.cities {
                guard let result = NotePlace(worldPoint: city.point) else { fatalError("Invalid city") }
                precondition(abs(result.latitude - city.place.latitude) < 0.00001)
                precondition(abs(result.longitude - city.place.longitude) < 0.00001)
            }
            let places = [NotePlace(latitude: 24.7, longitude: 46.7), NotePlace(latitude: 51, longitude: -1)]
            let transform = AtlasCamera.fit(places).transform(in: size)
            for place in places {
                precondition(CGRect(origin: .zero, size: size).contains(place.worldPoint.applying(transform)))
            }
        }
        print("PASS  Pan, pinch anchor, pin placement and geographic round trips")

        let point = NotePlace(latitude: 24.7, longitude: 46.7)
        let pins = [NotePin(id: "a", place: point), NotePin(id: "b", place: point),
                    NotePin(id: "c", place: NotePlace(latitude: .nan, longitude: 0))]
        let groups = NotePin.grouped(pins)
        precondition(groups.count == 1 && groups[0].count == 2)
        var note = InboxNote(text: "   " + String(repeating: "🌕", count: 70))
        note.details.place = point
        let saved = note.preparedForSaving()
        precondition(saved.text.count == InboxNote.limit && saved.details.place == point)
        print("PASS  Note limits, pins, overlap grouping and invalid locations")
        let author = InboxNote(text: "New note", details: NoteDetails(tone: .cobalt, isMusic: true,
            artist: "Example", place: point, editedAt: day))
        let shared = InboxNote.visible(local: InboxNote(), published: author)
        precondition(shared.text == author.text && shared.details.place == nil)
        precondition(shared.details.tone == .cobalt && shared.summary == author.summary)
        precondition(author.details.place == point)
        precondition(InboxNote.visible(local: InboxNote(text: "Sample"), published: author) == shared)
        let custom = InboxNote(text: "Viewer edit").preparedForSaving(now: day.addingTimeInterval(30))
        precondition(InboxNote.visible(local: custom, published: author) == custom)
        precondition(InboxNote.visible(local: InboxNote(), published: InboxNote()).isEmpty)
        print("PASS  Cross-profile note styling, viewer edits and location isolation")

        let image = CGSize(width: 1280, height: 720)
        for ratio in [0.8, 1.0, 1.91] {
            let viewport = ImageCropGeometry.viewport(in: CGSize(width: 390, height: 420), ratio: ratio)
            let crop = ImageCropGeometry(image: image, viewport: viewport, zoom: 1.6,
                                         offset: CGSize(width: 5_000, height: -2_000))
            precondition(!crop.pixelRect.isEmpty && CGRect(origin: .zero, size: image).contains(crop.pixelRect))
        }
        print("PASS  Crop bounds for portrait, square and landscape posts")
    }
}
