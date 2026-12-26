#!/usr/bin/env python3
"""Diff the refreshed test corpus against the previous one for lost data, with forever-db's evidence (stdlib only).

    python3 tools/check_refresh.py --old <corpus-dir> --new <corpus-dir> --fdb <forever-db.zip>

Dumps both corpora through tools/corpus_dump.lua (LuaJIT) and fails if a quest lost a place, a prerequisite link,
its breadcrumb, its completion cutoff, its starting quest, its exclusive group or its XP, or if a book lost spots or
changed its finish NPC or map.
Prerequisites are compared for the corpus character: one available alternative is a required quest, and an any-of
with no available alternatives still prevents eligibility. On a quest that character can take, changes to Horde-only
alternatives are reported without failing. A quest Horde-only in both corpora keeps every alternative.

A lost place is only reported when forever-db puts that giver outside the map the old corpus placed it on (the new
QuestieDB dropped a stand-in spawn), and a required quest that becomes an any-of link is only reported when
forever-db lists it as one. The corpus's `unplaced` records a lost place when every giver spawn of that role is
an area without a spot or a point on the world or a continent map. The giver of the former place must still be among
them. A completion cutoff can replace an exclusive group when every old closure of or by the quest keeps its direction.
A required or any-of link is only reported when the quest gains an opening quest (in the log or completed) that
requires that link itself. A follower that loses its group is only reported when one of its old closers now opens it
beside its old requirement, every other old closer closes each alternative, and the follower closed no quest.
A dropped breadcrumb is only reported when the new corpus's quest at the old breadcrumb target requires this quest.
A dropped required link is only reported when a quest still or newly required requires that link itself.

With forever-db supplied, five further corrections are reported rather than failed, each only with the data that
makes it a correction:
- a quest that lost every place forever-db does not record at all: the new QuestieDB retired its ids;
- a dropped required or any-of link when the new corpus's own links are exactly forever-db's: a link forever-db
  records as a breadcrumb also needs the new corpus to name this quest as that quest's breadcrumb;
- a dropped start when forever-db starts the quest only from an item, so there is no giver's place to keep;
- a dropped completion cutoff when forever-db requires this quest, not as a breadcrumb or an alternative, before the
  cutoff quest: that quest cannot be handed in first, so the cutoff closed nothing;
- a quest that lost every place when its forever-db twin (same title, same end givers) now covers its side: the
  twin shares the same next quest, keeps a start, and its side changed to cover the lost quest's side.

Reports include gains, moved places, changed quest fields, added or removed quests and books, and how many quests
still lack XP after fills. Every regression prints the quest's forever-db evidence. The zip supplied by --fdb or
fetched using tools/fdb_pin.py is verified against FDB_SHA256 before it is read.
"""

import argparse
import hashlib
import io
import json
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

import fdb_pin
import gen_quests

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
CACHE = TOOLS / ".cache"
# tools/questiedb_load.lua builds the corpus as Alliance. QuestieSource.Side encodes Horde-only quests as 2.
HORDE_ONLY = 2


def dump(corpus):
    """The corpus's quests and books as tools/corpus_dump.lua's JSON lines, keyed by id."""
    if shutil.which("luajit") is None:
        raise SystemExit("check_refresh: luajit is not on PATH")
    quests, books = {}, {}
    with tempfile.TemporaryDirectory(prefix="agf-refresh-") as scratch:
        lines = Path(scratch) / "corpus.jsonl"
        subprocess.run(
            ["luajit", str(TOOLS / "corpus_dump.lua"), str(corpus), str(lines)],
            cwd=ROOT,
            check=True,
        )
        for line in lines.read_text(encoding="utf-8").splitlines():
            record = json.loads(line)
            if record["kind"] == "quest":
                quests[record["id"]] = record
            elif record["kind"] == "book":
                books[record["id"]] = record
            else:
                raise ValueError(f"corpus_dump wrote an unknown kind: {record['kind']}")
    return quests, books


