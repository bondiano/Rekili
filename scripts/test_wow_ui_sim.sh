#!/bin/sh
set -eu

if ! simulator=$(command -v "${2:-wow-sim}"); then
    echo "Install the Forever build of wow-ui-sim or set WOW_SIM_BIN to its executable." >&2
    exit 1
fi

# Installed binaries find Blizzard UI and spell data relative to their real location.
simulator=$(realpath "$simulator")
archive=$1
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
failed=0

run_suite() {
    class=$1
    addon=$2
    suite=$3
    catalog=$4
    root="$stage/$class"
    mkdir "$root"
    unzip -q "$archive" -d "$root/AddOns"

    core="$root/AddOns/Rekili"
    cp "tests/wow-ui-sim/fixtures/$catalog" tests/wow-ui-sim/fixtures/RotationEnvironment.lua "$core/"
    # Install spell metadata before API capture and the rotation fixture once Rekili.State exists.
    awk -v catalog="$catalog" '
        /^embeds[.]xml/ { print catalog }
        { print }
        /^Rekili[.]lua[[:space:]]*$/ { print "RotationEnvironment.lua" }
    ' "$core/Rekili.toc" > "$root/Rekili.toc"
    mv "$root/Rekili.toc" "$core/Rekili.toc"

    tests="$root/AddOns/$addon/tests"
    mkdir "$tests"
    for file in tests/wow-ui-sim/"$suite"_*.lua; do
        # The original Frontier panel owns the display on a fresh install.
        # Test that installation separately, keeping these Rekili panel regressions.
        case "$file" in */mage_frontier321.lua) continue ;; esac
        cp "$file" "$tests/"
    done
    if [ "$class" = Mage ]; then
        printf '\nRekiliJasnahDB = { frontierPanel = "rekili" }\n' >> "$core/RotationEnvironment.lua"
    fi
    # A failed suite must not prevent the other class from being exercised.
    log="$root/run.log"
    if ! "$simulator" --addons-path "$root/AddOns" --session-wtf-path "$root/WTF" \
        --no-saved-vars --class "$class" run-tests "$addon" > "$log" 2>&1; then
        failed=1
    fi
    cat "$log"
    # run-tests can exit successfully after an error in a background callback.
    if grep -Eq '^Lua error:|^(Failed during loading|Loaded with Lua errors during loading|Load failures): [1-9]|^\[handler-budget-error\]' "$log"; then
        echo "$class: wow-ui-sim reported a runtime or loading error" >&2
        failed=1
    fi
    expected=$(awk '/^test\(/ { count++ } END { print count+0 }' "$tests"/*.lua)
    if [ "$expected" -eq 0 ] || ! sed "s/$(printf '\033')\\[[0-9;]*m//g" "$log" | grep -Eq "^$expected tests?, $expected passed, 0 failed"; then
        echo "$class: missing or unsuccessful test results (expected $expected tests)" >&2
        failed=1
    fi
}

run_suite Mage Rekili_JasnahMage mage MageAuraCatalog.lua
run_suite Priest Rekili_Priest priest PriestSpellCatalog.lua
exit "$failed"
