import Foundation

@main
enum OfflineTests {
    static func main() throws {
        struct Tile: Identifiable { let id: Int }
        let tiles = [1, 7, 5, 4].map(Tile.init)
        // A pinned reel is still a post in the main grid. Skip removed and duplicate IDs.
        let sequence = GalleryOrder.resolve([5, 7, 6, 1, 5], from: tiles)
        precondition(sequence.map(\.id) == [5, 7, 1])
        precondition(GalleryOrder.resolve([], from: tiles).isEmpty)

        func snap(_ start: CGFloat, _ end: CGFloat, _ velocity: CGFloat = 0,
                  _ count: Int = 4) -> CGFloat {
            ReelPaging.destination(start: start, projected: end, velocity: velocity,
                                   height: 800, contentHeight: 800 * CGFloat(count))
        }
        precondition(snap(800, 835) == 800)
        precondition(snap(800, 931) == 1600)
        precondition(snap(800, 756, -520) == 0)
        precondition(snap(0, 2310, 2540) == 800)
        precondition(snap(2400, 3000, 800) == 2400)
        precondition(snap(0, -150, -800) == 0)
        precondition(snap(0, 320, 700, 1) == 0)
        precondition(snap(0, 320, 700, 0) == 0)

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