def fetch_fdb(path):
    """The pinned forever-db zip's bytes: `path`'s when it exists, otherwise fetched into tools/.cache under the
    sha256 name tools/gen_xpfills.py shares. Checked against the pin's FDB_SHA256 before anything reads it."""
    # Anchored on the checkout root and resolved, so a relative --fdb (the workflow passes
    # tools/.cache/fdb-<sha>.zip) still counts as the cache path and is fetched when absent, instead of failing as
    # a missing file, whatever directory the guard is run from.
    path = (path if path.is_absolute() else ROOT / path).resolve()
    name = f"fdb-{fdb_pin.FDB_SHA256}.zip"
    if path.is_file():
        content = path.read_bytes()
        if path.parent == CACHE and path.name == name:
            try:
                verify_fdb(content, path)
            except ValueError:
                # A changed or corrupted cached zip: redownload once, then hold the pin.
                content = gen_quests.download(fdb_pin.FDB_URL, name, refresh=True, offline=False)
    elif path.parent == CACHE and path.name == name:
        content = gen_quests.download(fdb_pin.FDB_URL, name, offline=False)
        try:
            verify_fdb(content, path)
        except ValueError:
            # A changed or corrupted cached zip: redownload once, then hold the pin.
            content = gen_quests.download(fdb_pin.FDB_URL, name, refresh=True, offline=False)
    else:
        raise SystemExit(f"check_refresh: {path} does not exist")
    verify_fdb(content, path)
    return content


def verify_fdb(content, path):
    """`content`'s sha256, raised against the pin's FDB_SHA256 so the guard never reads another zip."""
    digest = hashlib.sha256(content).hexdigest()
    if digest != fdb_pin.FDB_SHA256:
        raise ValueError(f"check_refresh: {path}: sha256 {digest} does not match the pin's {fdb_pin.FDB_SHA256}")


def member(archive, stem):
    """The archive member holding `stem` under its data/ folder, whatever folder prefix the release packs."""
    found = [name for name in archive.namelist() if name == f"data/{stem}" or name.endswith(f"/data/{stem}")]
    if len(found) != 1:
        raise ValueError(f"check_refresh: expected one data/{stem} member in the release, found {len(found)}")
    return found[0]


def read_fdb(content):
    """The forever-db rows the guard reads, from the zip's bytes after fetch_fdb checked them against the pin."""
    fdb = {"quests": {}, "prereqs": {}, "starts": {}, "ends": {}, "spawns": {}}
    with zipfile.ZipFile(io.BytesIO(content)) as archive:
        with archive.open(member(archive, "quest.jsonl")) as rows:
            for row in rows:
                entry = json.loads(row)
                fdb["quests"][entry["id"]] = entry
        with archive.open(member(archive, "quest_prereq.jsonl")) as rows:
            for row in rows:
                entry = json.loads(row)
                fdb["prereqs"].setdefault(entry["quest"], []).append(entry)
        for stem, key in (("quest_start.jsonl", "starts"), ("quest_end.jsonl", "ends")):
            with archive.open(member(archive, stem)) as rows:
                for row in rows:
                    entry = json.loads(row)
                    fdb[key].setdefault(entry["quest"], []).append((entry["kind"], entry["id"]))
        with archive.open(member(archive, "spawn.jsonl")) as rows:
            for row in rows:
                entry = json.loads(row)
                fdb["spawns"].setdefault((entry["kind"], entry["id"]), []).append(entry)
    return fdb


