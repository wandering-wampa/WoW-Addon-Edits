#!/usr/bin/env python3
"""
CritterDeck Wild Pet Spawn & Zone Metadata Builder.

Generates addons/CritterDeck/Data/WildSpawnData.lua from clean, reproducible
open sources:
  1. Official Blizzard DB2 tables (via https://wago.tools/db2/):
     BattlePetSpecies, UiMap, and UiMapAssignment.
  2. MIT-licensed AllTheThings (https://github.com/ATTWoWAddon/AllTheThings,
     Copyright (c) 2026 AllTheThings WoW Addon) category databases for curated
     wild pet spawn coordinates, weather/location descriptions, and zone pet
     battle levels.
  3. Optional GPL-2.0 TrinityCore TDB world SQL dump (--tdb <path.sql>),
     projecting real world creature spawns onto Retail UiMapIDs using Blizzard's
     UiMapAssignment bounds and official BattlePetSpecies zone lists.

Encoding format in Lua:
  ns.WILD_SPAWNS[uiMapID] = { [speciesID] = "<base36-quads>" }
    Each spawn point is 4 base-36 characters (2 chars for round(x * 10),
    2 chars for round(y * 10)), giving 0.1% map coordinate precision in 4 bytes.
  ns.WILD_SPAWN_NOTES[speciesID] = "<spawn hint / weather note>"
  ns.ZONE_PET_LEVELS[uiMapID] = <number>

Usage:
  python tools/build_spawn_data.py
  python tools/build_spawn_data.py --tdb path/to/TDB_full_world.sql
"""

from __future__ import annotations

import argparse
import csv
import io
import math
import re
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_LUA = ROOT / "addons" / "CritterDeck" / "Data" / "WildSpawnData.lua"

DB2_BASE = "https://wago.tools/db2/"
ATT_BASE = (
    "https://raw.githubusercontent.com/ATTWoWAddon/AllTheThings/master/"
    "db/Standard/Categories/"
)
ATT_FILES = [
    "Zones.lua",
    "WorldEvents.lua",
    "Holidays.lua",
    "ExpansionFeatures.lua",
]
USER_AGENT = "CritterDeck-SpawnBuilder/1.0 (+https://github.com/wandering-wampa/WoW-Addon-Edits)"

BASE36 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
MIN_CLUSTER_DIST = 4.0   # keep pins well-spaced (~30px apart on standard map)
MAX_POINTS_PER_ZONE = 18


