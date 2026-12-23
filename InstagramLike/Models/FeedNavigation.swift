import Foundation

enum GalleryOrder {
    static func resolve<Item: Identifiable>(_ ids: [Item.ID], from items: [Item]) -> [Item] {
        var available = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { available.removeValue(forKey: $0) }
    }
}

enum ReelPaging {
    // The system supplies a projected stop, including momentum. A quick flick
    // can commit a short drag, but never fly past the adjacent reel.
    static func destination(start: CGFloat, projected: CGFloat, velocity: CGFloat,
                            height: CGFloat, contentHeight: CGFloat) -> CGFloat {
        guard height > 0, contentHeight > height else { return 0 }
        let last = contentHeight - height
        let origin = min(last, max(0, (start / height).rounded() * height))
        let travel = projected - origin
        let threshold = min(110, height * 0.16)
        let direction: CGFloat
        if abs(velocity) >= 380 {
            direction = velocity > 0 ? 1 : -1
        } else if abs(travel) >= threshold {
            direction = travel > 0 ? 1 : -1
        } else {
            direction = 0
        }
        return min(last, max(0, origin + direction * height))
    }
}
