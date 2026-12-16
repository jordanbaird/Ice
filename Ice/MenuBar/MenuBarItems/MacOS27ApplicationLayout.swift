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
