#!/usr/bin/env python3
"""
CritterDeck Wild Pet Spawn & Zone Metadata Builder.

Generates addons/CritterDeck/Data/WildSpawnData.lua from two clean,
reproducible sources:
  1. Official Blizzard BattlePetSpecies.db2 (via https://wago.tools/db2/)
     to identify all capturable wild battle pet species.
  2. MIT-licensed AllTheThings (https://github.com/ATTWoWAddon/AllTheThings,
     Copyright (c) 2026 AllTheThings WoW Addon) category databases for curated
     wild pet spawn coordinates, spawn location/weather descriptions, and zone
     pet battle levels.

Encoding format in Lua:
  ns.WILD_SPAWNS[uiMapID] = { [speciesID] = "<base36-quads>" }
    Each spawn point is 4 base-36 characters (2 chars for round(x * 10),
    2 chars for round(y * 10)), giving 0.1% map coordinate precision in 4 bytes.
  ns.WILD_SPAWN_NOTES[speciesID] = "<spawn hint / weather note>"
  ns.ZONE_PET_LEVELS[uiMapID] = <number>

Usage:
  python tools/build_spawn_data.py
"""

from __future__ import annotations

import csv
import io
import math
import re
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_LUA = ROOT / "addons" / "CritterDeck" / "Data" / "WildSpawnData.lua"

DB2_SPECIES_URL = "https://wago.tools/db2/BattlePetSpecies/csv"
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
MIN_CLUSTER_DIST = 2.5
MAX_POINTS_PER_ZONE = 24


def encode_coord_val(val: float) -> str:
    n = max(0, min(1000, int(round(val * 10.0))))
    return BASE36[n // 36] + BASE36[n % 36]


def encode_points(points: list[tuple[float, float]]) -> str:
    return "".join(encode_coord_val(x) + encode_coord_val(y) for x, y in points)


def cluster_points(raw_pts: list[tuple[float, float]]) -> list[tuple[float, float]]:
    valid = [
        (float(x), float(y))
        for x, y in raw_pts
        if 0.0 <= float(x) <= 100.0 and 0.0 <= float(y) <= 100.0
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


def load_wild_species() -> set[int]:
    raw = fetch_text(DB2_SPECIES_URL)
    wild: set[int] = set()
    for row in csv.DictReader(io.StringIO(raw)):
        sid = int(row["ID"])
        src_enum = row.get("SourceTypeEnum", "")
        src_text = row.get("SourceText_lang", "") or ""
        flags = int(row.get("Flags") or 0)
        if src_enum == "4" or "Pet Battle" in src_text or (flags & 8):
            wild.add(sid)
    return wild


def clean_note(raw: str) -> str:
    # Unescape Lua string escapes and strip WoW color tags for crisp tooltip display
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
    # 1. Zone petBattleLvl from m(<mapID>, { ... petBattleLvl=<n> ... })
    for zm in re.finditer(r"\bm\((\d+),\{([^{}]{0,600})", src):
        mid = int(zm.group(1))
        lm = re.search(r"petBattleLvl=(\d+)", zm.group(2))
        if lm and mid not in zone_levels:
            zone_levels[mid] = int(lm.group(1))

    # 2. Wild pet entries p(<speciesID>, { ... })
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

        # Coords: coords={ [mapID]={{x,y},...}, ... }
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

        # Curated spawn note / weather condition
        dm = re.search(r'description="((?:[^"\\]|\\.)*)"', head)
        if dm and sid not in notes:
            cleaned = clean_note(dm.group(1))
            if cleaned:
                notes[sid] = cleaned


def main() -> int:
    print("1/3 Loading capturable wild pet species from BattlePetSpecies.db2...")
    wild_species = load_wild_species()
    print(f"    Found {len(wild_species)} capturable/wild species.")

    spawns: dict[int, dict[int, list[tuple[float, float]]]] = {}
    notes: dict[int, str] = {}
    zone_levels: dict[int, int] = {}

    print("2/3 Extracting curated wild pet coords, notes, and zone levels from MIT AllTheThings...")
    for fname in ATT_FILES:
        src = fetch_text(ATT_BASE + fname)
        extract_from_att(src, wild_species, spawns, notes, zone_levels)
        print(f"    Parsed {fname} ({len(src) / 1024:.0f} KB)")

    print("3/3 Clustering points and writing WildSpawnData.lua...")
    total_maps = 0
    total_pairs = 0
    total_points = 0
    covered_species: set[int] = set()

    lines: list[str] = [
        "-- Auto-generated by tools/build_spawn_data.py — do not hand-edit.",
        "-- Curated wild battle pet spawn coordinates, spawn notes, and zone levels.",
        "-- Sources:",
        "--   * Blizzard BattlePetSpecies.db2 (via wago.tools)",
        "--   * AllTheThings (MIT License, Copyright (c) 2026 AllTheThings WoW Addon)",
        "-- Encoding: 4 base-36 chars per (x, y) point (round(val * 10), 0.1% precision).",
        "local _, ns = ...",
        "",
        "ns.WILD_SPAWNS = {",
    ]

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
