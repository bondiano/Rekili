-- CN25's historical Guardian request puts Lacerate inside target-count groups.
-- Pin the translation inputs here, as for Feral. The shipped recipe inserts
-- extra actions before Lacerate in the newer, flat default list.
return {
    class = "DRUID",
    pack = "Guardian (wowsims.com)",
    spec = "guardian",
    name = "Guardian",
    apl = "ui/specs/druid/feralbear/apls/adaptive.apl.json",
    tank = true,
    executePhase = "execute_phase",
    map = {},
    exclusive = { [9907] = true, [9898] = true },
    focus = { maul = 2, lacerate = 2, demoralizing_roar = 2 },
    maintenance = { demoralizing_roar = "maintain_demoralizing_roar" },
    leveling = {},
    levelingFirst = { "bear_form,if=!buff.bear_form.up" },
    settings = {
        bleed_immune = { default = false, desc = "the target takes no bleeds, set by the player" },
    },
}
