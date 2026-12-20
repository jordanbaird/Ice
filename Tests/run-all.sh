#!/bin/bash
# Builds and runs every standalone test in this folder.
#
# Each test is a small executable compiled together with the source files it
# checks, so no Xcode project, app launch or permission is needed. The Command
# Line Tools are enough.
#
# Usage: Tests/run-all.sh                 (from anywhere in the repository)
#        Tests/run-all.sh AverageColor    (only tests whose name contains it)

set -u
cd "$(dirname "$0")/.." || exit 1

out="${TMPDIR:-/tmp}/ice-tests"
mkdir -p "$out"
filter="${1:-}"

# test name | source files it is compiled with
tests=(
    "AverageColorTests|Ice/Utilities/CGImage+AverageColor.swift"
    "MacOS27ApplicationLayoutTests|Ice/MenuBar/MenuBarItems/MacOS27ApplicationLayout.swift"
    "MacOS27DynamicItemStateTests|Ice/MenuBar/MenuBarItems/MacOS27DynamicItemState.swift"
    "MacOS27HostedGeometryTests|Ice/MenuBar/MenuBarItems/MacOS27HostedGeometry.swift"
    "MacOS27LayoutOwnerTests|Ice/MenuBar/MenuBarItems/MacOS27DynamicItemState.swift"
    "MenuBarGlyphImageTests|Ice/MenuBar/LayoutBar/MenuBarGlyphImage.swift"
    "MenuBarOverlayGeometryTests|Ice/MenuBar/Appearance/MenuBarOverlayGeometry.swift"
    "NativeDragVisibilityStateTests|Ice/MenuBar/MenuBarItems/MacOS27NativeBoundary.swift"
    "NativeMenuBarBoundaryTests|Ice/MenuBar/MenuBarItems/MacOS27NativeBoundary.swift"
    "ScreenCaptureGeometryTests|Ice/Utilities/ScreenCaptureGeometry.swift"
)

passed=0
failed=()

run() {
    local name="$1"; shift
    local log="$out/$name.log"
    if ! "$@" >"$log" 2>&1; then
        echo "FAIL  $name (build)"; tail -20 "$log" | sed 's/^/      /'
        failed+=("$name"); return
    fi
    if ! "$out/$name" >>"$log" 2>&1; then
        echo "FAIL  $name"; tail -20 "$log" | sed 's/^/      /'
        failed+=("$name"); return
    fi
    echo "ok    $name"
    passed=$((passed + 1))
}

for entry in "${tests[@]}"; do
    name="${entry%%|*}"
    sources="${entry#*|}"
    [[ -n "$filter" && "$name" != *"$filter"* ]] && continue
    # shellcheck disable=SC2086
    run "$name" xcrun swiftc -O -parse-as-library $sources "Tests/$name.swift" -o "$out/$name"
done

# SpaceTypeBridgeTests links a C stand-in for a WindowServer function.
if [[ -z "$filter" || "SpaceTypeBridgeTests" == *"$filter"* ]]; then
    if xcrun clang -c Tests/SpaceTypeBridgeFixture.c -o "$out/SpaceTypeBridgeFixture.o" 2>"$out/fixture.log"; then
        run SpaceTypeBridgeTests xcrun swiftc -parse-as-library Shared/Bridging/Shims.swift \
            Tests/SpaceTypeBridgeTests.swift "$out/SpaceTypeBridgeFixture.o" -o "$out/SpaceTypeBridgeTests"
    else
        echo "FAIL  SpaceTypeBridgeTests (fixture)"; failed+=("SpaceTypeBridgeTests")
    fi
fi

echo
echo "$passed passed, ${#failed[@]} failed (logs in $out)"
[[ ${#failed[@]} -eq 0 ]]
