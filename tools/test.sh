#!/bin/bash
# The one entry point for running tests, locally and in CI. See docs/TESTING.md.
#
#   tools/test.sh fast       the whole package suite (swift test)
#   tools/test.sh coverage   fast suite with coverage, then the per-module coverage gate
#   tools/test.sh tz         fast suite under UTC+14 and UTC-8
#   tools/test.sh e2e        XCUITest on the simulator
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
package="$root/Packages/WellnessKit"

case "${1:-fast}" in
  fast)
    cd "$package" && swift test
    ;;
  coverage)
    cd "$package"
    swift test --enable-code-coverage
    "$root/tools/coverage/check.py" "$(swift test --show-codecov-path)" "${@:2}"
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
    sed -n '2,8p' "$0"
    exit 2
    ;;
esac
