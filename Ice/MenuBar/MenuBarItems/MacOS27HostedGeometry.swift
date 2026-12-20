//
//  MacOS27HostedGeometry.swift
//  Ice
//

import CoreGraphics

/// Resolve one hosted item without assuming its owner's two AX trees have
/// the same order. Missing and ambiguous identities must never pick a neighbor.
enum MacOS27HostedGeometry {
    static func frame<Element>(
        for element: Element,
        ownerItemCount: Int,
        containers: [(element: Element, frame: CGRect)],
        matches: (Element, Element) -> Bool
    ) -> CGRect? {
        let matchingFrames = containers.filter { matches(element, $0.element) }.map(\.frame)
        if let frame = matchingFrames.first, matchingFrames.allSatisfy({ $0 == frame }) {
            return frame
        }
        guard matchingFrames.isEmpty, ownerItemCount == 1, containers.count == 1 else { return nil }
        return containers[0].frame
    }
}
