//
//  MenuBarItemImageCache.swift
//  Ice
//

import Cocoa
import Combine
import UniformTypeIdentifiers

/// Cache for menu bar item images.
final class MenuBarItemImageCache: ObservableObject {
    /// The cached item images.
    @Published private(set) var images = [MenuBarItemInfo: CGImage]()

    /// The screen of the cached item images.
    private(set) var screen: NSScreen?

    /// The height of the menu bar of the cached item images.
    private(set) var menuBarHeight: CGFloat?

    /// The shared app state.
    private weak var appState: AppState?

    /// Storage for internal observers.
    private var cancellables = Set<AnyCancellable>()

    /// Creates a cache with the given app state.
    init(appState: AppState) {
        self.appState = appState
    }

    /// Sets up the cache.
    @MainActor
    func performSetup() {
        configureCancellables()
    }

    /// Configures the internal observers for the cache.
    @MainActor
    private func configureCancellables() {
        var c = Set<AnyCancellable>()

        if let appState {
            Publishers.Merge3(
                // Update every 3 seconds at minimum.
                Timer.publish(every: 3, on: .main, in: .default).autoconnect().mapToVoid(),

                // Update when the active space or screen parameters change.
                Publishers.Merge(
                    NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification),
                    NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
                )
                .mapToVoid(),

                // Update when the average menu bar color or cached items change.
                Publishers.Merge(
                    appState.menuBarManager.$averageColorInfo.removeDuplicates().mapToVoid(),
                    appState.itemManager.$itemCache
                        .removeDuplicates()
                        .handleEvents(receiveOutput: { [weak self] itemCache in
                            self?.updateImages(for: itemCache)
                        })
                        .mapToVoid()
                )
            )
            .throttle(for: 0.5, scheduler: DispatchQueue.main, latest: false)
            .sink { [weak self] in
                guard let self else {
                    return
                }
                Task.detached {
                    if ScreenCapture.cachedCheckPermissions() {
                        await self.updateCache()
                    }
                }
            }
            .store(in: &c)
        }

