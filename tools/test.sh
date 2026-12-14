#!/bin/bash
# The one entry point for running tests, locally and in CI. See docs/TESTING.md.
#
#   tools/test.sh fast       the whole package suite (swift test)
#   tools/test.sh release    persistence, stores and services suites built optimised (-c release)
#   tools/test.sh full       fast, then release
#   tools/test.sh coverage   fast suite with coverage (every test bundle merged), then the per-module gate
#   tools/test.sh tz         fast suite under UTC+14 and UTC-8
#   tools/test.sh e2e        XCUITest on the simulator
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
package="$root/Packages/WellnessKit"

# The suites that touch SwiftData, run from an optimised build. Some SwiftData traps
# only happen under -O (BR-3: a #Predicate over a protocol requirement crashed every
# save in the shipped app while the Debug suite stayed green). -enable-testing keeps
# @testable imports working. Its own .build/release tree, so it never invalidates fast.
release_suites='WellnessPersistenceTests|WellnessStoresTests|WellnessServicesTests'
run_release() {
  cd "$package" && swift test -c release -Xswiftc -enable-testing --filter "$release_suites"
}

case "${1:-fast}" in
  fast)
    cd "$package" && swift test
    ;;
  release)
    run_release
    ;;
  full)
    (cd "$package" && swift test)
    run_release
    ;;
  coverage)
    # Every test target is its own bundle: merge all of them (export.py), never the
    # single-bundle file `swift test --show-codecov-path` names.
    cd "$package"
    "$root/tools/coverage/export.py" clean "$package"
    swift test --enable-code-coverage
    report="$package/.build/coverage-merged.json"
    "$root/tools/coverage/export.py" export "$package" "$report"
    "$root/tools/coverage/check.py" "$report" "${@:2}"
    ;;
  tz)
    cd "$package"
    for zone in Pacific/Kiritimati America/Los_Angeles; do
      echo "== TZ=$zone"
      TZ="$zone" swift test
    done
    ;;
  e2e)
    cd "$root"
    xcodebuild test -project WellnessApp.xcodeproj -scheme WellnessApp \
      -destination "${E2E_DESTINATION:-platform=iOS Simulator,name=iPhone 17}" \
      -only-testing:WellnessAppUITests \
      ${E2E_DERIVED_DATA:+-derivedDataPath "$E2E_DERIVED_DATA"} \
      ${E2E_RESULT_BUNDLE:+-resultBundlePath "$E2E_RESULT_BUNDLE"} \
      ${CI:+CODE_SIGNING_ALLOWED=NO}
    ;;
  *)
    sed -n '2,10p' "$0"
    exit 2
    ;;
esac
