import CoreGraphics

@main
enum MacOS27HostedGeometryTests {
    static func main() {
        let spacer = CGRect(x: 1266, y: 4.5, width: 3, height: 24)
        let toggle = CGRect(x: 422, y: 4.5, width: 33, height: 24)
        let overflow = CGRect(x: 878.5, y: 4.5, width: 33, height: 24)
        func resolve(_ identity: String, count: Int, _ candidates: [(String, CGRect)]) -> CGRect? {
            MacOS27HostedGeometry.frame(for: identity, ownerItemCount: count,
                                       containers: candidates, matches: ==)
        }
        precondition(resolve("spacer", count: 2, [("toggle", toggle), ("spacer", spacer)]) == spacer,
                     "A spacer must retain its own frame when the native and owner orders differ")
        precondition(resolve("toggle", count: 2, [("spacer", spacer), ("toggle", toggle)]) == toggle)
        precondition(resolve("spacer", count: 2, [("overflow", overflow), ("toggle", toggle)]) == nil,
                     "A missing spacer must never inherit the overflow or toggle frame")
        precondition(resolve("spacer", count: 2, [("spacer", spacer), ("spacer", overflow)]) == nil,
                     "Different display or presentation variants are ambiguous")
        precondition(resolve("spacer", count: 2, [("spacer", spacer), ("spacer", spacer)]) == spacer)
        precondition(resolve("anonymous", count: 1, [("host", toggle)]) == toggle)
        precondition(resolve("anonymous", count: 2, [("host", toggle)]) == nil,
                     "One remaining host cannot identify one of several items")
        precondition(resolve("anonymous", count: 1, [("host1", toggle), ("host2", overflow)]) == nil)
        precondition(resolve("missing", count: 1, []) == nil)
        print("9 hosted-geometry regression assertions passed")
    }
}