        cancellables = c
    }

    /// Logs a reason for skipping the cache.
    private func logSkippingCache(reason: String) {
        Logger.imageCache.debug("Skipping menu bar item image cache as \(reason)")
    }

    /// Returns the captured status image or a fallback for items macOS cannot capture.
    @MainActor
    func displayImage(for item: MenuBarItem, capture: CGImage?) -> NSImage {
        if let capture, let screen {
            let scale = screen.backingScaleFactor
            return NSImage(cgImage: capture, size: CGSize(
                width: CGFloat(capture.width) / scale,
                height: CGFloat(capture.height) / scale
            ))
        }
        let appIcon = item.info.namespace == .controlCenter ? nil : item.owningApplication?.icon
        let icon = appIcon ?? NSWorkspace.shared.icon(for: .application)
        let size = CGSize(width: 24, height: 18)
        return NSImage(size: size, flipped: false) { bounds in
            icon.draw(in: bounds.insetBy(dx: 3, dy: 0))
            return true
        }
    }

    /// Captures the images of the current menu bar items and returns a dictionary containing
    /// the images, keyed by the current menu bar item infos.
    func createImages(for section: MenuBarSection.Name, screen: NSScreen) async -> [MenuBarItemInfo: CGImage] {
        guard let appState else {
            return [:]
        }

        let items = await appState.itemManager.itemCache[section]

        var images = [MenuBarItemInfo: CGImage]()
        let backingScaleFactor = screen.backingScaleFactor
        let displayBounds = CGDisplayBounds(screen.displayID)
        let option: CGWindowImageOption = [.boundsIgnoreFraming, .bestResolution]
        let defaultItemThickness = NSStatusBar.system.thickness * backingScaleFactor

        var itemInfosDict = [CGWindowID: MenuBarItemInfo]()
        var itemBoundsDict = [CGWindowID: CGRect]()
        var windowIDs = [CGWindowID]()
        var allBounds = CGRect.null

        for item in items {
            let windowID = item.windowID
            guard
                // Use the most up-to-date window bounds.
                let itemBounds = Bridging.getWindowFrame(for: windowID),
                itemBounds.minY == displayBounds.minY
            else {
                continue
            }
            itemInfosDict[windowID] = item.info
            itemBoundsDict[windowID] = itemBounds
            windowIDs.append(windowID)
            allBounds = allBounds.union(itemBounds)
        }

        guard !windowIDs.isEmpty else {
            return [:]
        }

        let composite: CGImage?
        if
            let captured = ScreenCapture.captureWindows(windowIDs, option: option),
            CGFloat(captured.width) == allBounds.width * backingScaleFactor
        {
            composite = captured
        } else {
            composite = nil
        }

        for windowID in windowIDs {
            guard let itemInfo = itemInfosDict[windowID], let itemBounds = itemBoundsDict[windowID] else {
                continue
            }
            let compositeFrame = CGRect(
                x: (itemBounds.minX - allBounds.minX) * backingScaleFactor,
                y: (itemBounds.minY - allBounds.minY) * backingScaleFactor,
                width: itemBounds.width * backingScaleFactor,
                height: itemBounds.height * backingScaleFactor
            )
            if let image = composite?.cropping(to: compositeFrame), !image.isTransparent() {
                images[itemInfo] = image
                continue
            }

            // A composite can contain valid images alongside fully transparent items.
            // Retry those items individually, and keep any previous good image on failure.
            let itemFrame = CGRect(
                x: 0,
                y: (compositeFrame.height - defaultItemThickness) / 2,
                width: compositeFrame.width,
                height: defaultItemThickness
            )
            if
                let capture = ScreenCapture.captureWindow(windowID, option: option),
                let image = capture.cropping(to: itemFrame),
                !image.isTransparent()
            {
                images[itemInfo] = image
            }
        }

        return images
    }

    @MainActor
    private func updateImages(
        for itemCache: MenuBarItemManager.ItemCache,
        adding newImages: [MenuBarItemInfo: CGImage] = [:]
    ) {
        let currentItemInfos = Set(itemCache.allItems.map(\.info))
        var currentImages = images.filter { currentItemInfos.contains($0.key) }
        // An item can disappear while its image is being captured.
        let currentCaptures = newImages.filter { currentItemInfos.contains($0.key) }
        guard currentImages.count != images.count || !currentCaptures.isEmpty else {
            return
        }
        currentImages.merge(currentCaptures) { _, new in new }
        images = currentImages
    }

    /// Updates the cache for the given sections, without checking whether caching is necessary.
    func updateCacheWithoutChecks(sections: [MenuBarSection.Name]) async {
        guard
            let appState,
            let screen = NSScreen.main
        else {
            return
        }

        var newImages = [MenuBarItemInfo: CGImage]()

        for section in sections {
            guard await !appState.itemManager.itemCache[section].isEmpty else {
                continue
            }
            let sectionImages = await createImages(for: section, screen: screen)
            guard !sectionImages.isEmpty else {
                Logger.imageCache.warning("Update image cache failed for \(section.logString)")
                continue
            }
            newImages.merge(sectionImages) { (_, new) in new }
        }

        await MainActor.run { [newImages] in
            self.screen = screen
            self.menuBarHeight = screen.getMenuBarHeight()
            updateImages(for: appState.itemManager.itemCache, adding: newImages)
        }
    }

    /// Updates the cache for the given sections, if necessary.
    func updateCache(sections: [MenuBarSection.Name]) async {
        guard let appState else {
            return
        }

        let isIceBarPresented = await appState.navigationState.isIceBarPresented
        let isSearchPresented = await appState.navigationState.isSearchPresented

        if !isIceBarPresented && !isSearchPresented {
            guard await appState.navigationState.isAppFrontmost else {
                logSkippingCache(reason: "Ice Bar not visible, app not frontmost")
                return
            }
            guard await appState.navigationState.isSettingsPresented else {
                logSkippingCache(reason: "Ice Bar not visible, Settings not visible")
                return
            }
            guard case .menuBarLayout = await appState.navigationState.settingsNavigationIdentifier else {
                logSkippingCache(reason: "Ice Bar not visible, Settings visible but not on Menu Bar Layout")
                return
            }
        }

        guard await !appState.itemManager.isMovingItem else {
            logSkippingCache(reason: "an item is currently being moved")
            return
        }

        guard await !appState.itemManager.itemHasRecentlyMoved else {
            logSkippingCache(reason: "an item was recently moved")
            return
        }

        await updateCacheWithoutChecks(sections: sections)
    }

    /// Updates the cache for all sections, if necessary.
    func updateCache() async {
        guard let appState else {
            return
        }

        let isIceBarPresented = await appState.navigationState.isIceBarPresented
        let isSearchPresented = await appState.navigationState.isSearchPresented
        let isSettingsPresented = await appState.navigationState.isSettingsPresented

        var sectionsNeedingDisplay = [MenuBarSection.Name]()
        if isSettingsPresented || isSearchPresented {
            sectionsNeedingDisplay = MenuBarSection.Name.allCases
        } else if
            isIceBarPresented,
            let section = await appState.menuBarManager.iceBarPanel.currentSection
        {
            sectionsNeedingDisplay.append(section)
        }

        await updateCache(sections: sectionsNeedingDisplay)
    }
}

// MARK: - Logger

private extension Logger {
    static let imageCache = Logger(category: "MenuBarItemImageCache")
}
