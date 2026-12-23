# Comparing Rekili recommendations with casts

After a fight, run `/reload` or log out to flush the character's saved variables. Use the character file under
`_forever_/WTF/Account/<account>/<realm>/<character>/SavedVariables/Rekili.lua`.
The account-level file with the same name holds the addon's settings.

Run these commands from the repository root with Python 3. The tool reads the serialized journal without running Lua.
The combat log is optional.

```sh
python3 tools/rotation_log.py "$character/SavedVariables/Rekili.lua" > casts.csv
python3 tools/rotation_log.py "$character/SavedVariables/Rekili.lua" --events > events.csv
python3 tools/rotation_log.py "$character/SavedVariables/Rekili.lua" --combat-log "$game/Logs/WoWCombatLog-122326_212523.txt" > joined.csv
```

## Reading a comparison

- The default display is `Primary`. Use `--display AOE` or another display name to compare a different first button.
  The tool takes the latest visible `SHOW` before `SENT` or, if absent, the first observed cast or channel start.
  A later recommendation cannot change the recorded decision. A hide, reload or gap in the sequence invalidates the previous button.
- `first_event` identifies the decision point. `outcome` distinguishes a success from a failed, interrupted or unresolved attempt.
  Filter for `outcome=SUCCESS` and `first_event=SENT` to study confirmed actions at request time.
  When the game hides a cast identifier, separate events remain separate rows.
- `match` compares the actual spell ID with the recommended rank. A blank means the comparison is unavailable,
  including item actions, missing buttons and casts first seen at completion. A difference alone does not establish an error.
- `seq` orders the bounded journal even when its slots wrap. `ms`, `shown_ms`, `due`, `success_ms` and aura expirations
  use the client's monotonic millisecond clock. `due` is the predicted time for the action.
  The local calendar clock `wall` uses `YYYYMMDDHHMMSS`.
- `mana` and `success_mana` are client readings when available. `estimate` and `floor` come from Rekili's model.
  `cost` is the price of the displayed recommendation. A difference between readings can include regeneration and other effects.
- `auras` and `success_auras` contain tracked spell IDs. For example, `400573=2@129900` records two charges expiring at
  client time 129900 ms. A question mark means unknown presence, a plus sign means active with hidden count.
  Use `--events` to inspect changes between request and completion or to see every display together.

## Optional advanced combat log

Use the same character's file from the same play session, with both logs on the same local clock.
The tool accepts only a unique player `SPELL_CAST_SUCCESS` with the same spell ID and local second in both files.
Missing, repeated or ambiguous records leave the combat columns blank. The join is based on time and spell ID
and can miss events near a second boundary. `combat_time` retains the original timestamp for inspection.

`combat_mana` and `combat_max` are the advanced record's snapshot. `combat_nominal_cost` is its nominal price.
For example, Arcane Blast can report 182 even when the charge multiplier raises the actual cost to 910.
For a mana gem, the snapshot may already include restored mana. Check neighboring observations before inferring expenditure.
