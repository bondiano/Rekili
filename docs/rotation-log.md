# Comparing Rekili recommendations with casts

## Raid evenings and replays

When recording is enabled, `RekiliRaidArchive` stores a versioned per-character archive alongside the 24,000-row RK1 journal. The RK1 columns remain compatible with the offline reader. The archive groups pulls across raids and midnight until a two-hour break or **End evening**. Only three evenings are retained. The most recent non-raid pull is also available in memory. Starred clips retain their own referenced snapshots and the selected event independently of the source pull.

Open `/rek archive` or select **Explain and replay** from the review's decision browser. The archive records local request numbers, published decisions, observable resources and changes in effects. It contains no player names, unit GUIDs or macro text. An advice snapshot can identify a party or raid slot. Explicit healer assignment names live only in the separate local preparation settings.

Optional per-request observations in the archive refer to the sequence number at `SENT`. They preserve a bounded health range, a lower bound on reachable enemies, evidence of incoming attention and an available defense, or an anonymous healing decision. A separate defensive recommendation leaves Primary unchanged. Only a linked successful cast closes these observations. Missing evidence, interrupted attempts and gaps are excluded. The fields travel with a starred clip, and older pulls remain readable without them.

Use `/rek log off` to stop recording. **`/rek log clear` removes the journal, all evenings and favorites, the associated suspended replay and combat assessments.** Removing one favorite in the archive leaves the source intact. Campaign mastery and ordinary exercises are independent. See [measurements](training-benchmark.md) for the synthetic stress test.

## In-game review

Use `/rek review` after combat to inspect the latest complete pull without reloading. Select a cast on the
timeline or use the navigation buttons. A previous attempt must match the specialization, encounter and
difficulty. Use `/rek train` before a practice fight to mark it for comparison and open the report on leaving combat.

During a pull, use `/rek log mark` to bookmark the current Primary recommendation. Jasnah's `/rek mage why`
also adds a marker. Open **Decisions** to compare the first three calculated and displayed actions, including
changes to a later slot while the first stays the same. A held icon comes from the previous update. Inspect
the priority rule, cast and GCD timers and, for Mages, visible Fire Blast and Arcane Wrath cooldowns.
Copy selects the current decision and its neighbours for sharing. Older logs still support cast review.

The match count covers successful requests with a comparable positive spell ID on Primary at `SENT`.
Jasnah's separate Frontier score also credits appropriate area spells while the AoE indicator is visible
and usable alternatives in range while the primary spell is gray. These allowances leave the exact match count intact.
The longest interval includes casting time. A channel ending over 100 ms before its latest known end is
flagged for inspection. Its timer alone cannot establish how many ticks landed. A fresh proc marks a tracked
Mage aura first observed within 400 ms of the request. An observation can lag behind the game event.

For Mages, **Class review** links to the first cast of the longest Arcane Blast run and counts runs of 7–8
and 9 or more. Only successful requests for the same spell ID count. Another global-cooldown action,
an interrupted request, a break in the log, death or a gap of 18 seconds ends a run. Off-GCD actions
do not break it. The four-stack fraction uses only readable charge counts at request time. Finishing
advice requires a confirmed kill. Run length does not affect the grade or estimate damage lost.

The ring holds up to 24,000 events. The planner stores up to 64 separate kill summaries in
`RekiliRotationLog.strategies`. Use `/rek log off` to stop both recorders or `/rek log clear` to clear both histories.

## Offline export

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
  use the client's monotonic millisecond clock. `due` is the predicted action time on `SHOW` and the observed
  channel end on `CHANNEL_START` and `CHANNEL_UPDATE`.
  The local calendar clock `wall` uses `YYYYMMDDHHMMSS`.
- RK1 retains 16 fields. On `BEGIN`, `spell` holds the specialization ID and `display` can contain `practice`.
  The `BOSS`, `WIN`, `WIPE` and `BOSS_END` markers use `spell` for the encounter ID and `action` for difficulty
  when available. They can occur just outside the combat boundaries.
- `mana` and `success_mana` are client readings when available. `estimate` and `floor` come from Rekili's model.
  `cost` is the price of the displayed recommendation. A difference between readings can include regeneration and other effects.
- `auras` and `success_auras` contain tracked spell IDs. For example, `400573=2@129900` records two charges expiring at
  client time 129900 ms. A question mark means unknown presence, a plus sign means active with hidden count.
  On non-Mage `SENT` rows, a zero records a confirmed absence of a watched effect. An empty field carries no observation.
  Use `--events` to inspect changes between request and completion or to see every display together.

## Optional advanced combat log

Use the same character's file from the same play session, with both logs on the same local clock.
The tool accepts only a unique player `SPELL_CAST_SUCCESS` with the same spell ID and local second in both files.
Missing, repeated or ambiguous records leave the combat columns blank. The join is based on time and spell ID
and can miss events near a second boundary. `combat_time` retains the original timestamp for inspection.

`combat_mana` and `combat_max` are the advanced record's snapshot. `combat_nominal_cost` is its nominal price.
For example, Arcane Blast can report 182 even when the charge multiplier raises the actual cost to 910.
For a mana gem, the snapshot may already include restored mana. Check neighboring observations before inferring expenditure.