def evidence(fdb, quest_id):
    """What forever-db says about `quest_id`: its XP and prereqs, and its start and end joined to spawn points, so
    the reader can see which source the refresh should follow."""
    parts = []
    row = fdb["quests"].get(quest_id)
    if row:
        parts.append(f"xp {row.get('xp') or 0}")
    links = fdb["prereqs"].get(quest_id) or ()
    for mode in ("all", "any"):
        members = sorted(link["pre"] for link in links if link.get("mode") == mode and not link.get("breadcrumb"))
        if members:
            parts.append(f"{mode}: " + ", ".join(str(value) for value in members))
    for link in links:
        if link.get("breadcrumb"):
            parts.append(f"breadcrumb of: {link['pre']}")
        elif link.get("mode") not in ("all", "any"):
            parts.append(f"{link['mode']}: {link['pre']}")
    for label, places in (("start", fdb["starts"].get(quest_id) or ()), ("end", fdb["ends"].get(quest_id) or ())):
        for kind, place_id in places:
            points = fdb["spawns"].get((kind, place_id)) or ()
            if points:
                maps = sorted({point["map"] for point in points})
                joined = ",".join(str(value) for value in maps)
                coords = f"{points[0]['x']}, {points[0]['y']}"
                parts.append(f"{label} {kind} {place_id}: map {joined} at {coords} ({len(points)} spawns)")
            else:
                parts.append(f"{label} {kind} {place_id}: no spawn points in forever-db")
    return "; ".join(parts) or "no forever-db record"


MAP_ROW = re.compile(
    r"\[(\d+)\] = \{ name = \"[^\"]*\", continent = (\d+), "
    r"cx = (-?[\d.]+), cy = (-?[\d.]+), sx = ([\d.]+), sy = ([\d.]+) \}"
)


def read_geometry_maps(path=ROOT / "Data" / "Geometry.lua"):
    """Each map's world rectangle from Data/Geometry.lua: {map id: (continent, cx, cy, sx, sy)}."""
    return {
        int(row[0]): (int(row[1]), *(float(value) for value in row[2:]))
        for row in MAP_ROW.findall(path.read_text(encoding="utf-8"))
    }


def fdb_any_of(fdb, quest_id, link):
    """Whether forever-db lists `link` among `quest_id`'s any-of prerequisites: the evidence that a required quest
    the new QuestieDB made one of several alternatives is the database's own reading."""
    return bool(fdb) and any(
        entry.get("pre") == link and entry.get("mode") == "any" and not entry.get("breadcrumb")
        for entry in fdb["prereqs"].get(quest_id) or ()
    )


def follows_fdb(fdb, quest_id, link, now, new_quests):
    """Whether forever-db's own links for `quest_id` are the new corpus's links exactly, so a dropped link is the
    correction: the raw `pre` and `preAny` sets equal forever-db's non-breadcrumb all and any sets. A link forever-db
    records as a breadcrumb of the quest also needs the new corpus to carry the reverse breadcrumb, or the loss stays
    a regression."""
    links = (fdb.get("prereqs") or {}).get(quest_id) or ()
    if not links:
        return False
    all_of = {row["pre"] for row in links if row.get("mode") == "all" and not row.get("breadcrumb")}
    any_of = {row["pre"] for row in links if row.get("mode") == "any" and not row.get("breadcrumb")}
    if set(now.get("pre") or ()) != all_of or set(now.get("preAny") or ()) != any_of:
        return False
    if any(row.get("breadcrumb") and row.get("pre") == link for row in links):
        return (new_quests.get(link) or {}).get("breadcrumb") == quest_id
    return True


def item_start(fdb, quest_id):
    """Whether forever-db starts the quest only from an item, so a dropped start has no giver's place to keep."""
    starts = (fdb.get("starts") or {}).get(quest_id) or ()
    return bool(starts) and all(kind == "item" for kind, _ in starts)


def required_by(links, link, quests, horde_quest):
    """The first quest in `links` that requires `link` in the new corpus, or None."""
    for quest_id in sorted(links):
        if link in prerequisites(quests.get(quest_id, {}), quests, horde_quest)[0]:
            return quest_id
    return None


def fdb_requires_first(fdb, quest_id, cutoff):
    """Whether forever-db requires `quest_id` before `cutoff`, so handing in `cutoff` never closed `quest_id`. An
    any-of link or a breadcrumb leaves another way to `cutoff`, so neither counts."""
    return bool(fdb) and any(
        entry.get("pre") == quest_id and entry.get("mode") == "all" and not entry.get("breadcrumb")
        for entry in (fdb.get("prereqs") or {}).get(cutoff) or ()
    )


