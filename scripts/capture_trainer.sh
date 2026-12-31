#!/bin/sh
# From the repository root, render all scenes or supply scene names after the ZIP.
set -eu

archive=${1:?usage: scripts/capture_trainer.sh path/to/Rekili-forever.zip [scene ...]}
shift
if [ "$#" -eq 0 ]; then
    set -- campaign lesson feedback boss phase impact storm void mirror final review healer raids hazard hyjal guide takeoff landing volley
fi
sim=$(realpath "$(command -v "${WOW_SIM_BIN:-wow-sim}")")
out=${REKILI_SCREENSHOTS:-docs/screenshots/trainer}
mkdir -p "$out"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
unzip -q "$archive" -d "$stage/AddOns"
core="$stage/AddOns/Rekili"
cp tests/wow-ui-sim/fixtures/RotationEnvironment.lua "$core/"
cp tools/trainer_screenshots/Locale.lua "$core/ScreenshotLocale.lua"
awk '
    /^embeds[.]xml/ { print "ScreenshotCatalog.lua"; print "ScreenshotLocale.lua" }
    { print }
    /^Rekili[.]lua[[:space:]]*$/ { print "RotationEnvironment.lua" }
' "$core/Rekili.toc" > "$stage/Rekili.toc"
mv "$stage/Rekili.toc" "$core/Rekili.toc"

for scene in "$@"; do
    class=Mage
    catalog=MageAuraCatalog
    script=Scene
    width=1800
    height=1400
    scale=2
    if [ "$scene" = healer ]; then
        class=Priest
        catalog=PriestSpellCatalog
        script=Healer
    fi
    cp "tests/wow-ui-sim/fixtures/$catalog.lua" "$core/ScreenshotCatalog.lua"
    case "$scene" in
        film[1-6]) frame=RekiliLairFilm; crop=3580x1464+0+0; width=3580; height=1464; scale=1; script=LairFilm ;;
        campaign|healer|raids|guide|takeoff|landing|encounter-[0-9][0-9][0-9][0-9]-[1-3]|stages-[0-9][0-9][0-9][0-9]-[1-9])
            frame=RekiliTrainingCenter; crop=1664x1320+68+40 ;;
        lesson|feedback|boss|phase|impact|storm|void|mirror|final|review|hazard|hyjal|volley)
            frame=RekiliTrainingRound; crop=1540x1284+130+58 ;;
        *) echo "Unknown trainer scene: $scene" >&2; exit 1 ;;
    esac
    {
        printf 'RekiliCaptureScene = "%s"\n' "$scene"
        cat "tools/trainer_screenshots/$script.lua"
    } > "$stage/scene.lua"
    log="$stage/$scene.log"
    if ! "$sim" --no-saved-vars --class "$class" --addons-path "$stage/AddOns" \
        --session-wtf-path "$stage/WTF-$scene" --exec-lua "@$stage/scene.lua" \
        screenshot --width "$width" --height "$height" --ui-scale "$scale" --filter "$frame" \
        --crop "$crop" --png --output "$stage/$scene.png" > "$log" 2>&1; then
        tail -n 30 "$log" >&2
        exit 1
    fi
    if grep -Eq '^\[exec-lua\] error:' "$log"; then
        grep -A8 '^\[exec-lua\] error:' "$log" >&2
        exit 1
    fi
    if grep -Eq '^Lua error:|^(Failed during loading|Loaded with Lua errors during loading|Load failures): [1-9]|^\[handler-budget-error\]' "$log"; then
        grep -B2 -A6 -E '^Lua error:|^\[handler-budget-error\]|during loading|Load failures' "$log" >&2
        exit 1
    fi
    mv "$stage/$scene.png" "$out/$scene.png"
    printf 'Captured %s from %s\n' "$out/$scene.png" "$archive"
done
