#!/usr/bin/env python3
"""Unit tests for tools/check_refresh.py's regression classes: compare() classifies a corpus diff, and a
regression fails the refresh where a report does not. Stdlib only; run with the repo's Python test runner."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import check_refresh
import fdb_pin

ROOT = check_refresh.ROOT


def quest(**fields):
    row = {"id": 6, "title": "Bounty on Garrick Padfoot"}
    row.update(fields)
    return row


PLACE = {"giver": "npc:100", "map": 1429, "x": 0.4817, "y": 0.4294, "z": 83}


class CompareTest(unittest.TestCase):
    def compare(self, old, new, old_books=None, new_books=None, fdb=None, maps=None):
        old = {k: quest(**v) for k, v in old.items()}
        new = {k: quest(**v) for k, v in new.items()}
        return check_refresh.compare(old, old_books or {}, new, new_books or {}, fdb, maps)

    def test_both_places_lost_is_a_regression(self):
        regressions, _ = self.compare(
            {6: {"start": PLACE, "finish": PLACE}},
            {6: {}},
        )
        self.assertEqual(len(regressions), 1)
        self.assertIn("lost every place it had", regressions[0][1])

    def test_one_place_lost_is_a_regression(self):
        regressions, _ = self.compare({6: {"start": PLACE, "finish": PLACE}}, {6: {"finish": PLACE}})
        self.assertEqual(len(regressions), 1)
        self.assertIn("dropped its start", regressions[0][1])

    def test_one_place_gained_is_a_report(self):
        _, reports = self.compare({6: {"finish": PLACE}}, {6: {"start": PLACE, "finish": PLACE}})
        self.assertEqual(len(reports), 1)
        self.assertIn("gained a start", reports[0])

    def test_a_lost_prereq_is_a_regression(self):
        regressions, _ = self.compare({6: {"pre": [18], "finish": PLACE}}, {6: {"pre": [], "finish": PLACE}})
        self.assertEqual(len(regressions), 1)
        self.assertIn("dropped pre 18", regressions[0][1])

    def test_faction_specific_prereq_preserves_theldurins_alliance_requirement(self):
        quests = {653: {"side": 1}, 688: {"side": 2}}
        theldurin = {"title": "Theldurin the Lost", "side": 3}
        regressions, reports = self.compare(
            {687: {**theldurin, "preAny": [653, 688]}, **quests},
            {687: {**theldurin, "pre": [653]}, **quests},
        )
        self.assertEqual(regressions, [])
        self.assertEqual(
            reports,
            ['quest 687 "Theldurin the Lost": dropped preAny 688 (Horde-only for the Alliance corpus)'],
        )

    def test_an_any_of_with_one_both_sides_quest_is_equivalent_to_pre(self):
        quests = {18: {"side": 3}, 19: {"side": 2}}
        all_of = {6: {"pre": [17, 18]}, **quests}
        any_of = {6: {"pre": [17], "preAny": [18, 19]}, **quests}
        for old, new in ((all_of, any_of), (any_of, all_of)):
            with self.subTest(old=old[6], new=new[6]):
                regressions, reports = self.compare(old, new)
                self.assertEqual(regressions, [])
                self.assertEqual(len(reports), 1)
                self.assertIn("preAny 19 (Horde-only for the Alliance corpus)", reports[0])

    def test_a_missing_quest_does_not_supply_evidence_that_its_link_is_unreachable(self):
        regressions, reports = self.compare(
            {6: {"preAny": [18, 19]}, 19: {"side": 2}},
            {6: {}, 19: {"side": 2}},
        )
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped pre 18')])
        self.assertEqual(len(reports), 1)
        self.assertIn("dropped preAny 19 (Horde-only for the Alliance corpus)", reports[0])

    def test_a_reachable_any_of_link_can_be_lost_while_the_requirement_remains(self):
        quests = {18: {"side": 1}, 19: {"side": 2}, 20: {"side": 3}, 21: {"side": 1}}
        regressions, reports = self.compare(
            {6: {"preAny": [18, 19, 20]}, **quests},
            {6: {"preAny": [18, 21]}, **quests},
        )
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped preAny 20')])
        self.assertTrue(any("dropped preAny 19 (Horde-only for the Alliance corpus)" in line for line in reports))
        self.assertTrue(any("gained preAny 21" in line for line in reports))

    def test_a_required_quest_becoming_one_of_several_alternatives_is_a_regression(self):
        quests = {18: {"side": 1}, 19: {"side": 2}, 20: {"side": 3}, 21: {"side": 1}}
        regressions, reports = self.compare(
            {6: {"pre": [18], "preAny": [19, 20, 21]}, **quests},
            {6: {"preAny": [18, 20, 21]}, **quests},
        )
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped pre 18')])
        self.assertTrue(any("dropped preAny 19 (Horde-only for the Alliance corpus)" in line for line in reports))

    def test_another_faction_does_not_excuse_a_lost_all_of_link(self):
        quests = {18: {"side": 2}, 19: {"side": 2}, 20: {"side": 1}}
        regressions, reports = self.compare(
            {6: {"pre": [18], "preAny": [19, 20]}, **quests},
            {6: {"pre": [20]}, **quests},
        )
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped pre 18')])
        self.assertEqual(len(reports), 1)
        self.assertIn("dropped preAny 19 (Horde-only for the Alliance corpus)", reports[0])

    def test_removing_every_other_faction_alternative_loses_the_requirement(self):
        quests = {18: {"side": 2}, 19: {"side": 2}}
        regressions, reports = self.compare(
            {6: {"pre": [17], "preAny": [18, 19]}, **quests},
            {6: {"pre": [17]}, **quests},
        )
        self.assertEqual(
            regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped its unsatisfiable preAny requirement')]
        )
        self.assertEqual(len(reports), 2)
        self.assertTrue(all("Horde-only for the Alliance corpus" in line for line in reports))

    def test_dropping_one_alternative_can_leave_the_requirement_unsatisfiable(self):
        quests = {18: {"side": 2}, 19: {"side": 2}}
        # The corpus writes a single alternative as a required quest.
        regressions, reports = self.compare(
            {6: {"preAny": [18, 19]}, **quests},
            {6: {"pre": [18]}, **quests},
        )
        self.assertEqual(regressions, [])
        self.assertTrue(any("dropped preAny 19 (Horde-only for the Alliance corpus)" in line for line in reports))

    def test_an_available_quest_replacing_an_unsatisfiable_any_of_is_a_gain(self):
        regressions, reports = self.compare(
            {6: {"preAny": [18, 19]}, 18: {"side": 2}, 19: {"side": 2}},
            {6: {"preAny": [18, 19]}, 18: {"side": 1}, 19: {"side": 2}},
        )
        self.assertEqual(regressions, [])
        self.assertTrue(any("gained pre 18" in line for line in reports))

    def test_a_quest_changing_only_its_own_faction_loses_no_prerequisite(self):
        for alternatives in ({18: {"side": 2}, 19: {"side": 1}}, {18: {"side": 2}, 19: {"side": 2}}):
            both = {6: {"side": 3, "preAny": [18, 19]}, **alternatives}
            horde = {6: {"side": 2, "preAny": [18, 19]}, **alternatives}
            for old, new in ((both, horde), (horde, both)):
                with self.subTest(old=old[6], new=new[6], alternatives=alternatives):
                    regressions, reports = self.compare(old, new)
                    self.assertEqual(regressions, [])
                    self.assertTrue(any("changed its side" in line for line in reports))

    def test_an_alternative_changing_faction_can_leave_the_requirement_unsatisfiable(self):
        regressions, reports = self.compare(
            {6: {"preAny": [18, 19]}, 18: {"side": 1}, 19: {"side": 2}},
            {6: {"preAny": [18, 19]}, 18: {"side": 2}, 19: {"side": 2}},
        )
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped pre 18')])
        self.assertEqual(len(reports), 1)
        self.assertIn("changed its side", reports[0])

    def test_a_horde_only_quest_keeps_every_alternative_its_own_players_can_complete(self):
        quests = {18: {"side": 2}, 19: {"side": 2}, 20: {"side": 2}}
        regressions, _ = self.compare(
            {6: {"side": 2, "preAny": [18, 19, 20]}, **quests},
            {6: {"side": 2, "preAny": [18, 19]}, **quests},
        )
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped preAny 20')])

    def test_a_required_quest_forever_db_lists_as_an_any_of_link_moves_into_preany(self):
        fdb = {"prereqs": {6: [{"pre": 18, "mode": "any"}]}}
        regressions, reports = self.compare(
            {6: {"pre": [18], "finish": PLACE}}, {6: {"preAny": [18, 20], "finish": PLACE}}, fdb=fdb
        )
        self.assertEqual(regressions, [])
        self.assertTrue(any("moved pre 18 into preAny" in line for line in reports))

    def test_a_place_forever_db_puts_outside_the_old_map_is_a_report(self):
        # The old place stood on map 1429, whose rectangle spans x 0..100 and y 0..100; forever-db has the giver
        # at 4409, -3470 on the same continent, so the old place was a stand-in.
        maps = {1429: (1, 50.0, 50.0, 100.0, 100.0)}
        spawn = {"map": 1, "x": 4409, "y": -3470}
        fdb = {"starts": {6: [("npc", 9)]}, "ends": {}, "spawns": {("npc", 9): [spawn]}}
        regressions, reports = self.compare({6: {"start": PLACE}}, {6: {}}, fdb=fdb, maps=maps)
        self.assertEqual(regressions, [])
        self.assertTrue(
            any("lost its start on map 1429: forever-db has the giver on map 1 at 4409, -3470" in x for x in reports)
        )

    def test_a_place_forever_db_keeps_inside_the_old_map_is_a_regression(self):
        maps = {1429: (1, 50.0, 50.0, 100.0, 100.0)}
        fdb = {
            "quests": {6: {"id": 6}},
            "starts": {6: [("npc", 9)]},
            "ends": {},
            "spawns": {("npc", 9): [{"map": 1, "x": 60, "y": 40}]},
        }
        regressions, _ = self.compare({6: {"start": PLACE}}, {6: {}}, fdb=fdb, maps=maps)
        self.assertEqual(len(regressions), 1)
        self.assertIn("lost every place", regressions[0][1])

    def test_a_quest_forever_db_does_not_record_is_a_report_when_it_loses_every_place(self):
        regressions, reports = self.compare({6: {"start": PLACE, "finish": PLACE}}, {6: {}}, fdb={"quests": {}})
        self.assertEqual(regressions, [])
        self.assertTrue(any("lost every place: forever-db has no such quest" in line for line in reports))

    def test_a_quest_forever_db_records_still_loses_every_place_as_a_regression(self):
        regressions, _ = self.compare({6: {"start": PLACE, "finish": PLACE}}, {6: {}}, fdb={"quests": {6: {"id": 6}}})
        self.assertEqual(len(regressions), 1)
        self.assertIn("lost every place", regressions[0][1])

    def test_links_that_match_forever_db_exactly_excuse_a_dropped_prereq(self):
        fdb = {"prereqs": {6: [{"pre": 18, "mode": "all"}]}}
        regressions, reports = self.compare({6: {"pre": [17]}}, {6: {"pre": [18]}}, fdb=fdb)
        self.assertEqual(regressions, [])
        self.assertTrue(any("dropped pre 17: the new links are forever-db's own" in line for line in reports))

    def test_new_links_that_differ_from_forever_db_keep_a_dropped_prereq_a_regression(self):
        fdb = {"prereqs": {6: [{"pre": 18, "mode": "all"}]}}
        regressions, _ = self.compare({6: {"pre": [17]}}, {6: {"pre": [19]}}, fdb=fdb)
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped pre 17')])

    def test_a_dropped_prereq_is_a_report_when_forever_db_makes_it_a_breadcrumb_too(self):
        fdb = {"prereqs": {6: [{"breadcrumb": True, "mode": "all", "pre": 18}]}}
        regressions, reports = self.compare(
            {6: {"pre": [18]}, 18: {}},
            {6: {}, 18: {"breadcrumb": 6}},
            fdb=fdb,
        )
        self.assertEqual(regressions, [])
        self.assertTrue(any("dropped pre 18: the new links are forever-db's own" in line for line in reports))

    def test_a_breadcrumb_link_without_the_reverse_breadcrumb_stays_a_regression(self):
        fdb = {"prereqs": {6: [{"breadcrumb": True, "mode": "all", "pre": 18}]}}
        regressions, _ = self.compare({6: {"pre": [18]}, 18: {}}, {6: {}, 18: {}}, fdb=fdb)
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped pre 18')])

    def test_a_start_forever_db_takes_only_from_an_item_is_a_report(self):
        fdb = {"starts": {6: [("item", 281147)]}}
        regressions, reports = self.compare({6: {"start": PLACE, "finish": PLACE}}, {6: {"finish": PLACE}}, fdb=fdb)
        self.assertEqual(regressions, [])
        self.assertTrue(any("lost its start: forever-db starts it from an item" in line for line in reports))

    def test_an_item_start_also_explains_the_only_place_a_quest_had(self):
        fdb = {"starts": {6: [("item", 281147)]}}
        regressions, reports = self.compare({6: {"start": PLACE}}, {6: {}}, fdb=fdb)
        self.assertEqual(regressions, [])
        self.assertTrue(any("lost its start: forever-db starts it from an item" in line for line in reports))

    def test_a_start_with_an_npc_giver_in_forever_db_stays_a_regression(self):
        fdb = {"starts": {6: [("item", 281147), ("npc", 9)]}}
        regressions, _ = self.compare({6: {"start": PLACE, "finish": PLACE}}, {6: {"finish": PLACE}}, fdb=fdb)
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped its start')])

    def test_a_quest_another_quest_now_covers_for_both_sides_is_a_report(self):
        regressions, reports = self.compare(
            {6: {"side": 2, "next": 7, "start": PLACE, "finish": PLACE}, 8: {"side": 1, "next": 7, "start": PLACE}},
            {6: {"side": 2, "next": 7}, 8: {"side": 3, "next": 7, "start": PLACE}},
            fdb={
                "quests": {6: {"id": 6, "title": "Bodley"}, 8: {"id": 8, "title": "Bodley"}},
                "ends": {6: [("npc", 16033)], 8: [("npc", 16033)]},
            },
        )
        self.assertEqual(regressions, [])
        self.assertTrue(
            any(
                'lost every place: quest 8 "Bounty on Garrick Padfoot" now starts it for both sides' in line
                for line in reports
            )
        )

    def test_a_quest_whose_sibling_keeps_its_side_still_loses_every_place_as_a_regression(self):
        regressions, _ = self.compare(
            {6: {"side": 2, "next": 7, "start": PLACE, "finish": PLACE}, 8: {"side": 3, "next": 7, "start": PLACE}},
            {6: {"side": 2, "next": 7}, 8: {"side": 3, "next": 7, "start": PLACE}},
            fdb={
                "quests": {6: {"id": 6, "title": "Bodley"}, 8: {"id": 8, "title": "Bodley"}},
                "ends": {6: [("npc", 16033)], 8: [("npc", 16033)]},
            },
        )
        self.assertEqual(len(regressions), 1)
        self.assertIn("lost every place", regressions[0][1])

    def test_a_sibling_forever_db_does_not_twin_still_loses_every_place_as_a_regression(self):
        lost = {6: {"side": 2, "next": 7, "start": PLACE, "finish": PLACE}, 8: {"side": 1, "next": 7, "start": PLACE}}
        widened = {6: {"side": 2, "next": 7}, 8: {"side": 3, "next": 7, "start": PLACE}}
        quests = {6: {"id": 6, "title": "Bodley"}, 8: {"id": 8, "title": "Bodley"}}
        for fdb in (
            {"quests": {**quests, 8: {"id": 8, "title": "Other"}}, "ends": {6: [("npc", 9)], 8: [("npc", 9)]}},
            {"quests": quests, "ends": {6: [("npc", 9)], 8: [("npc", 10)]}},
        ):
            regressions, _ = self.compare(lost, widened, fdb=fdb)
            self.assertEqual(len(regressions), 1)
            self.assertIn("lost every place", regressions[0][1])

    def test_a_twin_whose_new_side_misses_the_lost_side_still_loses_every_place_as_a_regression(self):
        regressions, _ = self.compare(
            {6: {"side": 2, "next": 7, "start": PLACE, "finish": PLACE}, 8: {"side": 2, "next": 7, "start": PLACE}},
            {6: {"side": 2, "next": 7}, 8: {"side": 1, "next": 7, "start": PLACE}},
            fdb={
                "quests": {6: {"id": 6, "title": "Bodley"}, 8: {"id": 8, "title": "Bodley"}},
                "ends": {6: [("npc", 16033)], 8: [("npc", 16033)]},
            },
        )
        self.assertEqual(len(regressions), 1)

    def test_a_lost_breadcrumb_is_a_regression(self):
        regressions, _ = self.compare({6: {"breadcrumb": 484, "finish": PLACE}}, {6: {"finish": PLACE}})
        self.assertEqual(len(regressions), 1)
        self.assertIn("dropped its breadcrumb", regressions[0][1])

    def test_a_lost_group_is_a_regression(self):
        regressions, _ = self.compare({6: {"group": 23, "finish": PLACE}}, {6: {"finish": PLACE}})
        self.assertEqual(len(regressions), 1)
        self.assertIn("dropped its group", regressions[0][1])

    def test_completion_link_replaces_a_group_for_both_members(self):
        regressions, reports = self.compare(
            {654: {"group": 654}, 841: {"group": 654, "closedBy": [654]}},
            {654: {}, 841: {"availableUntilCompleted": 654}},
        )
        self.assertEqual(regressions, [])
        self.assertEqual(sum("replaced its group" in line for line in reports), 2)

    def test_a_group_goes_once_a_closer_opens_the_follower(self):
        old = {
            1463: {"pre": [1517], "group": 1463, "closedBy": [1520, 92467]},
            1517: {"group": 1463, "closedBy": [1520, 92467]},
            1520: {"group": 1463, "closedBy": [1517, 92467]},
        }
        new = {**old, 1463: {"preAny": [1517, 1520]}}
        _, reports = self.compare(old, new, fdb={"prereqs": {1463: [{"pre": 1517, "mode": "any"}]}})
        self.assertTrue(any("one of its closers now opens it" in line for line in reports))
        # A closer that still leaves an alternative open has to keep closing the follower.
        new[1520] = {"group": 1463, "closedBy": [1517]}
        regressions, _ = self.compare(old, new)
        self.assertTrue(any("dropped its group" in line for _, line in regressions))

    def test_an_opening_quest_replaces_only_a_prereq_it_requires(self):
        old = {4721: {"pre": [4741]}, 4882: {"pre": [4741]}}
        new = {4721: {"pre": [4741]}, 4882: {"availableStartingWith": 4721}}
        regressions, _ = self.compare(old, new)
        self.assertEqual(regressions, [])
        new[4721] = {}
        regressions, _ = self.compare(old, new)
        self.assertEqual([quest_id for quest_id, _ in regressions], [4721, 4882])

    def test_a_lost_opening_quest_is_a_regression(self):
        regressions, _ = self.compare({6: {"availableStartingWith": 7}}, {6: {}})
        self.assertIn("dropped its starting quest (7)", regressions[0][1])

    def test_every_other_member_needs_a_completion_link(self):
        old = {member: {"group": 654} for member in (654, 841, 900)}
        old[841]["closedBy"], old[900]["closedBy"] = [654, 900], [654]
        regressions, reports = self.compare(
            old, {654: {}, 841: {"availableUntilCompleted": 654}, 900: {"availableUntilCompleted": 654}}
        )
        self.assertEqual([quest_id for quest_id, _ in regressions], [841, 900])
        self.assertTrue(any("quest 654 " in line and "replaced its group" in line for line in reports))

    def test_reversed_cutoff_does_not_replace_the_old_closure(self):
        regressions, _ = self.compare(
            {654: {"group": 654}, 841: {"group": 654, "closedBy": [654]}},
            {654: {"availableUntilCompleted": 841}, 841: {}},
        )
        self.assertEqual([quest_id for quest_id, _ in regressions], [654, 841])

    def test_one_cutoff_cannot_replace_mutual_closures(self):
        regressions, _ = self.compare(
            {654: {"group": 654, "closedBy": [841]}, 841: {"group": 654, "closedBy": [654]}},
            {654: {}, 841: {"availableUntilCompleted": 654}},
        )
        self.assertEqual([quest_id for quest_id, _ in regressions], [654, 841])

    def test_a_lost_completion_link_is_a_regression(self):
        regressions, _ = self.compare({841: {"availableUntilCompleted": 654}}, {841: {}})
        self.assertEqual(
            regressions, [(841, 'quest 841 "Bounty on Garrick Padfoot": dropped its completion cutoff (654)')]
        )

    def test_world_map_only_and_mixed_spawns_are_reported_accurately(self):
        regressions, reports = self.compare(
            {6: {"start": PLACE, "finish": PLACE}},
            {
                6: {
                    "unplaced": {
                        "start": {"npc:100": {"worldMap": [10089]}},
                        "finish": {"npc:100": {"worldMap": [10089], "noSpot": [1584]}},
                    }
                }
            },
        )
        self.assertEqual(regressions, [])
        start, finish = reports
        self.assertIn("on the world map", start)
        self.assertIn("10089", start)
        self.assertNotIn("no spot", start)
        self.assertIn("on the world map", finish)
        self.assertIn("area 1584, with no spot", finish)

    def test_a_place_the_new_corpus_names_only_by_an_area_is_a_report(self):
        regressions, reports = self.compare(
            {6: {"start": PLACE, "finish": PLACE}},
            {6: {"unplaced": {"start": {"npc:100": {"noSpot": [1584]}}, "finish": {"npc:100": {"noSpot": [1584]}}}}},
        )
        self.assertEqual(regressions, [])
        for role in ("start", "finish"):
            self.assertTrue(
                any(
                    f"lost its {role}: QuestieDB now names its giver only inside area 1584, with no spot" in line
                    for line in reports
                ),
                reports,
            )

    def test_unplaced_evidence_is_specific_to_the_old_giver_kind_and_id(self):
        new = {6: {"finish": PLACE, "unplaced": {"start": {"object:100": {"noSpot": [1584]}}}}}
        regressions, _ = self.compare({6: {"start": PLACE, "finish": PLACE}}, new)
        self.assertEqual(len(regressions), 1)
        regressions, reports = self.compare({6: {"start": {**PLACE, "giver": "object:100"}, "finish": PLACE}}, new)
        self.assertEqual(regressions, [])
        self.assertTrue(any("with no spot" in line for line in reports))

    def test_a_lost_place_the_new_corpus_does_not_leave_unplaced_is_a_regression(self):
        regressions, reports = self.compare(
            {6: {"start": PLACE, "finish": PLACE}},
            {6: {"unplaced": {"start": {"npc:100": {"noSpot": [1584]}}}}},
        )
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped its finish')])
        self.assertTrue(
            any("lost its start: QuestieDB now names its giver only inside area 1584" in line for line in reports)
        )

    def test_a_lost_xp_is_a_regression(self):
        regressions, _ = self.compare({6: {"xp": 335, "finish": PLACE}}, {6: {"finish": PLACE}})
        self.assertEqual(len(regressions), 1)
        self.assertIn("dropped its XP", regressions[0][1])

    def test_a_gained_xp_is_a_report(self):
        _, reports = self.compare({6: {"finish": PLACE}}, {6: {"xp": 335, "finish": PLACE}})
        self.assertEqual(len(reports), 1)
        self.assertIn("gained XP", reports[0])

    def test_a_quest_nobody_carries_any_more_is_a_report(self):
        _, reports = self.compare({6: {"finish": PLACE}}, {})
        self.assertEqual(len(reports), 1)
        self.assertIn("is gone", reports[0])

    def test_a_book_that_loses_some_spots_is_a_regression(self):
        spots = [
            {"map": 1453, "x": 0.1, "y": 0.2},
            {"map": 1431, "x": 0.3, "y": 0.4},
            {"map": 1432, "x": 0.5, "y": 0.6},
        ]
        finish = {"map": 1453, "npc": 211033}
        regressions, _ = check_refresh.compare(
            {6: quest(finish=PLACE)},
            {78124: {"id": 78124, "spots": spots, "finish": finish}},
            {6: quest(finish=PLACE)},
            {78124: {"id": 78124, "spots": spots[:1], "finish": finish}},
        )
        self.assertEqual(len(regressions), 1)
        self.assertIn("lost spots (3 -> 1)", regressions[0][1])

    def test_a_book_that_gains_a_finish_is_a_report(self):
        spots = [{"map": 1453, "x": 0.1, "y": 0.2}]
        regressions, reports = check_refresh.compare(
            {6: quest(finish=PLACE)},
            {78124: {"id": 78124, "spots": spots}},
            {6: quest(finish=PLACE)},
            {78124: {"id": 78124, "spots": spots, "finish": {"map": 1453, "npc": 211033}}},
        )
        self.assertEqual(regressions, [])
        self.assertEqual(len(reports), 1)
        self.assertIn("gained a finish", reports[0])

    def test_a_dropped_breadcrumb_that_the_target_now_requires_is_a_report(self):
        regressions, reports = self.compare(
            {1070: {"breadcrumb": 1085}, 1085: {}},
            {1070: {}, 1085: {"pre": [1070]}},
        )
        self.assertEqual(regressions, [])
        self.assertEqual(
            reports,
            [
                'quest 1070 "Bounty on Garrick Padfoot": dropped its breadcrumb (1085): quest 1085 now requires it',
                'quest 1085 "Bounty on Garrick Padfoot": gained pre 1070',
            ],
        )

    def test_a_dropped_breadcrumb_whose_target_is_gone_stays_a_regression(self):
        regressions, _ = self.compare({1070: {"breadcrumb": 1085}, 1085: {}}, {1070: {}})
        self.assertEqual(regressions, [(1070, 'quest 1070 "Bounty on Garrick Padfoot": dropped its breadcrumb (1085)')])

    def test_a_dropped_breadcrumb_whose_target_does_not_require_it_stays_a_regression(self):
        regressions, _ = self.compare(
            {1070: {"breadcrumb": 1085}, 1085: {}},
            {1070: {}, 1085: {}},
        )
        self.assertEqual(regressions, [(1070, 'quest 1070 "Bounty on Garrick Padfoot": dropped its breadcrumb (1085)')])

    def test_a_dropped_breadcrumb_the_target_only_has_as_one_alternative_stays_a_regression(self):
        regressions, _ = self.compare(
            {1070: {"breadcrumb": 1085}, 1085: {}},
            {1070: {}, 1085: {"preAny": [1070, 12]}, 12: {}},
        )
        self.assertEqual(regressions, [(1070, 'quest 1070 "Bounty on Garrick Padfoot": dropped its breadcrumb (1085)')])

    def test_a_dropped_prereq_required_through_its_replacement_is_a_report(self):
        regressions, reports = self.compare(
            {6: {"pre": [7]}, 7: {}, 8: {}},
            {6: {"pre": [8]}, 7: {}, 8: {"pre": [7]}},
        )
        self.assertEqual(regressions, [])
        self.assertEqual(
            reports,
            [
                'quest 6 "Bounty on Garrick Padfoot": dropped pre 7: quest 8, which it now requires, requires it',
                'quest 6 "Bounty on Garrick Padfoot": gained pre 8',
                'quest 8 "Bounty on Garrick Padfoot": gained pre 7',
            ],
        )

    def test_a_dropped_prereq_whose_replacement_does_not_require_it_stays_a_regression(self):
        regressions, _ = self.compare(
            {6: {"pre": [7]}, 7: {}, 8: {}},
            {6: {"pre": [8]}, 7: {}, 8: {}},
        )
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped pre 7')])

    def test_a_dropped_prereq_its_replacement_only_has_as_one_alternative_stays_a_regression(self):
        regressions, _ = self.compare(
            {6: {"pre": [7]}, 7: {}, 8: {}, 9: {}},
            {6: {"pre": [8]}, 7: {}, 8: {"preAny": [7, 9]}, 9: {}},
        )
        self.assertEqual(regressions, [(6, 'quest 6 "Bounty on Garrick Padfoot": dropped pre 7')])

    def assert_dropped_pre_fails(self, now, link="pre"):
        """Quest 6 required quest 7 alone (or as one of two alternatives) and `now` no longer proves it does."""
        old = {6: {link: [7] if link == "pre" else [7, 9]}, 7: {}, 8: {}, 9: {}, 10: {}}
        regressions, _ = self.compare(old, now)
        self.assertIn((6, f'quest 6 "Bounty on Garrick Padfoot": dropped {link} 7'), regressions)

    def test_a_dropped_prereq_required_by_an_unrelated_quest_stays_a_regression(self):
        self.assert_dropped_pre_fails({6: {"pre": [9]}, 7: {}, 8: {"pre": [7]}, 9: {}, 10: {}})

    def test_a_dropped_prereq_required_by_one_alternative_stays_a_regression(self):
        self.assert_dropped_pre_fails({6: {"preAny": [8, 9]}, 7: {}, 8: {"pre": [7]}, 9: {}, 10: {}})

    def test_a_dropped_prereq_a_horde_player_can_avoid_stays_a_regression(self):
        horde = {"side": 2}
        # Quest 6 opens through Horde-only 9 without its replacement 8, then 8 opens through 9 without 7.
        self.assert_dropped_pre_fails({6: {"preAny": [8, 9]}, 7: {}, 8: {"pre": [7]}, 9: horde, 10: {}})
        self.assert_dropped_pre_fails({6: {"pre": [8]}, 7: {}, 8: {"preAny": [7, 9]}, 9: horde, 10: {}})

    def test_a_dropped_prereq_whose_replacement_waits_on_itself_stays_a_regression(self):
        self.assert_dropped_pre_fails({6: {"pre": [8]}, 7: {}, 8: {"pre": [6, 7]}, 9: {}, 10: {}})
        self.assert_dropped_pre_fails({6: {"pre": [8]}, 7: {"pre": [10]}, 8: {"pre": [7]}, 9: {}, 10: {"pre": [8]}})

    def test_a_dropped_prereq_the_new_corpus_no_longer_has_stays_a_regression(self):
        self.assert_dropped_pre_fails({6: {"pre": [8]}, 8: {"pre": [7]}, 9: {}, 10: {}})

    def test_a_dropped_alternative_is_not_kept_by_a_quest_that_requires_it(self):
        self.assert_dropped_pre_fails({6: {"pre": [8]}, 7: {}, 8: {"pre": [7]}, 9: {}, 10: {}}, link="preAny")

    def test_a_dropped_breadcrumb_required_only_by_another_quest_stays_a_regression(self):
        regressions, _ = self.compare(
            {1070: {"breadcrumb": 1085}, 1085: {}, 12: {}},
            {1070: {}, 1085: {}, 12: {"pre": [1070]}},
        )
        self.assertEqual(regressions, [(1070, 'quest 1070 "Bounty on Garrick Padfoot": dropped its breadcrumb (1085)')])

    def test_a_dropped_breadcrumb_a_horde_player_can_avoid_stays_a_regression(self):
        regressions, _ = self.compare(
            {1070: {"breadcrumb": 1085}, 1085: {}, 12: {"side": 2}},
            {1070: {}, 1085: {"preAny": [1070, 12]}, 12: {"side": 2}},
        )
        self.assertEqual(regressions, [(1070, 'quest 1070 "Bounty on Garrick Padfoot": dropped its breadcrumb (1085)')])

    def test_a_dropped_breadcrumb_whose_target_waits_on_itself_stays_a_regression(self):
        regressions, _ = self.compare(
            {1070: {"breadcrumb": 1085}, 1085: {}},
            {1070: {"pre": [1085]}, 1085: {"pre": [1070]}},
        )
        self.assertEqual(regressions, [(1070, 'quest 1070 "Bounty on Garrick Padfoot": dropped its breadcrumb (1085)')])


class FetchFdbTest(unittest.TestCase):
    def test_a_relative_cache_path_resolves_against_the_checkout_root(self):
        """The workflow passes tools/.cache/fdb-<sha>.zip relative; a missing file there is a fetch, not a
        missing-file exit."""
        relative = Path("tools/.cache") / f"fdb-{fdb_pin.FDB_SHA256}.zip"
        if (ROOT / relative).is_file():
            self.assertEqual(check_refresh.fetch_fdb(relative), (ROOT / relative).read_bytes())
        else:
            with self.assertRaises(SystemExit) as caught:
                check_refresh.fetch_fdb(Path("tools/.cache") / "fdb-not-the-pins-sha.zip")
            self.assertIn(str((ROOT / "tools/.cache" / "fdb-not-the-pins-sha.zip").resolve()), str(caught.exception))


if __name__ == "__main__":
    unittest.main()