def covers_side(side, target):
    """Whether a quest of `side` is open to a player of `target`'s side: side 3 is both sides, side s covers s."""
    return side in (3, target)


def faction_twins(fdb, quest_id, other_id):
    """Whether forever-db records the two quests as one quest per side: the same title and the same end givers."""
    quests, ends = fdb.get("quests") or {}, fdb.get("ends") or {}
    one, two = quests.get(quest_id), quests.get(other_id)
    return (
        bool(one and two and ends.get(quest_id))
        and one.get("title") == two.get("title")
        and set(ends[quest_id]) == set(ends.get(other_id) or ())
    )


def folded_into(fdb, quest_id, was, old_quests, new_quests):
    """The quest that now covers the lost quest's side, or None: forever-db's twin of it (`faction_twins`) with the
    same non-nil `next` in the new corpus, a start, and a side change that newly covers the lost quest's side."""
    next_id, side = was.get("next"), was.get("side")
    if next_id is None:
        return None
    for other_id, other in sorted(new_quests.items()):
        if other_id == quest_id or other.get("next") != next_id or "start" not in other:
            continue
        if not faction_twins(fdb, quest_id, other_id):
            continue
        before, after = (old_quests.get(other_id) or {}).get("side"), other.get("side")
        if before == after or not covers_side(after, side) or covers_side(before, side):
            continue
        return other_id
    return None


def left_place(fdb, maps, quest_id, role, old_place):
    """Where forever-db puts the quest's `role` ("start" or "end") givers when none of them stands on the map the old
    corpus placed it on, or None. The old place was then a stand-in the new QuestieDB no longer repeats, so the loss
    is the correction and not a regression; a giver whose spawn forever-db lacks, or one inside the old map, says
    nothing and the loss stays a regression."""
    old = maps.get(old_place["map"])
    spawns = [
        point
        for kind, place_id in fdb[f"{role}s"].get(quest_id) or ()
        for point in fdb["spawns"].get((kind, place_id)) or ()
    ]
    if not old or not spawns:
        return None
    continent, cx, cy, sx, sy = old
    for point in spawns:
        if point["map"] == continent and abs(point["x"] - cx) <= sx / 2 and abs(point["y"] - cy) <= sy / 2:
            return None
    first = spawns[0]
    return f"map {first['map']} at {first['x']}, {first['y']}"


def coverage(quests):
    """What the composed corpus still leaves without an XP. The corpus composes Data/XPFills.lua, so a quest
    forever-db answers and the provider does not is already filled; what remains is the quests with no XP at
    all and the ones whose provider row gives 0, which the fill contract never overrides."""
    missing = [quest_id for quest_id, quest in sorted(quests.items()) if quest.get("xp") is None]
    zero = [quest_id for quest_id, quest in sorted(quests.items()) if quest.get("xp") == 0]
    zero_line = ""
    if zero:
        ids = ", ".join(str(value) for value in zero)
        zero_line = f"; the provider gives 0 for {len(zero)} ({ids}), which a fill never overrides"
    return f"the composed corpus leaves {len(missing)} quests without an XP{zero_line}"


def prerequisites(quest, quests, horde_quest):
    """Required quests, alternatives, and Horde-only alternatives for the Alliance corpus. A `horde_quest`'s own
    players complete every alternative."""
    required = set(quest.get("pre") or ())
    links = set(quest.get("preAny") or ())
    horde_only = set()
    if not horde_quest:
        horde_only = {link for link in links if quests.get(link, {}).get("side") == HORDE_ONLY}
    # None means there is no any-of requirement. An empty set means there is one, but it cannot be met.
    alternatives = links - horde_only if links else None
    if alternatives and len(alternatives) == 1:
        required.update(alternatives)
        alternatives = None
    return required, alternatives, horde_only


