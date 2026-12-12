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

    core="$root/AddOns/Hekili"
    cp "tests/wow-ui-sim/fixtures/$catalog" "$core/"
    # Load the fixture before the core captures the client APIs.
    awk -v catalog="$catalog" '/^embeds.xml/ { print catalog } { print }' "$core/Hekili.toc" > "$root/Hekili.toc"
    mv "$root/Hekili.toc" "$core/Hekili.toc"

    tests="$root/AddOns/$addon/tests"
    mkdir "$tests"
    cp tests/wow-ui-sim/"$suite"_*.lua "$tests/"
    "$simulator" --addons-path "$root/AddOns" --session-wtf-path "$root/WTF" \
        --no-saved-vars --class "$class" run-tests "$addon"
}

run_suite Mage Hekili_JasnahMage mage MageAuraCatalog.lua
run_suite Priest Hekili_Priest priest PriestSpellCatalog.lua
