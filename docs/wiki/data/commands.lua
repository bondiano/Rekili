-- docs/wiki/data/commands.lua: the reviewed list of /rekili commands (tools/wiki/collect/commands.lua). Every command
-- in Options/ChatCommands.lua must be listed here as public (published on Slash-Commands) or internal (not
-- published); `make wiki-check` fails on a command in neither list, and on a listed command that no longer exists.
return {
    -- Public commands in display order.
    order = {
        "help",
        "set",
        "trackers",
        "shop",
        "shopping",
        "raid",
        "buffs",
        "supplies",
        "log",
        "plan",
        "review",
        "coach",
        "ranks",
        "train",
        "trainer",
        "ready",
        "preview",
        "burst",
        "archive",
        "pin",
        "queue",
        "mage",
        "why",
        "perf",
        "priority",
        "spec",
        "profile",
        "move",
        "unlock",
        "lock",
        "enable",
        "disable",
        "snapshot",
    },
    public = {
        preview = {
            does = "Shows the first three actions of the active rotation for one to three targets in short and long fights.",
        },
        burst = {
            usage = "burst [on | off]",
            does = "Toggles major cooldown recommendations for this fight or the next. Your saved settings stay unchanged.",
        },
        plan = {
            does = "Previews the active specialization’s item timing using a chosen duration or recent boss kills.",
        },
        coach = { does = "Opens class timing, reserves, boss preparation, forecast and solo training settings." },
        ranks = {
            does = "Compares direct healing ranks outside combat. Add a minimum amount to highlight the cheapest eligible rank.",
        },
        review = { does = "Opens the last completed fight and its recorded casts and recommendations out of combat." },
        train = { does = "Arms or cancels an automatic report for the next practice fight." },
        queue = {
            usage = "queue [on | off | 100-400]",
            does = "Shows or changes the queue cue. Its lead in milliseconds cannot exceed the client window.",
        },
        mage = { does = "Opens the Mage controls on a Mage character." },
        trainer = {
            usage = "trainer [task | free | campaign | diagnostic | resume | keys | book | heal]",
            does = "Opens the personal trainer, campaign or a standalone simulation outside combat.",
        },
        ready = { does = "Checks character setup, rotation bindings and supplies before a pull and for the raid." },
        archive = { does = "Browses the last three raid evenings, saved episodes and decision replays." },
        pin = {
            usage = "pin [action]",
            does = "Toggles an automatic explanation for an ability, up to three at a time.",
        },
        why = {
            usage = "why [action]",
            does = "Prints the first Primary rule and cost. With an action key or spell ID, explains the decision and marks it while recording.",
        },
        perf = {
            usage = "perf [on | off]",
            does = "Reports combat update times and proc latency. Turn the live readout on or off.",
        },
        log = {
            usage = "log [status | on | off | clear]",
            does = "Checks, enables, pauses or clears this character's local recommendation and cast history.",
        },
        trackers = {
            usage = "trackers [on / off / demo]",
            does = "Opens class trackers. Turn the current spec's panel on or off, or preview it out of combat.",
        },
        shop = {
            does = "Opens Shopping out of combat. Pick a specialization and session length, set quantities and copy missing items.",
        },
        shopping = { does = "The same as `/rekili shop`." },
        raid = {
            does = "Shows the current specialization's consumables, active effects, timers and bag counts out of combat.",
        },
        buffs = {
            usage = "buffs [on | off | reset]",
            does = "Toggles the food and elixir timers, including in combat. Reset restores the panel's position.",
        },
        supplies = {
            usage = "supplies [shop | raid]",
            does = "Opens the consumables planner. Defaults to Shopping.",
        },
        help = { does = "Lists the chat commands, with your specialization's settings and their current values." },
        set = {
            usage = "set <toggle | mode | cycle | spec> [value]",
            does = "Turns a toggle on or off, changes the display mode or target swaps, or changes a specialization setting.",
        },
        priority = {
            usage = "priority [name | default]",
            does = "Lists your specialization's priorities, switches to one by name, or returns to the built-in default.",
        },
        spec = {
            usage = "spec [name]",
            does = "Lists your class's specializations, or activates one for your current talent tree.",
        },
        profile = { usage = "profile [name]", does = "Lists your profiles, or switches to one by name." },
        move = { does = "Unlocks the displays so they can be moved. Not available in combat." },
        unlock = { does = "The same as `/rekili move`." },
        lock = { does = "Locks the displays in place." },
        enable = { does = "Turns Rekili on." },
        disable = { does = "Turns Rekili off." },
        snapshot = { does = "Takes a snapshot of the current recommendations, shown on the Snapshots tab." },
    },
    -- handled by Rekili:CmdLine itself, not a handler in the table
    builtin = { help = true },
    -- commands that are not published: developer tools and repairs
    internal = {
        stress = "a stress test of the priorities",
        dotinfo = "a developer dump of damage-over-time data",
        recover = "restores the default displays and priorities",
        fix = "repairs for specific broken settings",
        skeleton = "a developer tool that gathers specialization data",
        uikit = "the UI kit's developer gallery: every kit control in every state",
    },
    -- words a command accepts under another name (`/rekili set cds`): the word, and what it names
    wordAliases = {
        cooldowns = "The Major Cooldowns toggle",
        potions = "The Potions toggle",
        mode = "The display mode",
        cycle = "Target swaps",
        automatic = "The Automatic display mode",
    },
    -- words only an internal command reads, or that no command reads: their aliases are not published
    hiddenWords = {
        pack = "read by /rekili fix",
        lostmyui = "read by /rekili fix",
        infusion = "read by no public command",
    },
}
