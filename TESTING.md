# Testing a release

Ice drives the menu bar through Accessibility, private WindowServer calls and
synthetic input, so most failures only show on a real Mac. Run all three parts
before a release, and record the results in the table at the end.

## 1. Standalone tests

```sh
Tests/run-all.sh
```

These cover the decision logic that doesn't need a running app: section
layout, hosted item geometry, the native boundary, glyph cleanup, the overlay
shape, average colors and capture regions. CI runs them on every pull request.

## 2. On-device checklist

Use a Release build, signed the way users will get it. Before you start, remove
any older Ice entry from System Settings → Privacy & Security → Accessibility
and Screen & System Audio Recording, then grant both permissions to the new
build.

Write down the macOS build (`sw_vers`) and the Mac model. Do each step with
some apps in the hidden section and some visible.

**Hiding**
- [ ] Clicking Ice's button hides and shows the hidden section.
- [ ] The hotkey does the same.
- [ ] Auto-rehide hides the items again after the set delay.
- [ ] With items hidden, clicking the clock, Wi-Fi, battery and Control Center
      opens each one's own menu (#1014).

**Ice Bar**
- [ ] With "Use Ice Bar" on, the bar opens under Ice's button and shows every
      hidden item, each with its icon.
- [ ] Clicking an item in the bar opens that item's menu, every time, ten times
      in a row (#911).
- [ ] The hidden items stay out of the menu bar while the Ice Bar is used.

**Layout editor**
- [ ] Settings → Menu Bar Layout lists every item, with icons (#744, #891, #951).
- [ ] Moving an item between sections takes effect, and survives quitting and
      reopening Ice.

**Apps coming and going**
- [ ] An app in the hidden section, quit and reopened while Ice is running,
      comes back hidden and at its normal width (#1007).
- [ ] A new app's item appears in the visible section.

**System events**
- [ ] After sleep and wake, hiding still works and nothing hidden has appeared.
- [ ] After a restart with Ice set to open at login, the layout is the same.
- [ ] Plugging in and unplugging an external display keeps the layout, and the
      Ice Bar opens on the display with the active menu bar.
- [ ] On a Mac with a notch and many items, no item is stuck behind the notch
      with no way to reach it.
- [ ] In a fullscreen app, the menu bar and Ice Bar still work when revealed.

**Updates and permissions**
- [ ] On first launch, the "Check for updates automatically?" window responds
      to its buttons (#681).
- [ ] Revoking and re-granting Accessibility recovers without restarting the Mac.

**Crashes**
- [ ] Console.app → Crash Reports has no Ice or MenuBarAgent report from this run.

## 3. Memory soak test

Leave Ice running with your usual settings (including a menu bar tint and the
Ice Bar, if you use them) and run:

```sh
sudo Tests/soak.sh 48 60
```

It writes a sample every hour for 48 hours to `ice-soak-<date>.csv`. The test
passes if Ice's memory levels off after the first hours, and WindowServer's
footprint doesn't climb steadily (#530, #819). Without `sudo` the WindowServer
footprint column stays empty and only resident memory is recorded.

## Results

| Date | Ice commit | macOS build | Mac | Tests | Checklist | Soak (48 h) | Notes |
|---|---|---|---|---|---|---|---|
| | | | | | | | |
