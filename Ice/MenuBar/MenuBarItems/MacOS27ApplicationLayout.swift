//
//  MacOS27ApplicationLayout.swift
//  Ice
//

/// The app-hiding backend moves whole applications. AX titles, frames and
/// even element identities can change while an application stays in one slot.
struct MacOS27ApplicationLayout {
    private(set) var order: [String]

    init(order: [String]) {
        var seen = Set<String>()
        self.order = order.filter { seen.insert($0).inserted }
    }

    /// A visible app can publish a second, off-bar presentation with a
    /// different AX identity. Only use the off-bar list as a fallback when
    /// the owner has no normal menu-bar presentation.
    static func inventory<Item>(_ items: [Item], isOnBar: (Item) -> Bool) -> [Item] {
        let onBar = items.filter(isOnBar)
        return onBar.isEmpty ? items : onBar
    }

    /// Layout edits one app at a time, even when that app owns several
    /// buttons. Keep the complete item list for Ice Bar and native actions.
    static func tiles<Item>(
        _ items: [Item], group: (Item) -> String, isDrawn: (Item) -> Bool
    ) -> [Item] {
        var tiles = [Item]()
        var indices = [String: Int]()
        for item in items {
            let key = group(item)
            if let index = indices[key] {
                if isDrawn(item), !isDrawn(tiles[index]) { tiles[index] = item }
            } else {
                indices[key] = tiles.count
                tiles.append(item)
            }
        }
        return tiles
    }

    /// A scan can include only a subset of the owners during native overflow.
    /// A fresh group replaces its old status labels as a unit. An omitted
    /// group survives while its original process is still running.
    mutating func reconcile<Item, ID: Hashable>(
        previous: [Item],
        live: [Item],
        group: (Item) -> String,
        identity: (Item) -> ID,
        retainMissing: (Item) -> Bool
    ) -> [Item] {
        var groups = [String: [Item]]()
        var known = Set(order)
        var seen = Set<ID>()
        for item in live where seen.insert(identity(item)).inserted {
            let key = group(item)
            if known.insert(key).inserted { order.append(key) }
            groups[key, default: []].append(item)
        }
        let observed = Set(groups.keys)
        for item in previous where !observed.contains(group(item)) && retainMissing(item) {
            let key = group(item)
            if known.insert(key).inserted { order.append(key) }
            groups[key, default: []].append(item)
        }
        return order.flatMap { groups[$0] ?? [] }
    }

    /// Every section is a projection of the same order. A drop changes
    /// exactly one group, even if several icons belong to the application.
    mutating func move(_ key: String, relativeTo target: String?, after: Bool) {
        guard key != target else { return }
        order.removeAll { $0 == key }
        if let target, let index = order.firstIndex(of: target) {
            order.insert(key, at: after ? index + 1 : index)
        } else {
            order.insert(key, at: after ? order.endIndex : 0)
        }
    }
}

/// AX can publish two unrelated-looking identities for one button, including
/// after concealment. Only distinct native positions observed together on
/// one display establish that an app needs more than one Ice Bar button.
struct MacOS27HostedButtons<ID: Hashable> {
    private var siblings = [String: [ID]]()

    mutating func observe<Slot: Hashable>(_ slots: [(ID, Slot)], for owner: String) {
        var seen = Set<Slot>()
        let ids = slots.compactMap { seen.insert($0.1).inserted ? $0.0 : nil }
        // A hidden owner has no host. Keep the last positive observation.
        guard !ids.isEmpty else { return }
        siblings[owner] = ids.count > 1 ? ids : nil
    }

    mutating func retain(_ owners: Set<String>) {
        siblings = siblings.filter { owners.contains($0.key) }
    }

    func buttons<Item>(
        _ items: [Item], for owner: String, identity: (Item) -> ID, score: (Item) -> Int
    ) -> [Item] {
        guard items.count > 1 else { return items }
        if let ids = siblings[owner] {
            let matched = ids.compactMap { id in items.first { identity($0) == id } }
            if matched.count > 1 { return matched }
        }
        // Prefer a live glyph, then a saved one, over a text-only mirror.
        return items.max { score($0) < score($1) }.map { [$0] } ?? []
    }
}
