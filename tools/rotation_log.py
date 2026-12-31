#!/usr/bin/env python3
"""Compare recorded Rekili buttons with player casts, or export the raw timeline."""

import argparse
import csv
from collections import Counter
from datetime import datetime
from pathlib import Path
import re
import sys


FIELDS = "seq ms wall event display cast spell action cost due mana max estimate floor auras".split()
DECISIONS = {"SENT", "START", "CHANNEL_START"}
CAST_EVENTS = DECISIONS | {"SUCCESS", "FAILED", "INTERRUPTED", "CHANNEL_STOP"}
COLUMNS = (
    "seq ms wall cast spell first_event outcome display shown_seq shown_ms recommended_spell "
    "action cost due match mana max estimate floor auras success_ms success_wall success_mana "
    "success_auras combat_time combat_mana combat_max combat_nominal_cost"
).split()


def read_events(path):
    # Only the addon's flat string array is data. Never load a player's Lua as code.
    text = path.read_text(encoding="utf-8-sig")
    start = re.search(r'(?m)^RekiliRotationLog\s*=\s*\{', text)
    # SavedVariables may serialize nested details or strategies before rows.
    # Skip quoted braces and never cross into the next global.
    depth, rows = 1, None
    if start:
        tokens = re.compile(r'"(?:[^"\\]|\\.)*"|[{}]|(?:\["rows"\]|\brows)\s*=\s*\{')
        for token in tokens.finditer(text, start.end()):
            value = token.group()
            if value == "}":
                depth -= 1
                if not depth:
                    break
            elif value.endswith("{"):
                if depth == 1 and value != "{":
                    rows = re.match(r"([^{}]*)\}", text[token.end():])
                    break
                depth += 1
    if not rows:
        raise ValueError("RekiliRotationLog.rows missing. Check the character file after /reload.")
    events = []
    for line in re.findall(r'"([^"\r\n]*)"', rows.group(1)):
        fields = line.split("|")
        if fields[0] != "RK1" or len(fields) != len(FIELDS) + 1:
            raise ValueError("Unsupported or damaged RekiliRotationLog row")
        event = dict(zip(FIELDS, fields[1:]))
        event["seq"] = int(event["seq"])
        events.append(event)
    events.sort(key=lambda e: e["seq"])
    return events


def cast_rows(events, display):
    """Freeze the selected display at the first event of each cast, including queued casts."""
    rows, pending = [], {}
    shown, prev = {}, None
    for event in events:
        kind, seq, key = event["event"], event["seq"], event["cast"]
        if kind == "WORLD" or (prev is not None and seq != prev + 1):
            # A missing HIDE/SHOW or a reload makes the previous button unreliable.
            shown = {}
            pending.clear()
        prev = seq
        if kind in ("SHOW", "HIDE") and event["display"] == display:
            shown = event if kind == "SHOW" else {}
        if kind not in CAST_EVENTS:
            continue
        row = pending.get(key)
        if row is None:
            row = {name: event[name] for name in ("seq", "ms", "wall", "cast", "spell", "mana", "max",
                                                 "estimate", "floor", "auras")}
            row.update(first_event=kind, display=display, outcome="unknown")
            if kind in DECISIONS and shown:
                row.update(shown_seq=shown["seq"], shown_ms=shown["ms"], recommended_spell=shown["spell"],
                           action=shown["action"], cost=shown["cost"], due=shown["due"])
            rows.append(row)
            if key:  # Hidden GUIDs cannot safely join overlapping attempts of the same spell.
                pending[key] = row
        if event["spell"] and (not row["spell"] or kind == "SUCCESS"):
            row["spell"] = event["spell"]
        if kind == "SUCCESS":
            row.update(outcome=kind, success_ms=event["ms"], success_wall=event["wall"],
                       success_mana=event["mana"], success_auras=event["auras"])
        elif kind in ("FAILED", "INTERRUPTED"):
            row["outcome"] = kind
    for row in rows:
        # A negative action ID is an item, whose use spell has a different ID.
        predicted, actual = row.get("recommended_spell", ""), row["spell"]
        if predicted.isdecimal() and actual.isdecimal() and int(predicted) > 0 and int(actual) > 0:
            row["match"] = "yes" if predicted == actual else "no"
    return rows


def add_combat(rows, path):
    """Join only unique same-second player successes. Retain the game's subsecond clock."""
    keys = Counter((r["success_wall"], r["spell"]) for r in rows if r.get("success_wall") and r["spell"])
    matches = {}
    with path.open(encoding="utf-8-sig", errors="replace") as source:
        for line in source:
            stamp, _, body = line.partition("  ")
            if not body.startswith("SPELL_CAST_SUCCESS,Player-"):
                continue
            try:
                fields = next(csv.reader([body]))
                if len(fields) < 31 or not int(fields[3], 0) & 1 or fields[12] != fields[1] or fields[22] != "0":
                    continue
                wall = datetime.strptime(stamp.partition(".")[0], "%m/%d/%Y %H:%M:%S").strftime("%Y%m%d%H%M%S")
                key = (wall, fields[9])
                if keys[key] != 1:
                    continue
                mana, maximum, cost = map(int, fields[23:26])
            except (ValueError, csv.Error):
                continue
            if key in matches:
                matches[key] = None
            else:
                matches[key] = dict(combat_time=stamp, combat_mana=mana, combat_max=maximum,
                                    combat_nominal_cost=cost)
    for row in rows:
        data = matches.get((row.get("success_wall"), row["spell"]))
        if data:
            row.update(data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("saved", type=Path, help="character SavedVariables/Rekili.lua")
    parser.add_argument("--display", default="Primary", help="display to compare (default Primary)")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--events", action="store_true", help="write all events in sequence order instead of casts")
    mode.add_argument("--combat-log", type=Path, help="attach unambiguous player mana records from an advanced log")
    args = parser.parse_args()
    try:
        events = read_events(args.saved)
        rows = events if args.events else cast_rows(events, args.display)
        if args.combat_log:
            add_combat(rows, args.combat_log)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    writer = csv.DictWriter(sys.stdout, fieldnames=FIELDS if args.events else COLUMNS, lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)


if __name__ == "__main__":
    main()
