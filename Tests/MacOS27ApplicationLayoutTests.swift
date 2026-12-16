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
        let mirror = Item(bundle: "chat", tag: "off-bar replica")
        let variants = MacOS27ApplicationLayout.inventory([mirror, chat]) { $0.tag == chat.tag }
        check(variants.map(\.tag) == [chat.tag], "prefer the normal presentation over an off-bar mirror")
        let concealed = MacOS27ApplicationLayout.inventory([left, right]) { _ in false }
        check(concealed.map(\.tag) == ["cpu", "memory"], "keep distinct buttons of an entirely concealed app")
        let visible = MacOS27ApplicationLayout.inventory([left, right]) { _ in true }
        check(visible.map(\.tag) == ["cpu", "memory"], "retain both native buttons for capture")
        func tiles(_ items: [Item], drawn: Set<String> = []) -> [String] {
            MacOS27ApplicationLayout.tiles(items, group: { $0.bundle }, isDrawn: { drawn.contains($0.tag) }).map(\.tag)
        }
        check(tiles([mirror, sync, chat, wifi], drawn: ["messages"]) == ["messages", "syncing", "wireless"],
              "prefer the drawn button without shifting the app past a neighbor")
        check(tiles([chat, mirror, sync]) == ["messages", "syncing"],
              "keep a single tile after a second presentation is hidden")
        let input = Item(bundle: "system:input", tag: "keyboard")
        check(tiles([left, right, input, wifi]) == ["cpu", "keyboard", "wireless"],
              "show one draggable app and keep each system item separate")
        check(tiles([chat, sync, wifi]) == tiles([chat, mirror, sync, wifi], drawn: ["messages"]),
              "a host appearing after a drop does not change the next drag target")
        var buttons = MacOS27HostedButtons<String>()
        func popup(_ source: [String], scores: [String: Int] = [:]) -> [String] {
            buttons.buttons(source, for: "app:1", identity: { $0 }, score: { scores[$0, default: 0] })
        }
        check(popup(["label", "saved"], scores: ["saved": 2]) == ["saved"],
              "a saved image replaces the duplicate text action for a hidden app")
        check(popup(["saved", "live"], scores: ["saved": 2, "live": 3]) == ["live"],
              "a live capture supersedes its cached mirror")
        check(popup(["a", "b"]) == ["a"], "ambiguous offscreen records start with a single stable target")
        buttons.observe([("a", 30), ("b", 30)], for: "app:1")
        check(popup(["a", "b"]).count == 1, "two AX variants of the same native frame are one button")
        buttons.observe([("a", 30), ("b", 65)], for: "app:1")
        check(popup(["b", "extra", "a"]) == ["a", "b"],
              "distinct native slots keep both actions in native order without a third mirror")
        buttons.observe([] as [(String, Int)], for: "app:1")
        check(popup(["a", "b"]) == ["a", "b"], "hiding keeps independently observed siblings")
        buttons.retain(["app:2"])
        check(popup(["a", "b"]).count == 1, "a relaunched owner cannot inherit evidence from a previous PID")
        buttons.observe([("a", 30), ("b", 65)], for: "app:1")
        buttons.observe([("a", 40)], for: "app:1")
        check(popup(["a", "b"]) == ["a"], "a single native slot replaces a stale second button")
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
