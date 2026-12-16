// Compile with Ice/MenuBar/MenuBarItems/MacOS27ApplicationLayout.swift.
@main
enum MacOS27ApplicationLayoutTests {
    struct Item {
        var bundle: String
        var tag: String
    }

    static func main() {
        var checks = 0
        func check(_ condition: Bool, _ description: String) {
            precondition(condition, description)
            checks += 1
            print("PASS: \(description)")
        }
        var layout = MacOS27ApplicationLayout(order: [])
        var inventory = [Item]()
        func refresh(_ items: [Item], exited: Set<String> = []) -> [String] {
            inventory = layout.reconcile(
                previous: inventory, live: items, group: { $0.bundle }, identity: { $0.tag },
                retainMissing: { !exited.contains($0.bundle) }
            )
            return inventory.map(\.tag)
        }
        let chat = Item(bundle: "chat", tag: "messages")
        let sync = Item(bundle: "sync", tag: "syncing")
        let left = Item(bundle: "monitor", tag: "cpu")
        let right = Item(bundle: "monitor", tag: "memory")
        let wifi = Item(bundle: "system:wifi", tag: "wireless")
        let initial = [chat, sync, left, right, wifi]
        let tags = initial.map(\.tag)
        check(refresh(initial) == tags, "seed order from the initial inventory")
        check(refresh([wifi, left, right]) == tags, "partial Layout reads keep running apps in place")
        check(refresh([wifi]) == tags, "a second omission does not retire hidden apps")
        check(refresh([]) == tags, "a blank refresh cannot empty the editor")
        check(refresh([wifi, left, right, chat, sync, sync]) == tags, "duplicate reads and native reflow keep one slot")
        let done = Item(bundle: "sync", tag: "up to date")
        check(refresh([done]) == ["messages", "up to date", "cpu", "memory", "wireless"],
              "a new status replaces the old label while retaining real sibling icons")
        layout.move("monitor", relativeTo: "sync", after: false)
        check(refresh([left, right]) == ["messages", "cpu", "memory", "up to date", "wireless"],
              "dropping a group into the middle preserves its exact position")
        layout.move("chat", relativeTo: "sync", after: true)
        check(refresh(initial) == ["cpu", "memory", "syncing", "messages", "wireless"],
              "a stale scan cannot undo two consecutive edits")
        layout.move("chat", relativeTo: nil, after: false)
        check(refresh([]).first == "messages", "move into the first visible slot")
        layout.move("chat", relativeTo: nil, after: true)
        check(refresh([]).last == "messages", "move into an empty hidden row")
        check(!refresh([], exited: ["chat"]).contains("messages"), "a terminated owner leaves the editor")
        let saved = layout.order
        layout = MacOS27ApplicationLayout(order: saved + saved)
        inventory = []
        let replacement = Item(bundle: "chat", tag: "new process")
        check(refresh([replacement, wifi, done, left, right]) == ["cpu", "memory", "up to date", "wireless", "new process"],
              "a relaunch preserves order across PID and AX changes without duplicate slots")
        print("\(checks) application layout assertions passed")
    }
}
