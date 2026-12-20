//
//  ScreenCaptureGeometry.swift
//  Ice
//

import CoreGraphics

/// Geometry helpers for ScreenCaptureKit captures.
enum ScreenCaptureGeometry {
    /// Returns the rectangle to pass as `SCStreamConfiguration.sourceRect`.
    ///
    /// `sourceRect` is relative to the captured display's origin, while menu bar
    /// windows report frames in global screen coordinates. Passing a global
    /// rectangle unchanged works only on a display whose origin is (0, 0).
    ///
    /// - Parameters:
    ///   - requested: The region to capture, in global coordinates, or `nil`
    ///     to capture the windows' union.
    ///   - windowsUnion: The union of the captured windows' frames, in global
    ///     coordinates. Used when `requested` is `nil`, null or empty.
    ///   - displayFrame: The captured display's frame, in global coordinates.
    /// - Returns: The region relative to the display, clipped to it, or `nil`
    ///   if less than one point of it lies on the display.
    static func sourceRect(requested: CGRect?, windowsUnion: CGRect, displayFrame: CGRect) -> CGRect? {
        var rect = requested ?? windowsUnion
        if rect.isNull || rect.isEmpty {
            rect = windowsUnion
        }
        rect = rect.intersection(displayFrame)
        guard !rect.isNull, rect.width >= 1, rect.height >= 1 else {
            return nil
        }
        return rect.offsetBy(dx: -displayFrame.minX, dy: -displayFrame.minY)
    }

    /// Returns a Boolean value that indicates whether to try a ScreenCaptureKit
    /// capture after the CGWindowList API returned no image.
    ///
    /// The capture waits for ScreenCaptureKit, so it must not run on the main
    /// thread, where the wait would freeze the menu bar UI. ScreenCaptureKit
    /// can't capture offscreen windows, such as hidden menu bar items, so a
    /// request that includes one would only cost a query and a wait.
    ///
    /// - Parameters:
    ///   - isMainThread: Whether the caller is on the main thread.
    ///   - windowsOnScreen: Whether each requested window is on screen.
    static func shouldTryScreenCaptureKit(isMainThread: Bool, windowsOnScreen: [Bool]) -> Bool {
        !isMainThread && !windowsOnScreen.isEmpty && windowsOnScreen.allSatisfy { $0 }
    }
}
