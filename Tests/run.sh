#!/bin/bash
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
if [[ -z "${DEVELOPER_DIR:-}" && "$(/usr/bin/xcode-select -p)" == /Library/Developer/CommandLineTools && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

work_dir="$(mktemp -d "${TMPDIR:-/tmp}/muli-tests.XXXXXXXX")"
trap 'rm -rf -- "$work_dir"' EXIT
cd "$project_dir"

/usr/bin/xcrun --sdk macosx swiftc -module-cache-path "$work_dir/cache" \
    Shared/CalendarDay.swift Shared/ChineseCalendar.swift Shared/FestivalCalendars.swift \
    Shared/SolarTerms.swift Shared/MainlandHolidays.swift Shared/SharedState.swift \
    App/HolidayFeed.swift App/MenuBarDateFormat.swift Tests/RegressionTests.swift \
    -o "$work_dir/MuliTests"
"$work_dir/MuliTests"
