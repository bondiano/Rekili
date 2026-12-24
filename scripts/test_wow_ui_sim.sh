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
    cp tests/wow-ui-sim/"$suite"_*.lua "$tests/"
    "$simulator" --addons-path "$root/AddOns" --session-wtf-path "$root/WTF" \
        --no-saved-vars --class "$class" run-tests "$addon"
}

run_suite Mage Rekili_JasnahMage mage MageAuraCatalog.lua
run_suite Priest Rekili_Priest priest PriestSpellCatalog.lua
