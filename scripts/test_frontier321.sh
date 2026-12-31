#!/bin/sh
# Run Frontier's first-login and Practice checks against a pristine release ZIP.
set -eu
archive=${1:?usage: test_frontier321.sh archive.zip [wow-sim]}
simulator=$(command -v "${2:-${WOW_SIM_BIN:-wow-sim}}") || {
    echo "Install the Forever build of wow-ui-sim or set WOW_SIM_BIN." >&2
    exit 1
}
simulator=$(realpath "$simulator")
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
unzip -q "$archive" -d "$stage/AddOns"
tests="$stage/AddOns/Rekili_JasnahMage/tests"
mkdir "$tests"
cp "$(dirname "$0")/../tests/wow-ui-sim/mage_frontier321.lua" "$tests/"
addon="$stage/AddOns/Rekili_JasnahMage"
cp "$(dirname "$0")/../tests/wow-ui-sim/fixtures/FrontierAuraContainer.lua" "$addon/"
awk '/^FrontierBridge[.]lua/ { print "FrontierAuraContainer.lua" } { print }' "$addon/Rekili_JasnahMage.toc" > "$stage/test.toc"
mv "$stage/test.toc" "$addon/Rekili_JasnahMage.toc"
log="$stage/run.log"
failed=0
if ! "$simulator" --addons-path "$stage/AddOns" --session-wtf-path "$stage/WTF" \
    --no-saved-vars --class Mage run-tests Rekili_JasnahMage > "$log" 2>&1; then
    failed=1
fi
cat "$log"
# The simulator can return success after a failed startup callback.
if grep -Eq '^Lua error:|^(Failed during loading|Loaded with Lua errors during loading|Load failures): [1-9]|^\[handler-budget-error\]' "$log"; then
    echo "Frontier: runtime or loading error" >&2
    failed=1
fi
expected=$(awk '/^test\(/ { count++ } END { print count+0 }' "$tests/mage_frontier321.lua")
if [ "$expected" -eq 0 ] || ! sed "s/$(printf '\033')\\[[0-9;]*m//g" "$log" | grep -Eq "^$expected tests?, $expected passed, 0 failed"; then
    echo "Frontier: missing or unsuccessful test results (expected $expected tests)" >&2
    failed=1
fi
exit "$failed"
