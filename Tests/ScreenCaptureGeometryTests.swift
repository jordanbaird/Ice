//
//  ScreenCaptureGeometryTests.swift
//  Ice
//
// Compile with Ice/Utilities/ScreenCaptureGeometry.swift.
// Checks the region passed to ScreenCaptureKit's sourceRect, which is
// relative to the captured display rather than to the global screen space.

import CoreGraphics

@main
enum ScreenCaptureGeometryTests {
    static func main() {
        var checks = 0
        func check(_ condition: Bool, _ description: String) {
            precondition(condition, "FAIL: \(description)")
            checks += 1
            print("PASS: \(description)")
        }

        let main = CGRect(x: 0, y: 0, width: 1512, height: 982)
        // A display to the right of the main one, raised by 200 points.
        let secondary = CGRect(x: 1512, y: -200, width: 1920, height: 1080)
        let items = CGRect(x: 1600, y: -200, width: 40, height: 24)

        check(
            ScreenCaptureGeometry.sourceRect(
                requested: CGRect(x: 100, y: 0, width: 50, height: 24),
                windowsUnion: .null,
                displayFrame: main
            ) == CGRect(x: 100, y: 0, width: 50, height: 24),
            "a region on the main display keeps its coordinates"
        )
        check(
            ScreenCaptureGeometry.sourceRect(requested: items, windowsUnion: .null, displayFrame: secondary)
                == CGRect(x: 88, y: 0, width: 40, height: 24),
            "a region on a secondary display is made relative to that display"
        )
        check(
            ScreenCaptureGeometry.sourceRect(requested: nil, windowsUnion: items, displayFrame: secondary)
                == CGRect(x: 88, y: 0, width: 40, height: 24),
            "no requested region captures the windows' union"
        )
        check(
            ScreenCaptureGeometry.sourceRect(requested: .null, windowsUnion: items, displayFrame: secondary)
                == CGRect(x: 88, y: 0, width: 40, height: 24),
            "a null requested region captures the windows' union"
        )
        check(
            ScreenCaptureGeometry.sourceRect(
                requested: CGRect(x: 1500, y: 0, width: 40, height: 24),
                windowsUnion: .null,
                displayFrame: main
            ) == CGRect(x: 1500, y: 0, width: 12, height: 24),
            "a region that runs off the display is clipped to it"
        )
        check(
            ScreenCaptureGeometry.sourceRect(requested: items, windowsUnion: .null, displayFrame: main) == nil,
            "a region on another display gives no source rectangle"
        )
        check(
            ScreenCaptureGeometry.sourceRect(
                requested: CGRect(x: 10, y: 0, width: 0.5, height: 24),
                windowsUnion: .null,
                displayFrame: main
            ) == nil,
            "a region under one point wide gives no source rectangle"
        )

        check(
            !ScreenCaptureGeometry.shouldTryScreenCaptureKit(isMainThread: true, windowsOnScreen: [true]),
            "the fallback never runs on the main thread, where its wait would freeze the UI"
        )
        check(
            !ScreenCaptureGeometry.shouldTryScreenCaptureKit(isMainThread: false, windowsOnScreen: []),
            "the fallback doesn't run without windows"
        )
        check(
            !ScreenCaptureGeometry.shouldTryScreenCaptureKit(isMainThread: false, windowsOnScreen: [true, false]),
            "the fallback doesn't run when a window is offscreen, since ScreenCaptureKit can't capture it"
        )
        check(
            ScreenCaptureGeometry.shouldTryScreenCaptureKit(isMainThread: false, windowsOnScreen: [true, true]),
            "the fallback runs off the main thread when every window is on screen"
        )

        print("\(checks) checks passed")
    }
}
