<!--
Purpose: How another addon, a WeakAura or a macro reads and changes Rekili's toggles and display mode.
Type: How-to and reference
Audience: addon and WeakAura authors, macro writers
Prerequisites: [Integration overview](Integration-Overview).
-->
The **toggles and commands** are the part of the integration surface that reads and changes Rekili's [toggles](Toggles) and display mode from outside: `Rekili:GetToggleState` reads them, the WeakAuras event `REKILI_TOGGLE` says when one changed, the public chat commands change them from a macro, and the LibDataBroker data source `Rekili` shows them on a panel bar.

## When to use it

- An addon that needs the state of a toggle, such as whether major cooldowns may be recommended, calls `Rekili:GetToggleState`.
- A WeakAura that follows a toggle listens to `REKILI_TOGGLE` ([WeakAuras](Integration-WeakAuras#example-follow-a-toggle) has a complete aura).
- A macro or a button that changes a toggle, pauses the displays or switches the priority uses a chat command.
- A display addon for LibDataBroker, such as a panel bar, shows the mode and the toggles from the data source `Rekili`.

An addon never changes a toggle by writing to Rekili's tables.

## Example

An addon that reads the toggle and the mode, in a file of an addon with `## Dependencies: Rekili` in its TOC, from `PLAYER_LOGIN` on:

```lua
if Rekili:GetToggleState("cooldowns") then
    -- major cooldowns may be recommended
end

local mode = Rekili:GetToggleState("mode") -- "automatic", "single", "aoe", "dual" or "reactive"
```

A macro that turns the major cooldowns on, resumes the displays and shows single-target recommendations:

```text
/rekili set cooldowns on
/rekili set pause off
/rekili set mode single
```

## Reference

| Name | Kind | Does |
|---|---|---|
| `Rekili:GetToggleState(name)` | Function | Returns the state of a toggle or the display mode |
| `REKILI_TOGGLE` | WeakAuras event | Sent when a toggle changes |
| The public chat commands | Commands | Change toggles, the mode, the priority and the profile, also from a macro |
| `Rekili` | LibDataBroker data source name | Shows the mode and toggles on a display addon for LibDataBroker |

### GetToggleState

`Rekili:GetToggleState(name)` returns the state of a toggle. It only reads: an addon changes a toggle with a [chat command](#chat-commands-in-macros), never by writing to Rekili's tables.

| `name` | Returns |
|---|---|
| `mode` | The display mode: `automatic`, `single`, `aoe`, `dual` or `reactive` ([Display modes](Toggles#display-modes)) |
| `pause` | `true` while the displays are paused, else `false` |
| `cooldowns`, `minor_cooldowns`, `defensives`, `interrupts`, `potions`, `movement`, `custom1`, `custom2` | `true` when the toggle is on, `false` when it is off |
| Any other name | nil |

### REKILI_TOGGLE

`REKILI_TOGGLE` is a WeakAuras event, so only a WeakAura can receive it; another addon reads `Rekili:GetToggleState` when it needs the state. Its arguments are the toggle's name and its new state, the same value `Rekili:GetToggleState(name)` returns.

| Argument | Meaning |
|---|---|
| 1 | The toggle's name, as in the `GetToggleState` table |
| 2 | Its new state |

It is sent:

- after every change of a toggle that Rekili accepts, from a keybinding, a chat command or macro, the minimap menu or the options. A change that sets the state the toggle already has is sent too. A command that is refused, such as `/rekili set mode` with a word that is not a mode, changes nothing and sends nothing;
- each time the displays are paused or resumed, with the name `pause`. `/rekili set pause on` pauses them and `/rekili set pause off` resumes them; when they already are in that state, it is sent without pausing or resuming again;
- once for each toggle, `pause` included, when Rekili starts and when the profile is switched, copied or reset.

It is sent only when WeakAuras is loaded at that moment. Taking a snapshot does not send it.

### Chat commands in macros

Every public chat command also works in a macro. A macro can change a toggle, pause, the display mode, a specialization setting, the priority or the profile. A toggle or pause changed this way sends `REKILI_TOGGLE` like any other change:

```text
/rekili set cooldowns on
/rekili set pause off
/rekili set mode single
/rekili priority default
```

[Slash commands](Slash-Commands) lists every command and what it takes; [Toggles](Toggles) has the names `/rekili set` takes.

### The LibDataBroker data source

Rekili registers a LibDataBroker data source named `Rekili`. A display addon for LibDataBroker, such as a panel bar, lists it under that name, shows the display mode and the main toggles as its text, and opens Rekili's menu when it is clicked. Only the name is promised: what the data source holds (its text, icon and click handler) is internal and can change.

### Load order

`Rekili:GetToggleState` can be called after Rekili's saved settings have loaded; from `PLAYER_LOGIN` on it is always safe. `REKILI_TOGGLE` is sent only when WeakAuras is loaded at that moment.

## Gotchas

- **Read only.** `GetToggleState` never changes anything; change a toggle with a chat command.
- **Same state again.** `REKILI_TOGGLE` is also sent when a change sets the state the toggle already has, and once for every toggle at start and on a profile change: compare with the state you hold.
- **Refused commands** send nothing, so a typo in a macro shows no event.

## See also

- [Toggles](Toggles): what each toggle does
- [Slash commands](Slash-Commands)
- [WeakAuras](Integration-WeakAuras)