def encode_coord_val(val: float) -> str:
    n = max(0, min(1000, int(round(val * 10.0))))
    return BASE36[n // 36] + BASE36[n % 36]


def encode_points(points: list[tuple[float, float]]) -> str:
    return "".join(encode_coord_val(x) + encode_coord_val(y) for x, y in points)


def cluster_points(raw_pts: list[tuple[float, float]]) -> list[tuple[float, float]]:
    valid = [
        (float(x), float(y))
        for x, y in raw_pts
        if 1.0 <= float(x) <= 99.0 and 1.0 <= float(y) <= 99.0
    ]
    if not valid:
        return []
    valid.sort()
    clusters: list[list[float]] = []
    r2 = MIN_CLUSTER_DIST * MIN_CLUSTER_DIST
    for x, y in valid:
        placed = False
        for c in clusters:
            dx = x - (c[0] / c[2])
            dy = y - (c[1] / c[2])
            if dx * dx + dy * dy <= r2:
                c[0] += x
                c[1] += y
                c[2] += 1
                placed = True
                break
        if not placed:
            clusters.append([x, y, 1])

    if len(clusters) > MAX_POINTS_PER_ZONE:
        clusters.sort(key=lambda c: (-c[2], c[0] / c[2], c[1] / c[2]))
        chosen = [clusters[0]]
        remaining = clusters[1:]
        while len(chosen) < MAX_POINTS_PER_ZONE and remaining:
            best_idx = 0
            best_score = -1.0
            for idx, cand in enumerate(remaining):
                cx, cy = cand[0] / cand[2], cand[1] / cand[2]
                min_d = min(
                    math.hypot(cx - ch[0] / ch[2], cy - ch[1] / ch[2])
                    for ch in chosen
                )
                score = min_d * (1.0 + 0.15 * math.log1p(cand[2]))
                if score > best_score:
                    best_score = score
                    best_idx = idx
            chosen.append(remaining.pop(best_idx))
        clusters = chosen

    out = [(round(c[0] / c[2], 1), round(c[1] / c[2], 1)) for c in clusters]
    out.sort()
    return out


def fetch_text(url: str, timeout: int = 45) -> str:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read().decode("utf-8", "replace")


def fetch_db2_csv(table: str) -> list[dict[str, str]]:
    return list(csv.DictReader(io.StringIO(fetch_text(f"{DB2_BASE}{table}/csv"))))


def load_wild_species() -> dict[int, tuple[int, set[str]]]:
    """Return {speciesID: (creatureID, allowed_zone_names_lower)}."""
    wild: dict[int, tuple[int, set[str]]] = {}
    for row in fetch_db2_csv("BattlePetSpecies"):
        sid = int(row["ID"])
        cid = int(row.get("CreatureID") or 0)
        src_enum = row.get("SourceTypeEnum", "")
        src_text = row.get("SourceText_lang", "") or ""
        flags = int(row.get("Flags") or 0)
        if src_enum == "4" or "Pet Battle" in src_text or (flags & 8):
            clean = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", src_text).replace("|n", "\n")
            zones: set[str] = set()
            for line in clean.splitlines():
                m = re.search(r"(?:Pet Battle|Zone):\s*(.+)", line, re.I)
                if m:
                    for part in m.group(1).split(","):
                        z = part.strip().lower()
                        if z:
                            zones.add(z)
            wild[sid] = (cid, zones)
    return wild


def clean_note(raw: str) -> str:
    s = raw.replace('\\"', '"').replace("\\n", " ").replace("\n", " ")
    s = re.sub(r"\|c[0-9a-fA-F]{8}", "", s)
    s = s.replace("|r", "")
    s = re.sub(r"\s+", " ", s).strip()
    if len(s) > 180:
        s = s[:177].rstrip() + "..."
    return s


def lua_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"')


def extract_from_att(
    src: str,
    valid_species: set[int],
    spawns: dict[int, dict[int, list[tuple[float, float]]]],
    notes: dict[int, str],
    zone_levels: dict[int, int],
) -> None:
    for zm in re.finditer(r"\bm\((\d+),\{([^{}]{0,600})", src):
        mid = int(zm.group(1))
        lm = re.search(r"petBattleLvl=(\d+)", zm.group(2))
        if lm and mid not in zone_levels:
            zone_levels[mid] = int(lm.group(1))

    for m in re.finditer(r"\bp\((\d+),\{", src):
        sid = int(m.group(1))
        if sid not in valid_species:
            continue
        i = m.end() - 1
        depth = 0
        in_str = False
        esc = False
        end = i
        while end < len(src):
            ch = src[end]
            if in_str:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == '"':
                    in_str = False
            else:
                if ch == '"':
                    in_str = True
                elif ch == "{":
                    depth += 1
                elif ch == "}":
                    depth -= 1
                    if depth == 0:
                        break
            end += 1
        body = src[i : end + 1]
        g_idx = body.find(",g={")
        head = body[:g_idx] if g_idx != -1 else body

        cm = re.search(r"coords=\{", head)
        if cm:
            ci = cm.end() - 1
            d2 = 0
            ce = ci
            while ce < len(head):
                if head[ce] == "{":
                    d2 += 1
                elif head[ce] == "}":
                    d2 -= 1
                    if d2 == 0:
                        break
                ce += 1
            cblock = head[ci : ce + 1]
            for mm in re.finditer(r"\[(\d+)\]=\{((?:\{[0-9.,]+\},?)+)\}", cblock):
                mid = int(mm.group(1))
                pts = [
                    (float(x), float(y))
                    for x, y in re.findall(r"\{([0-9.]+),([0-9.]+)\}", mm.group(2))
                ]
                if pts:
                    spawns.setdefault(mid, {}).setdefault(sid, []).extend(pts)

        dm = re.search(r'description="((?:[^"\\]|\\.)*)"', head)
        if dm and sid not in notes:
            cleaned = clean_note(dm.group(1))
            if cleaned:
                notes[sid] = cleaned


def extract_from_tdb(
    sql_path: Path,
    wild_species: dict[int, tuple[int, set[str]]],
    spawns: dict[int, dict[int, list[tuple[float, float]]]],
) -> int:
    """Project GPL-2.0 TrinityCore TDB world creature spawns to Retail UiMapIDs."""
    uimap_rows = fetch_db2_csv("UiMap")
    assign_rows = fetch_db2_csv("UiMapAssignment")
    uimap_name = {int(r["ID"]): (r.get("Name_lang") or "").strip() for r in uimap_rows}
    uimap_type = {int(r["ID"]): int(r.get("Type") or 0) for r in uimap_rows}

    world_map_to_uimaps: dict[int, dict[int, tuple[int, str, float, float, float, float, int]]] = {}
    for r in assign_rows:
        uid = int(r["UiMapID"])
        if uimap_type.get(uid) not in (3, 4, 6):
            continue
        mid = int(r["MapID"])
        x0, x1 = float(r["Region_0"]), float(r["Region_3"])
        y0, y1 = float(r["Region_1"]), float(r["Region_4"])
        if x1 <= x0 or y1 <= y0:
            continue
        order = int(r.get("OrderIndex") or 0)
        bucket = world_map_to_uimaps.setdefault(mid, {})
        if uid not in bucket or order < bucket[uid][6]:
            bucket[uid] = (uid, uimap_name.get(uid, ""), x0, x1, y0, y1, order)

    cid_to_sids: dict[int, list[int]] = {}
    for sid, (cid, _) in wild_species.items():
        if cid > 0:
            cid_to_sids.setdefault(cid, []).append(sid)

    ct_cols: list[str] = []
    c_cols: list[str] = []
    with sql_path.open("r", encoding="utf-8", errors="replace") as f:
        in_ct = in_c = False
        for line in f:
            if line.startswith("CREATE TABLE `creature_template` ("):
                in_ct = True
                continue
            if in_ct:
                if line.startswith(")"):
                    in_ct = False
                    if c_cols:
                        break
                else:
                    m = re.match(r"\s*`([^`]+)`", line)
                    if m:
                        ct_cols.append(m.group(1))
            elif line.startswith("CREATE TABLE `creature` ("):
                in_c = True
                continue
            elif in_c:
                if line.startswith(")"):
                    in_c = False
                    if ct_cols:
                        break
                else:
                    m = re.match(r"\s*`([^`]+)`", line)
                    if m:
                        c_cols.append(m.group(1))

    name_idx = ct_cols.index("name")
    type_idx = ct_cols.index("type")
    cid_name: dict[int, str] = {}
    name_to_cids: dict[str, set[int]] = {}

    with sql_path.open("r", encoding="utf-8", errors="replace") as f:
        for line in f:
            if not line.startswith("INSERT INTO `creature_template` VALUES "):
                continue
            s = line[len("INSERT INTO `creature_template` VALUES ") :]
            i, n = 0, len(s)
            while i < n:
                if s[i] != "(":
                    i += 1
                    continue
                i += 1
                fields: list[str] = []
                while i < n and len(fields) <= max(name_idx, type_idx):
                    if s[i] == "'":
                        i += 1
                        buf: list[str] = []
                        while i < n:
                            ch = s[i]
                            if ch == "\\" and i + 1 < n:
                                buf.append(s[i + 1])
                                i += 2
                            elif ch == "'":
                                i += 1
                                break
                            else:
                                buf.append(ch)
                                i += 1
                        fields.append("".join(buf))
                        if i < n and s[i] == ",":
                            i += 1
                    else:
                        j = i
                        while j < n and s[j] not in ",)":
                            j += 1
                        fields.append(s[i:j])
                        i = j + (1 if j < n and s[j] == "," else 0)
                in_q = False
                while i < n:
                    ch = s[i]
                    if in_q:
                        if ch == "\\":
                            i += 2
                            continue
                        if ch == "'":
                            in_q = False
                    else:
                        if ch == "'":
                            in_q = True
                        elif ch == ")":
                            i += 1
                            break
                    i += 1
                if len(fields) > type_idx:
                    try:
                        ent = int(fields[0])
                        nm = fields[name_idx]
                        tp = int(fields[type_idx])
                    except Exception:
                        continue
                    if ent in cid_to_sids:
                        cid_name[ent] = nm
                    if tp in (8, 14) or ent in cid_to_sids:
                        name_to_cids.setdefault(nm.lower(), set()).add(ent)

    expanded: dict[int, set[int]] = {}
    for sid, (cid, _) in wild_species.items():
        if cid > 0:
            expanded.setdefault(cid, set()).add(sid)
            nm = cid_name.get(cid)
            if nm:
                for alt in name_to_cids.get(nm.lower(), ()):
                    expanded.setdefault(alt, set()).add(sid)

    id_idx = c_cols.index("id")
    map_idx = c_cols.index("map")
    px_idx = c_cols.index("position_x")
    py_idx = c_cols.index("position_y")
    added_pairs: set[tuple[int, int]] = set()

    with sql_path.open("r", encoding="utf-8", errors="replace") as f:
        for line in f:
            if not line.startswith("INSERT INTO `creature` VALUES "):
                continue
            body = line[len("INSERT INTO `creature` VALUES ") :].strip()
            if body.startswith("("):
                body = body[1:]
            if body.endswith(");"):
                body = body[:-2]
            for tup in body.split("),("):
                parts = tup.split(",")
                try:
                    cid = int(parts[id_idx])
                except Exception:
                    continue
                sids = expanded.get(cid)
                if not sids:
                    continue
                wmap = int(parts[map_idx])
                boxes = world_map_to_uimaps.get(wmap)
                if not boxes:
                    continue
                px, py = float(parts[px_idx]), float(parts[py_idx])
                for uid, zname, x0, x1, y0, y1, _ in boxes.values():
                    if x0 <= px <= x1 and y0 <= py <= y1:
                        nx = ((y1 - py) / (y1 - y0)) * 100.0
                        ny = ((x1 - px) / (x1 - x0)) * 100.0
                        zl = zname.lower()
                        for sid in sids:
                            orig_cid, allowed = wild_species[sid]
                            if cid == orig_cid or (allowed and zl in allowed):
                                spawns.setdefault(uid, {}).setdefault(sid, []).append((nx, ny))
                                added_pairs.add((uid, sid))
    return len(added_pairs)


def main() -> int:
    parser = argparse.ArgumentParser(description="Build CritterDeck WildSpawnData.lua")
    parser.add_argument("--tdb", type=Path, default=None, help="Optional path to GPL-2.0 TrinityCore TDB world SQL dump")
    args = parser.parse_args()

    print("1/4 Loading capturable wild pet species from BattlePetSpecies.db2...")
    wild_species = load_wild_species()
    print(f"    Found {len(wild_species)} capturable/wild species.")

    spawns: dict[int, dict[int, list[tuple[float, float]]]] = {}
    notes: dict[int, str] = {}
    zone_levels: dict[int, int] = {}

    print("2/4 Extracting curated wild pet coords, notes, and zone levels from MIT AllTheThings...")
    valid_set = set(wild_species.keys())
    for fname in ATT_FILES:
        src = fetch_text(ATT_BASE + fname)
        extract_from_att(src, valid_set, spawns, notes, zone_levels)
        print(f"    Parsed {fname} ({len(src) / 1024:.0f} KB)")

    used_tdb = False
    if args.tdb and args.tdb.exists():
        print(f"3/4 Projecting GPL-2.0 TrinityCore TDB spawns from {args.tdb.name}...")
        tdb_pairs = extract_from_tdb(args.tdb, wild_species, spawns)
        used_tdb = True
        print(f"    Projected {tdb_pairs} (map, species) entries from TDB.")
    else:
        print("3/4 Skipping TrinityCore TDB projection (pass --tdb <world.sql> to include).")

    print("4/4 Clustering spawn pockets and writing WildSpawnData.lua...")
    total_maps = 0
    total_pairs = 0
    total_points = 0
    covered_species: set[int] = set()

    lines: list[str] = [
        "-- Auto-generated by tools/build_spawn_data.py — do not hand-edit.",
        "-- Wild battle pet spawn coordinates, weather/location notes, and zone levels.",
        "-- Sources:",
        "--   * Blizzard BattlePetSpecies, UiMap & UiMapAssignment DB2s (via wago.tools)",
        "--   * AllTheThings (MIT License, Copyright (c) 2026 AllTheThings WoW Addon)",
    ]
    if used_tdb:
        lines.append("--   * TrinityCore TDB (GNU GPL v2, https://github.com/TrinityCore/TrinityCore)")
    lines.extend([
        "-- Encoding: 4 base-36 chars per (x, y) point (round(val * 10), 0.1% precision).",
        "local _, ns = ...",
        "",
        "ns.WILD_SPAWNS = {",
    ])

    for mid in sorted(spawns.keys()):
        sp_entries = []
        for sid in sorted(spawns[mid].keys()):
            pts = cluster_points(spawns[mid][sid])
            if not pts:
                continue
            sp_entries.append(f'[{sid}]="{encode_points(pts)}"')
            total_pairs += 1
            total_points += len(pts)
            covered_species.add(sid)
        if sp_entries:
            total_maps += 1
            lines.append(f"  [{mid}]={{" + ",".join(sp_entries) + "},")

    lines.append("}")
    lines.append("")
    lines.append("ns.WILD_SPAWN_NOTES = {")
    for sid in sorted(notes.keys()):
        lines.append(f'  [{sid}]="{lua_escape(notes[sid])}",')
    lines.append("}")
    lines.append("")
    lines.append("ns.ZONE_PET_LEVELS = {")
    lvl_chunks = [f"[{mid}]={zone_levels[mid]}" for mid in sorted(zone_levels.keys())]
    for i in range(0, len(lvl_chunks), 12):
        lines.append("  " + ",".join(lvl_chunks[i : i + 12]) + ",")
    lines.append("}")
    lines.append("")
    lines.append(f"ns.WILD_SPAWN_MAP_COUNT = {total_maps}")
    lines.append(f"ns.WILD_SPAWN_SPECIES_COUNT = {len(covered_species)}")
    lines.append("")

    OUT_LUA.parent.mkdir(parents=True, exist_ok=True)
    content = "\n".join(lines)
    OUT_LUA.write_text(content, encoding="utf-8")

    print(
        f"DONE: {OUT_LUA.relative_to(ROOT)} — "
        f"{total_maps} maps, {len(covered_species)} species with coords, "
        f"{len(notes)} species with spawn notes, {len(zone_levels)} zone pet levels, "
        f"{total_points} clustered pins, {len(content) / 1024:.1f} KB."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