def unplaced_text(entry):
    """Describe the placeholder areas and world-map points recorded for a role in the new corpus."""
    clauses = []
    for kind, location in (("noSpot", "inside"), ("worldMap", "on the world map in")):
        areas = (entry or {}).get(kind)
        if areas:
            named = ", ".join(str(area) for area in areas)
            clause = f"{location} {'areas' if len(areas) > 1 else 'area'} {named}"
            clauses.append(clause + (", with no spot" if kind == "noSpot" else ""))
    return " or ".join(clauses)


def group_replaced(quest_id, group, old_quests, new_quests):
    """Each directed closure of or by this quest must still connect the same two quests."""
    edges = {
        (closed, closer)
        for closed, quest in old_quests.items()
        if quest.get("group") == group
        for closer in quest.get("closedBy") or ()
        if quest_id in (closed, closer)
    }
    return bool(edges) and all(
        closer in new_quests and new_quests.get(closed, {}).get("availableUntilCompleted") == closer
        for closed, closer in edges
    )


def opened_by_a_closer(quest_id, was, now, old_quests, new_quests):
    """A follower of one quest inherits that quest's closers. Once one of them opens it too, its group is gone: each
    old closer is a new alternative or closes every one, and the quest closed nobody itself."""
    closers = set(was.get("closedBy") or ())
    alternatives = set(now.get("preAny") or ())
    return (
        bool(closers & alternatives)
        and bool(alternatives.intersection(was.get("pre") or ()))
        and all(
            closer in alternatives
            or all(closer in (new_quests.get(link, {}).get("closedBy") or ()) for link in alternatives)
            for closer in closers
        )
        and not any(quest_id in (quest.get("closedBy") or ()) for quest in old_quests.values())
    )


