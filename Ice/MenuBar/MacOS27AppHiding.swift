//
//  MacOS27AppHiding.swift
//  Ice
//

import Cocoa
import OSLog

/// Optional, process-scoped alternative to putting hidden apps in native overflow.
/// The private API shape is also documented by dwarvesf/hidden and brentc22/stash.
/// Releasing the assertion (including on process exit) restores system visibility.
@MainActor
final class MacOS27AppHiding {
    private let logger = Logger(category: "MacOS27AppHiding")
    private var assertion: NSObject?
    private var pendingAssertion: NSObject?
    private var requestedBundles: Set<String>?
    private var generation: UInt = 0
    private var activationTimeout: Task<Void, Never>?
    var onFailure: ((String) -> Void)?

    private static let framework = dlopen(
        "/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore", RTLD_NOW
    )
    private static let initialize = NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:")
    private static let activate = NSSelectorFromString("activateWithConfiguration:completionHandler:")
    private static let invalidate = NSSelectorFromString("invalidate")

    static var isAvailable: Bool {
        guard framework != nil,
              let configuration = NSClassFromString("MBAssessmentModeConfiguration") as? NSObject.Type,
              let assertion = NSClassFromString("MBAssessmentModeAssertion") as? NSObject.Type
        else { return false }
        return configuration.instancesRespond(to: initialize) &&
            assertion.instancesRespond(to: activate) && assertion.instancesRespond(to: invalidate)
    }

    func release() {
        generation &+= 1
        activationTimeout?.cancel()
        activationTimeout = nil
        pendingAssertion?.perform(Self.invalidate)
        pendingAssertion = nil
        assertion?.perform(Self.invalidate)
        assertion = nil
        requestedBundles = nil
    }

    func hideApplications(_ hidden: Set<String>, knownBundles: Set<String>) {
        guard !hidden.isEmpty else {
            release()
            return
        }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let allowed = running.union(knownBundles).subtracting(hidden).union([Constants.bundleIdentifier])
        guard requestedBundles != allowed else { return }
        guard Self.isAvailable,
              let configurationClass = NSClassFromString("MBAssessmentModeConfiguration") as? NSObject.Type,
              let assertionClass = NSClassFromString("MBAssessmentModeAssertion") as? NSObject.Type
        else {
            release()
            onFailure?("This macOS version does not provide the experimental app-hiding interface.")
            return
        }

        generation &+= 1
        let request = generation
        activationTimeout?.cancel()
        pendingAssertion?.perform(Self.invalidate)
        pendingAssertion = nil
        // Keep system items available. Their identifiers are private numeric
        // values, so preserve the range used by existing macOS 27 implementations.
        let systemItems = (0...255).map { NSNumber(value: $0) } as NSArray
        guard let allocated = (configurationClass as AnyObject).perform(
            NSSelectorFromString("alloc")
        )?.takeUnretainedValue(), let configuration = allocated.perform(
            Self.initialize, with: systemItems, with: allowed.sorted() as NSArray
        )?.takeRetainedValue() else {
            release()
            onFailure?("macOS could not create the experimental menu bar configuration.")
            return
        }
        let token = assertionClass.init()
        pendingAssertion = token
        requestedBundles = allowed
        typealias Activate = @convention(c) (
            AnyObject, Selector, AnyObject, @escaping @convention(block) (NSError?) -> Void
        ) -> Void
        let activate = unsafeBitCast(token.method(for: Self.activate), to: Activate.self)
        activate(token, Self.activate, configuration) { [weak self] error in
            Task { @MainActor in
                guard let self, request == self.generation else {
                    token.perform(Self.invalidate)
                    return
                }
                self.pendingAssertion = nil
                self.activationTimeout?.cancel()
                self.activationTimeout = nil
                if let error {
                    token.perform(Self.invalidate)
                    self.release()
                    self.logger.error("App hiding failed: \(error.localizedDescription, privacy: .public)")
                    self.onFailure?("macOS rejected experimental app hiding. All items have been released.")
                    return
                }
                self.assertion?.perform(Self.invalidate)
                self.assertion = token
                self.logger.notice("Applied app hiding to \(hidden.count) applications")
            }
        }
        activationTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            guard let self, request == self.generation, self.pendingAssertion != nil else { return }
            self.release()
            self.onFailure?("macOS did not confirm experimental app hiding. All items have been released.")
        }
    }
}
