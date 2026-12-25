import Foundation

enum GalleryOrder {
    static func resolve<Item: Identifiable>(_ ids: [Item.ID], from items: [Item]) -> [Item] {
        var available = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { available.removeValue(forKey: $0) }
    }
}

extension GalleryOrder {
    // Swift's stable sort retains insertion order for ties and undated legacy posts.
    static func newestFirst<Item>(_ items: [Item], by date: KeyPath<Item, Date?>) -> [Item] {
        items.sorted { ($0[keyPath: date] ?? .distantPast) > ($1[keyPath: date] ?? .distantPast) }
    }

    // Only exchange the slots explicitly reordered by the user. Backdated posts
    // added later still occupy their chronological slot below the pinned tiles.
    static func applyingLayout<Item: Identifiable>(to items: [Item], pins: [Item.ID], order: [Item.ID]) -> [Item] {
        guard !pins.isEmpty || !order.isEmpty else { return items }
        let pinned = resolve(Array(pins.prefix(3)), from: items)
        let fixed = Set(pinned.map(\.id))
        let rest = items.filter { !fixed.contains($0.id) }
        guard !order.isEmpty else { return pinned + rest }
        let manual = Set(order)
        var arranged = resolve(order, from: rest).makeIterator()
        return pinned + rest.map { manual.contains($0.id) ? (arranged.next() ?? $0) : $0 }
    }
}
