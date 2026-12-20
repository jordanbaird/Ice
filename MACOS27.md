# macOS 27 support

macOS 27 moved every status item into `MenuBarAgent`, which draws them into a
single bar. There are no per-item windows any more, and an oversized status
item (Ice's old 10,000-point divider) is discarded instead of pushing other
items off screen. This is why older Ice builds show "Loading menu bar items"
and hide nothing on macOS 27.

This branch builds on the upstream `macos-26` branch and the experimental
macOS 27 work from [jordanbaird/Ice#980](https://github.com/jordanbaird/Ice/pull/980),
with additional hardening. Every macOS 27 path is gated on
`#available(macOS 27.0, *)`.

## What works on macOS 27

- Hiding and showing the Hidden section with Ice's button or a hotkey.
- The Ice Bar: clicking Ice's button shows the hidden items in a bar below it.
  On macOS 26 and later it is drawn with Liquid Glass, with Darkness and
  Transparency settings.
- The Menu Bar Layout editor: item thumbnails and moving items between sections.
- Menu bar appearance settings.
- Native input for every other item. The clock still opens Notification Center.

## What doesn't

- The search panel, show on hover/click/scroll, auto-rehide, item spacing and
  app-menu hiding are disabled on macOS 27.
- Without the Ice Bar, hidden items move into Apple's native overflow (the «
  button), so they are still reachable from there.
- Items in native overflow can only be photographed while the menu bar has
  room for them. Until then the Ice Bar uses their last valid capture or
  displays the application name.
- Clock, Control Center and other items hosted by `MenuBarAgent` can't be
  dragged from the Layout editor. You can still Command-drag them yourself.
- The default spacer mode reveals all items for native moves during editing.
  The experimental app-hiding mode keeps the current visibility in effect.

## How it works

**Enumeration.** Items are read through Accessibility from each running app's
extras menu bar. Items without a stable identifier are tracked by process-local
AX equality. MenuBarAgent's overflow button is excluded.

**Geometry.** An app's own extras menu bar keeps reporting the frame its item
had before macOS moved it, so items that leave the system overflow still look
stacked on its button. Positions therefore come from MenuBarAgent's own
accessibility tree: one window per display, one container per item, each
nesting the owning app's element. An item whose container overlaps the overflow
button or another container is treated as not drawn.

**Hiding.** Ice owns a blank status item immediately to the left of its visible
button. To hide, Ice widens it so `MenuBarAgent`'s own overflow takes everything
to its left, sized from Ice's position relative to the notch. To show, Ice
withdraws it, because even a one-point item reserves a visible slot. Changes are
coalesced to one every 300 ms so rapid clicks don't stack overflow animations.
No private API is used.

**Alignment.** Before hiding, Ice checks through its own accessibility frames
that the blank item sits directly left of its button. If it doesn't, Ice moves
only its own blank item with one native Command-drag. System hit testing returns
MenuBarAgent's unidentified host element there, so the drag is accepted only when
that element's frame matches Ice's own boundary frame.

**Ice Bar.** In Ice Bar mode the hidden items stay concealed, and only the bar
opens and closes. Clicking an item presses it through Accessibility, so nothing
returns to the menu bar. Only an item that answers neither `AXPress` nor
`AXShowMenu` falls back to revealing the items and clicking where MenuBarAgent
draws them.

**Thumbnails.** Other apps' status item images aren't available through any
API. One Retina screenshot of the menu bar strip is cropped using each item's
container frame. The menu bar is translucent, so the background is estimated at
the top and bottom of every column and blended between them. Dim dots and
signal bars can be separate from the brighter parts of an icon. The extractor
keeps those details when nearby pixels support them while filtering out faint
background streaks. A raw crop is never shown.

Concealed items aren't drawn, so pictures are taken just before concealing,
whenever items are revealed, and by a photo pass that runs once per launch: it
gives the spacer's width back in steps so macOS draws the concealed items long
enough to photograph them, then restores it. Pictures are saved under
`~/Library/Caches/com.jordanbaird.Ice/IceBarImages` and reused after a relaunch,
so a crowded menu bar only has to make room once. The `IceBarNoPhotoApps`
default lists bundle identifiers whose items change too often to photograph.
Screen Recording is only needed for these images.

## Hardening in this branch

- Ice never drags its boundary without a user action. Launch and background
  refreshes leave items expanded if alignment would need a drag.
- Native drags and clicks wait until no modifiers or buttons are held and
  nothing was typed in the last half second. Keyboard input is suppressed while
  the synthetic Command key is down.
- The Layout editor can't drag items hosted by `MenuBarAgent`. Synthetic drags
  of those items crashed `MenuBarAgent` during testing of #980.
- After a spacer is widened, Ice confirms that its own button is still on the
  bar; otherwise it withdraws the spacers and shows everything.
- `MenuBarItemService` accepts ad-hoc-signed builds
  ([jordanbaird/Ice#950](https://github.com/jordanbaird/Ice/pull/950)).
- Probe tools that posted real input or used the private assessment-mode API
  were removed.

## Troubleshooting

Set `defaults write com.jordanbaird.Ice DebugDumpMacOS27Glyphs -bool true` to
write menu bar captures, per-item crops and their frames to
`~/Library/Caches/com.jordanbaird.Ice/GlyphDebug`.

## Building

You need Xcode 27. SwiftUI's `@State` is a macro in the macOS 27 SDK, and its
plugin only ships with Xcode, so Command Line Tools can't build Ice.

To build a locally signed copy without an Apple Developer team:

```sh
xcodebuild -project Ice.xcodeproj -scheme Ice -configuration Release \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
  ENABLE_HARDENED_RUNTIME=NO \
  build
```

Hardened runtime has to be off for an ad-hoc build. Otherwise library validation
refuses to load the embedded Sparkle framework, which keeps Sparkle's own Team
ID, and Ice crashes at launch with "Library missing".

Copy `build/Build/Products/Release/Ice.app` to `/Applications`, then grant
Accessibility (required) and Screen Recording (optional) when asked. An ad-hoc
signature changes on every build, so macOS may ask for these permissions again
after you rebuild.

## Unit tests

The decision logic has standalone tests that build with `swiftc`. Run them all
with the Command Line Tools (no Xcode project or app launch needed):

```sh
Tests/run-all.sh
```

Before a release, also run the on-device checklist and the memory soak test in
[TESTING.md](TESTING.md).

Or build one by hand:

```sh
xcrun swiftc -O Ice/MenuBar/MenuBarItems/MacOS27NativeBoundary.swift \
  Tests/NativeMenuBarBoundaryTests.swift -o /tmp/ice-boundary-tests && /tmp/ice-boundary-tests
xcrun swiftc -O Ice/MenuBar/LayoutBar/MenuBarGlyphImage.swift \
  Tests/MenuBarGlyphImageTests.swift -o /tmp/ice-glyph-image-tests && /tmp/ice-glyph-image-tests
xcrun swiftc -O Ice/MenuBar/MenuBarItems/MacOS27HostedGeometry.swift \
  Tests/MacOS27HostedGeometryTests.swift -o /tmp/ice-hosted-geometry-tests && /tmp/ice-hosted-geometry-tests
xcrun swiftc -O Ice/MenuBar/MenuBarItems/MacOS27ApplicationLayout.swift \
  Tests/MacOS27ApplicationLayoutTests.swift -o /tmp/ice-app-layout-tests && /tmp/ice-app-layout-tests
```

## Experimental hiding without native overflow

Advanced settings includes **Hide apps without system overflow (experimental)**,
disabled by default. It uses the private `MenuBarClientCore` assessment-mode
visibility assertion to remove hidden applications from the native menu bar.
This prevents those hidden apps from creating a system `«` overflow group.
Visible items can still overflow when they exceed the available menu bar space.

In this mode, Layout keeps the current visibility in effect. Each app has
one draggable tile even when macOS publishes multiple presentations of the
same button. Dragging an application moves all of its icons together and
immediately updates visibility. Ice Bar prefers a live glyph over a saved
one or a text fallback. It shows separate buttons for an app once Ice sees
them together in distinct native positions on the same display. Until then
ambiguous records for a concealed app share a single button.
Ice saves the section and position by bundle identifier. The order applies to
Layout and the Ice Bar. macOS controls the physical menu bar order and system
items. New apps without a previous assignment start in Visible.

Layout uses offscreen status items when an app publishes no on-bar buttons
and checks MenuBarAgent for owners missing from the app scan. A missing
owner keeps its last items while the same process
is running. When the owner publishes items again, the new set replaces the old
one so changing status labels do not create extra tiles. Layout uses saved
status glyphs when available and works with Accessibility alone.

The Ice Bar displays captured status-item glyphs. Screen Recording is required
for those images. Opening the bar starts a refresh, and the existing three-second
image-cache timer refreshes it while it remains open. In app-hiding mode, Ice
temporarily reveals one owner at a time and waits for the menu bar animation.
It checks the native item position on the target display before and after
capturing the strip. Apps can briefly appear in the native menu bar during
this process. Ice prioritizes missing images and publishes each owner's
completed captures immediately. It rejects application crops with cut edges
or strongly off-center artwork and checks older saved images on first use.
Closing the bar or opening Layout invalidates the pending capture. A failed
capture keeps the last valid glyph or an app-name placeholder.

This is a private API and can change between macOS versions. Notification
Center may be unavailable while the assertion is active. Turning the option
off, revealing every section, or quitting Ice releases the assertion. A failed
or timed-out activation releases it and disables the experimental setting with
an error message. New application launches refresh the allow-list.

Run Ice from `/Applications` when using this mode. A second installed copy with
the same bundle identifier can confuse MenuBarAgent's application resolution.
Locally signed builds need their own Accessibility approval.

The private API selectors and their argument shapes are documented by the
[Hidden Bar](https://github.com/dwarvesf/hidden) and
[Stash](https://github.com/brentc22/stash) projects. This implementation adds
generation checks, cancellation, and a timeout around Ice's section lifecycle.

## Attribution

The macOS 27 compatibility work is by PWB97 in
[jordanbaird/Ice#980](https://github.com/jordanbaird/Ice/pull/980).
Accessibility enumeration was adapted from the GPLv3
[Thaw project](https://github.com/thaw-app/Thaw).
