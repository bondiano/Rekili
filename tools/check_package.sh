#!/usr/bin/env bash
# Checks the addon folders at the zip root, LICENSE in Rekili/, the embedded libraries, no dev paths and TOC versions.
set -euo pipefail
zip=${1:?usage: check_package.sh <zip>}
list=$(unzip -Z1 "$zip")
fail=0
need() { grep -Fqx "$1" <<<"$list" || { echo "missing: $1"; fail=1; }; }
for a in Rekili Rekili_Shared Rekili_Druid Rekili_Warrior Rekili_Rogue Rekili_Paladin Rekili_Shaman Rekili_Hunter Rekili_Mage Rekili_Priest Rekili_Warlock; do need "$a/$a.toc"; done
for f in Rekili_JasnahMage.toc Settings.lua Appearance.lua Targets.lua Strategy.lua Adaptive.lua Encounters.lua Keys.lua Water.lua HUD.lua Window.lua Frontier321.lua FrontierBridge.lua Commands.lua ClassicDB-NOTICE.txt LibRangeCheck-NOTICE.txt FrontierMage-ClassicDB-NOTICE.txt FrontierMage-3.2.1-README.txt Consumables.lua Priorities.lua ReviewData.lua ReviewPanel.lua Review.lua Missiles.lua Register.lua; do need "Rekili_JasnahMage/$f"; done
need Rekili/LICENSE
need Rekili/embeds.xml
need Rekili/Media/Orbs.tga
for f in Catalog Model Readings Crystals Rows Panel Display; do need "Rekili/UI/Trackers/$f.lua"; done
for f in Catalog Timings Model Advisor Strategy Display BuffPanel; do need "Rekili/UI/Supplies/$f.lua"; done
for f in SupplyStock RotationLog FightHistory ClassCoach ClassTiming ClassRanks ArcaneBlast TargetForecast ClassReview; do need "Rekili/Integrations/$f.lua"; done
for f in DecisionTrace HealerAdvice Learning Preparation Burst PullCountdown RotationComparison RaidArchive RaidDrills RaidDrillsBarrow RaidDrillsHyjal RaidDisplays RaidStages RoleEvidence Training TrainingLessons; do need "Rekili/Integrations/$f.lua"; done
if grep -Ei '(^|/)Media/(Training|Raids)/|(^|/)(TrainingTerrain\.lua|PRODUCT\.md)$' <<<"$list"; then
    echo "unexpected local assets or development files in archive"
    fail=1
fi
for f in HealerAdvice Trainer TrainingAvatar TrainingBoard TrainingField TrainingStandins TrainingEffects TrainingMechanics TrainingLair TrainingArena TrainingGuide TrainingRound; do need "Rekili/UI/$f.lua"; done
need Rekili/Bindings.xml
for f in TrackerEditor TrackerLooks SupplyPlanner StrategyPlanner CombatTools WindowAce; do need "Rekili/Options/$f.lua"; done
need Rekili/UI/Kit/Window.lua
need Rekili/UI/FightReview.lua
need Rekili/UI/RotationPreview.lua
need Rekili/UI/ClassCoach.lua
need Rekili/UI/QueueCue.lua
need Rekili/Options/BlizzardEditMode.lua
for icon in Rekili General Displays Abilities Toggles Editor Cooldowns Profiles Search Snapshots Info Notifications \
    Potions Power Defensives Priorities DRUID HUNTER MAGE PALADIN PRIEST ROGUE SHAMAN WARLOCK WARRIOR JasnahMage \
    Shared YellowStar BlueReset WhiteCopy RedX GreenPlus WhiteUp WhiteDown WhiteRight WhiteEye Cycle Cancel Pause WARNING CheckMark; do
    need "Rekili/Textures/$icon.tga"
done
if grep -qvE '^Rekili(_(Shared|Druid|Warrior|Rogue|Paladin|Shaman|Hunter|Mage|Priest|Warlock|JasnahMage))?/' <<<"$list"; then
    echo "unexpected file outside Rekili addon folders"
    fail=1
fi
# A file can exist in the working tree yet be absent from a clean package.
# Check the actual load list, including any newly added companion modules.
while IFS= read -r toc; do
    while IFS= read -r file; do
        need "${toc%/*}/$file"
    done < <(unzip -p "$zip" "$toc" | tr '\\' '/' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; /^($|#)/d')
done < <(grep -E '^[^/]+/[^/]+\.toc$' <<<"$list")
# The embedded libraries (integration design 5.5): each one's main file and licence, and embeds.xml's guard opened by
# the packager: both Include lines outside every comment, LibHiddenValues first.
for l in LibHiddenValues LibTimeToDie; do need "Rekili/Libs/$l/$l.lua"; need "Rekili/Libs/$l/LICENSE"; done
incs=$(unzip -p "$zip" Rekili/embeds.xml | perl -0pe 's/<!--.*?-->//gs' | grep -o 'Libs.Lib[A-Za-z]*.Lib[A-Za-z]*\.xml' | tr '\\' '/' | tr '\n' ' ' || true)
[ "$incs" = "Libs/LibHiddenValues/LibHiddenValues.xml Libs/LibTimeToDie/LibTimeToDie.xml " ] ||
    { echo "embeds.xml: the library includes are not open in order: '$incs'"; fail=1; }
for bad in '^Rekili/src/' '/tests/' '/tools/' '/Testing/' '^Rekili/docs/' '(^|/)models/' '/APLs/' '\.simc$' '^Rekili/Makefile$' 'vendor\.lock' '^Rekili/\.' 'ForeverProbe'; do
    if grep -qE "$bad" <<<"$list"; then echo "unexpected: $(grep -E "$bad" <<<"$list" | head -3)"; fail=1; fi
done
ver=$(basename "$zip" .zip); ver=${ver#Rekili-}
ver=${ver%-forever}
for a in Rekili Rekili_Shared Rekili_Druid Rekili_Warrior Rekili_Rogue Rekili_Paladin Rekili_Shaman Rekili_Hunter Rekili_Mage Rekili_Priest Rekili_Warlock; do
    v=$(unzip -p "$zip" "$a/$a.toc" | tr -d '\r' | sed -n 's/^## Version: //p')
    [ "$v" = "$ver" ] || { echo "$a.toc Version '$v' != zip version '$ver'"; fail=1; }
done
# The companion addon retains its own version across upstream releases.
jasnah_version=$(unzip -p "$zip" Rekili_JasnahMage/Rekili_JasnahMage.toc 2>/dev/null | tr -d '\r' | sed -n 's/^## Version: //p' || true)
[[ "$jasnah_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Rekili_JasnahMage.toc has an invalid Version: '$jasnah_version'"; fail=1; }
[ $fail -eq 0 ] && echo "package ok: $zip"
exit $fail
