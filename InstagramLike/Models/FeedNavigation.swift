import Foundation

enum GalleryOrder {
    static func resolve<Item: Identifiable>(_ ids: [Item.ID], from items: [Item]) -> [Item] {
        var available = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { available.removeValue(forKey: $0) }
    }
}