def compare(old_quests, old_books, new_quests, new_books, fdb=None, maps=None):
    """The refresh's regressions, which fail it, and its other changes, which are only reported: a regression is a
    (quest id, line) pair, so its forever-db evidence can be printed once per quest. With `fdb` and `maps`, a lost
    place forever-db puts outside the old place's map is a report. With `fdb`, a retired quest, a dropped link the new
    corpus matches forever-db on, an item-only start, a completion cutoff forever-db requires this quest before and a
    line folded into a both-sides quest are reports too. A place whose former giver still appears in the role with
    only placeholder areas or world-map points is also a report."""
    regressions, reports = [], []

    def regression(quest_id, label, text):
        regressions.append((quest_id, f"{label}: {text}"))

    def report(label, text):
        reports.append(f"{label}: {text}")

    for quest_id in sorted(set(old_quests) & set(new_quests)):
        was, now = old_quests[quest_id], new_quests[quest_id]
        label = f'quest {quest_id} "{now.get("title")}"'
        lost = [place for place in ("start", "finish") if place in was and place not in now]
        # Each lost place that a source explains, with the report text to print for it.
        excused = {}
        for place in lost:
            givers = (now.get("unplaced") or {}).get(place, {})
            location = unplaced_text(givers.get(was[place].get("giver")))
            if location:
                excused[place] = f": QuestieDB now names its giver only {location}"
                continue
            where = (
                fdb and maps and left_place(fdb, maps, quest_id, "end" if place == "finish" else "start", was[place])
            )
            if where:
                excused[place] = f" on map {was[place]['map']}: forever-db has the giver on {where}"
        if fdb and "start" in lost and "start" not in excused and item_start(fdb, quest_id):
            excused["start"] = ": forever-db starts it from an item"
        every_place_gone = ("start" in was or "finish" in was) and not ("start" in now or "finish" in now)
        folded = fdb and every_place_gone and folded_into(fdb, quest_id, was, old_quests, new_quests)
        if every_place_gone and not excused:
            if fdb and quest_id not in (fdb.get("quests") or {}):
                report(label, "lost every place: forever-db has no such quest")
            elif folded:
                title = new_quests[folded].get("title")
                report(label, f'lost every place: quest {folded} "{title}" now starts it for both sides')
            else:
                regression(quest_id, label, "lost every place it had (start and finish are both gone)")
        else:
            for place in ("start", "finish"):
                if place in excused:
                    report(label, f"lost its {place}{excused[place]}")
                elif place in was and place not in now:
                    regression(quest_id, label, f"dropped its {place}")
                elif place in now and place not in was:
                    report(label, f"gained a {place}")
                elif place in was and place in now and was[place]["map"] != now[place]["map"]:
                    report(label, f"moved its {place} from map {was[place]['map']} to map {now[place]['map']}")
        # One rule for both sides of the comparison, so a quest changing its own faction loses nothing by it.
        horde_quest = was.get("side") == now.get("side") == HORDE_ONLY
        had_pre, had_any, had_horde = prerequisites(was, old_quests, horde_quest)
        has_pre, has_any, has_horde = prerequisites(now, new_quests, horde_quest)
        # An any-of nobody could meet may give way to a new required quest, never to nothing.
        if had_any == set() and has_any is None and not has_pre - had_pre:
            regression(quest_id, label, "dropped its unsatisfiable preAny requirement")
        has_any_links = has_any or set()
        for field, had, has in (("pre", had_pre, has_pre), ("preAny", had_any or set(), has_any or set())):
            for link in sorted(had - has):
                opener = now.get("availableStartingWith")
                replacement = required_by(has_pre, link, new_quests, horde_quest) if field == "pre" else None
                if opener and link in prerequisites(new_quests.get(opener, {}), new_quests, horde_quest)[0]:
                    report(label, f"dropped {field} {link}: quest {opener}, which now opens it, requires it")
                elif field == "pre" and link in has_any_links and fdb_any_of(fdb, quest_id, link):
                    report(label, f"moved pre {link} into preAny")
                elif replacement is not None:
                    report(label, f"dropped pre {link}: quest {replacement}, which it now requires, requires it")
                elif fdb and follows_fdb(fdb, quest_id, link, now, new_quests):
                    report(label, f"dropped {field} {link}: the new links are forever-db's own")
                else:
                    regression(quest_id, label, f"dropped {field} {link}")
            for link in sorted(has - had):
                report(label, f"gained {field} {link}")
        for link in sorted(had_horde.difference(now.get("preAny") or ())):
            report(label, f"dropped preAny {link} (Horde-only for the Alliance corpus)")
        for link in sorted(has_horde.difference(was.get("preAny") or ())):
            report(label, f"gained preAny {link} (Horde-only for the Alliance corpus)")
        names = {"availableUntilCompleted": "completion cutoff", "availableStartingWith": "starting quest"}
        for field in ("breadcrumb", "group", "availableUntilCompleted", "availableStartingWith"):
            had, has = was.get(field), now.get(field)
            name = names.get(field, field)
            if field == "group" and had and not has and group_replaced(quest_id, had, old_quests, new_quests):
                report(label, f"replaced its group ({had}) with completion cutoffs")
            elif (
                field == "group" and had and not has and opened_by_a_closer(quest_id, was, now, old_quests, new_quests)
            ):
                report(label, f"dropped its group ({had}): one of its closers now opens it")
            elif field == "breadcrumb" and had and not has and required_by([had], quest_id, new_quests, horde_quest):
                report(label, f"dropped its breadcrumb ({had}): quest {had} now requires it")
            elif field == "availableUntilCompleted" and had and not has and fdb_requires_first(fdb, quest_id, had):
                report(label, f"dropped its completion cutoff ({had}): forever-db requires this quest before it")
            elif had and not has:
                regression(quest_id, label, f"dropped its {name} ({had})")
            elif has and not had:
                report(label, f"gained a {name} ({has})")
            elif had != has:
                report(label, f"changed its {name} from {had} to {has}")
        had_xp, has_xp = was.get("xp") or 0, now.get("xp") or 0
        if had_xp > 0 and has_xp == 0:
            regression(quest_id, label, f"dropped its XP ({had_xp} -> {has_xp})")
        elif has_xp > 0 and had_xp == 0:
            report(label, f"gained XP ({has_xp})")
        elif had_xp != has_xp:
            report(label, f"changed its XP from {had_xp} to {has_xp}")
        for field in ("level", "side"):
            if was.get(field) != now.get(field):
                report(label, f"changed its {field} from {was.get(field)} to {now.get(field)}")
        if was.get("title") != now.get("title"):
            report(label, f'was renamed from "{was.get("title")}" to "{now.get("title")}"')
    for quest_id in sorted(set(new_quests) - set(old_quests)):
        report(f'quest {quest_id} "{new_quests[quest_id].get("title")}"', "is new")
    for quest_id in sorted(set(old_quests) - set(new_quests)):
        report(f'quest {quest_id} "{old_quests[quest_id].get("title")}"', "is gone")
    for book_id in sorted(set(old_books) & set(new_books)):
        was, now = old_books[book_id], new_books[book_id]
        label = f"book {book_id}"
        had_spots, has_spots = was.get("spots") or (), now.get("spots") or ()
        if len(had_spots) > len(has_spots):
            regression(book_id, label, f"lost spots ({len(had_spots)} -> {len(has_spots)})")
        elif [spot["map"] for spot in had_spots] != [spot["map"] for spot in has_spots]:
            had_maps = ",".join(str(spot["map"]) for spot in had_spots)
            has_maps = ",".join(str(spot["map"]) for spot in has_spots)
            report(label, f"moved its spots (maps {had_maps} -> {has_maps})")
        had_finish, has_finish = was.get("finish"), now.get("finish")
        if has_finish and not had_finish:
            report(label, "gained a finish")
        elif had_finish and (
            not has_finish
            or has_finish.get("npc") != had_finish.get("npc")
            or has_finish.get("map") != had_finish.get("map")
        ):
            moved = f"npc {has_finish.get('npc')} on map {has_finish.get('map')}" if has_finish else "nowhere"
            regression(
                book_id,
                label,
                f"moved its finish from npc {had_finish.get('npc')} on map {had_finish.get('map')} to {moved}",
            )
    for book_id in sorted(set(new_books) - set(old_books)):
        report(f"book {book_id}", "is new")
    for book_id in sorted(set(old_books) - set(new_books)):
        report(f"book {book_id}", "is gone")
    return regressions, reports


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--old", type=Path, required=True, help="the corpus as the previous pins built it")
    parser.add_argument("--new", type=Path, required=True, help="the corpus as the refreshed pins built it")
    parser.add_argument(
        "--fdb",
        type=Path,
        default=CACHE / f"fdb-{fdb_pin.FDB_SHA256}.zip",
        help="the forever-db release zip, fetched into tools/.cache here when it is absent",
    )
    options = parser.parse_args()
    fdb = read_fdb(fetch_fdb(options.fdb))
    old_quests, old_books = dump(options.old.resolve())
    new_quests, new_books = dump(options.new.resolve())
    regressions, reports = compare(old_quests, old_books, new_quests, new_books, fdb, read_geometry_maps())
    fills = coverage(new_quests)
    if not regressions and not reports:
        print(f"no catalogue changes ({len(new_quests)} quests, {len(new_books)} books)")
        print(fills)
        return 0
    if regressions:
        print(f"REGRESSIONS ({len(regressions)}):")
        shown = set()
        for quest_id, line in regressions:
            print(f"  {line}")
            if quest_id not in shown:
                shown.add(quest_id)
                print(f"    forever-db: {evidence(fdb, quest_id)}")
    if reports:
        print(f"REPORTED ({len(reports)}):")
        for line in reports:
            print(f"  {line}")
    print(fills)
    return 1 if regressions else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(f"check_refresh: {error}")
