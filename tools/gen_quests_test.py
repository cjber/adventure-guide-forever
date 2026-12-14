"""Pure generator checks: python3 -m unittest discover -s tools -p '*_test.py'."""

import struct
import unittest
from collections import Counter

from gen_quests import (
    AREAS,
    EXPLORE,
    OUTPUT,
    SpawnAreas,
    continents,
    crossings,
    dungeon_sources,
    entrance_requirements,
    faction,
    flight_masters,
    full_xp,
    gate_names,
    geometry,
    inside,
    instance_fields,
    instance_index,
    lua,
    named_instances,
    objective_areas,
    objectives,
    options_at,
    overlays,
    parse_values,
    prerequisite_index,
    prerequisites,
    professions,
    project,
    quest_flags,
    quest_place,
    quest_shapes,
    reaction,
    requirements,
    roles,
    shape_area,
    shipped_roles,
    skill_steps,
    spawn_areas,
    spawn_heights,
    terrain_cells,
    town_areas,
    trainer_spells,
)


class EntrancesTest(unittest.TestCase):
    def test_alternative_items_and_unknown_conditions_stay_explicit(self):
        rows = [
            dict(
                id=1,
                target_map=33,
                required_level=10,
                required_item=7,
                required_item2=8,
                required_quest_done=9,
                condition_id=4,
            )
        ]
        result = entrance_requirements(rows, {33: {"raid": False}})
        self.assertEqual(result, {33: [{"trigger": 1, "level": 10, "items": [7, 8], "quest": 9, "conditional": True}]})
        self.assertEqual(entrance_requirements(rows, {33: {"raid": True}}), {})
        self.assertEqual(entrance_requirements(rows, {}), {})


class ParsingTest(unittest.TestCase):
    def test_sql_literals(self):
        self.assertEqual(
            list(parse_values(r"(1,'It\'s (a,b) \\ path',NULL,-3),(2,'It''s\nnext',1.25,0);")),
            [[1, "It's (a,b) \\ path", None, -3], [2, "It's\nnext", 1.25, 0]],
        )

    def test_truncated_or_executable_sql_rejected(self):
        for text in ("(1,'unfinished)", "(1,2)", "(1,NOW());", "(1); DROP TABLE quests;"):
            with self.subTest(text=text), self.assertRaises(ValueError):
                list(parse_values(text))

    def test_faction_masks(self):
        self.assertEqual([faction(mask) for mask in (0, 77, 178, 255, 4, 16)], [3, 1, 2, 3, 1, 2])


class PrerequisiteTest(unittest.TestCase):
    @staticmethod
    def resolve(rows, target):
        quests = {
            qid: {"PrevQuestId": prev, "NextQuestId": nxt, "ExclusiveGroup": group} for qid, prev, nxt, group in rows
        }
        incoming, groups = prerequisite_index(quests)
        return prerequisites(target, quests, incoming, groups)

    def test_signs(self):
        self.assertEqual(self.resolve([(1, 0, 0, 0), (2, 1, 0, 0)], 2), ([1], [], False))
        self.assertEqual(self.resolve([(1, 0, 0, 0), (2, -1, 0, 0)], 2), ([], [], True))
        self.assertEqual(self.resolve([(1, 0, -2, 0), (2, 0, 0, 0)], 2), ([], [], True))

    def test_exclusive_group_signs(self):
        for group, expected in ((7, ([], [1, 2], False)), (-7, ([1, 2], [], False))):
            self.assertEqual(self.resolve([(1, 0, 3, group), (2, 0, 3, group), (3, 0, 0, 0)], 3), expected)
        self.assertEqual(self.resolve([(1, 0, 0, -7), (2, 0, 0, -7), (3, 1, 0, 0)], 3), ([1, 2], [], False))

    def test_unknown_and_complex_requirements(self):
        self.assertEqual(self.resolve([(3, 99, 0, 0)], 3), ([], [], True))
        rows = [(1, 0, 4, -7), (2, 0, 4, -7), (3, 0, 4, 0), (4, 0, 0, 0)]
        self.assertEqual(self.resolve(rows, 4), ([], [], True))


class GateTest(unittest.TestCase):
    NAMES = gate_names(
        [
            {"ID": "197", "CategoryID": "11", "DisplayName_lang": "Tailoring"},
            {"ID": "356", "CategoryID": "9", "DisplayName_lang": "Fishing"},
            {"ID": "43", "CategoryID": "6", "DisplayName_lang": "Swords"},
        ],
        [
            {"ID": "576", "Name_lang": "Timbermaw Hold", "ReputationIndex": "35"},
            {"ID": "529", "Name_lang": "Argent Dawn", "ReputationIndex": "13"},
            {"ID": "169", "Name_lang": "Steamwheedle Cartel", "ReputationIndex": "-1"},
        ],
    )

    @classmethod
    def gates(cls, skill=(0, 0), low=(0, 0), high=(0, 0)):
        row = dict(
            zip(("RequiredSkill", "RequiredSkillValue"), skill, strict=True),
            **dict(zip(("RequiredMinRepFaction", "RequiredMinRepValue"), low, strict=True)),
            **dict(zip(("RequiredMaxRepFaction", "RequiredMaxRepValue"), high, strict=True)),
        )
        return requirements(row, *cls.NAMES)

    def test_names(self):
        self.assertEqual(self.NAMES, ({197: "Tailoring", 356: "Fishing"}, {576: "Timbermaw Hold", 529: "Argent Dawn"}))

    def test_skill(self):
        self.assertEqual(self.gates(skill=(197, 150)), {"skill": {"id": 197, "value": 150}})
        # Player::SatisfyQuestSkill: an unlearned line's rank 0 is never below 0, so a value of 0 asks nothing.
        self.assertEqual(self.gates(skill=(356, 0)), {})
        self.assertIsNone(self.gates(skill=(43, 1)), "a weapon skill is no profession")

    def test_reputation(self):
        self.assertEqual(self.gates(low=(576, 3000)), {"rep": {"faction": 576, "min": 3000}})
        both = self.gates(low=(529, 9000), high=(529, 20999))
        self.assertEqual(both, {"rep": {"faction": 529, "min": 9000, "max": 20999}})
        self.assertEqual(self.gates(high=(576, 0)), {"rep": {"faction": 576, "max": 0}})
        self.assertIsNone(self.gates(low=(576, 3000), high=(529, 9000)), "two factions")
        self.assertIsNone(self.gates(low=(169, 3000)), "a faction with no reputation")
        self.assertEqual(self.gates(), {})


class ProjectionTest(unittest.TestCase):
    def setUp(self):
        self.row = dict(zip((f"Region_{i}" for i in range(6)), (100, 200, -10, 300, 600, 10), strict=True))
        self.row.update(UiMin_0="0", UiMin_1="0", UiMax_0="1", UiMax_1="1")

    def test_axes_and_boundaries(self):
        self.assertEqual(project(self.row, 300, 600), (0, 0))
        self.assertEqual(project(self.row, 100, 200), (1, 1))
        self.assertEqual(project(self.row, 150, 500), (0.25, 0.75))
        self.assertIsNone(project(self.row, 301, 500))
        self.assertIsNone(project(self.row, 150, 500, 11))

    def test_subrectangle_and_degenerate(self):
        self.row.update(UiMin_0="0.2", UiMax_0="0.6", UiMin_1="0.4", UiMax_1="0.8")
        x, y = project(self.row, 200, 400)
        self.assertAlmostEqual(x, 0.4)
        self.assertAlmostEqual(y, 0.6)
        self.row["Region_3"] = self.row["Region_0"]
        self.assertIsNone(project(self.row, 100, 400))


class GeometryTest(unittest.TestCase):
    @staticmethod
    def row(ui_map, map_id, region, doodad=0):
        row = {"UiMapID": str(ui_map), "MapID": str(map_id), "WMODoodadPlacementID": str(doodad)}
        row.update((f"Region_{i}", str(value)) for i, value in enumerate(region))
        row.update(UiMin_0="0", UiMin_1="0", UiMax_0="1", UiMax_1="1")
        return row

    def test_darkshore_centre_and_continent(self):
        # Darkshore's UiMapAssignment row at 1.60.1.69913: Kalimdor (MapID 1).
        darkshore = self.row(1439, 1, (3966.6665039062, -3608.3332519531, -1e6, 8333.3330078125, 2941.6665039062, 1e6))
        other = self.row(1440, 1, (829.1666, -4066.6665, -1e6, 4672.9165, 1699.9999, 1e6))
        self.assertEqual(
            geometry([darkshore, other], {1439}, {1439: "Darkshore"}),
            {1439: {"name": "Darkshore", "continent": 1, "cx": 6150.0, "cy": -333.3, "sx": 6550.0, "sy": 4366.7}},
        )

    def test_ambiguous_or_partial_rows_left_out(self):
        region = (0, 0, -1, 10, 10, 1)
        rows = [self.row(947, 0, region), self.row(947, 1, region), self.row(1453, 0, region, doodad=5)]
        self.assertEqual(geometry(rows, {947, 1453}, {}), {})

    def test_continent_shift_onto_the_world_map(self):
        # Kalimdor's row on UiMap 947 (Azeroth, a Type 1 world map) at 1.60.1.69913. A continent map's own row
        # (Type 2) is not a world map, and a continent no place uses is left out.
        kalimdor = self.row(947, 1, (-12800, -9600, -1e6, 12266.700195312, 6933.2998046875, 1e6))
        kalimdor.update(UiMin_0="0.03990000114", UiMax_0="0.40830001235", UiMin_1="0.08550000191")
        kalimdor["UiMax_1"] = "0.92339998484"
        eastern = self.row(1415, 0, (-16000, -19199.9, -1e6, 7466.6, 16000, 1e6))
        ui_maps = [{"ID": "947", "Type": "1"}, {"ID": "1415", "Type": "2"}]
        self.assertEqual(continents(ui_maps, [kalimdor, eastern], {0, 1}), {1: {"x": 8724.0, "y": 14824.5}})
        self.assertEqual(continents(ui_maps, [kalimdor], {0}), {})


class CrossingTest(unittest.TestCase):
    @staticmethod
    def node(path, index, continent, x, y, delay):
        return {"PathID": path, "NodeIndex": index, "ContinentID": continent, "Loc_0": x, "Loc_1": y, "Delay": delay}

    @staticmethod
    def taxi(continent, x, y, flags):
        return {"ContinentID": continent, "Pos_0": x, "Pos_1": y, "Flags": flags}

    def test_docks_and_sides(self):
        # Serenity's Shore (176310) on TaxiPath 295 at 1.60.1.69913: Menethil Harbor to Auberdine.
        path = [
            self.node(295, 24, 1, "6406.2158", "823.0809", 60),
            self.node(295, 7, 0, "-3709.474", "-575.0987", 60),
            self.node(295, 12, 0, "-3000", "-900", 0),
        ]
        taxis = [self.taxi(0, "-3790.5", "-783.3", 1025), self.taxi(1, "6343.2", "561.6", 1025)]
        boat = {"entry": 176310, "type": 15, "data0": 295}
        self.assertEqual(
            crossings([boat, {"entry": 1, "type": 3, "data0": 295}], path, taxis, {0, 1}, {}),
            [
                {
                    "transport": 176310,
                    "side": 1,
                    "a": {"continent": 0, "x": -3709.5, "y": -575.1},
                    "b": {"continent": 1, "x": 6406.2, "y": 823.1},
                }
            ],
        )
        # A dock no flight master stands near serves nobody; a continent off the world map is left out.
        self.assertEqual(crossings([boat], path, taxis[:1], {0, 1}, {}), [])
        self.assertEqual(crossings([boat], path, taxis, {0}, {}), [])

    def test_taxi_paths_carry_their_own_side(self):
        # Zephras Isle (map 2991) at 1.60.1.71346: the Alliance skyship 11398 from Dalaran (544.8, 424.2) to Valanaar,
        # and the Horde zeppelin 11457 from Thunder Bluff (-802.0, 366.5). No gameobject runs either, no flight master
        # stands within DOCK_REACH of Valanaar, and the isle is on no world map: picked up by their sides alone.
        path = [
            self.node(11398, 13, 0, "544.8", "424.2", 60),
            self.node(11398, 31, 2991, "1848.3", "569.1", 60),
            self.node(11457, 5, 1, "-802.0", "366.5", 60),
            self.node(11457, 17, 2991, "1952.1", "1017.1", 60),
        ]
        self.assertEqual(
            crossings([], path, [], {0, 1}),
            [
                {
                    "path": 11398,
                    "side": 1,
                    "a": {"continent": 0, "x": 544.8, "y": 424.2},
                    "b": {"continent": 2991, "x": 1848.3, "y": 569.1},
                },
                {
                    "path": 11457,
                    "side": 2,
                    "a": {"continent": 1, "x": -802.0, "y": 366.5},
                    "b": {"continent": 2991, "x": 1952.1, "y": 1017.1},
                },
            ],
        )

    def test_a_listed_path_that_lost_a_dock_stops_the_run(self):
        # One stop only, then a second the client still files on the Eastern Kingdoms: neither is two stops on two
        # continents, so the generator must never guess the missing dock.
        for path in (
            [self.node(11398, 13, 0, "544.8", "424.2", 60)],
            [
                self.node(11398, 13, 0, "544.8", "424.2", 60),
                self.node(11398, 31, 0, "1848.3", "569.1", 60),
            ],
        ):
            with self.assertRaises(ValueError):
                crossings([], path, [], {0, 1}, {11398: 1})


class InstanceTest(unittest.TestCase):
    def test_area_to_instance(self):
        # The Deadmines' area 1581 sits on Map 36, a party instance; Molten Core's 2717 on 409, a raid; Elwynn
        # Forest's 12 on the Eastern Kingdoms, which is no instance.
        areas = [
            {"ID": "1581", "ContinentID": "36"},
            {"ID": "2717", "ContinentID": "409"},
            {"ID": "12", "ContinentID": "0"},
        ]
        maps = [
            {"ID": "36", "MapName_lang": "Deadmines", "InstanceType": "1"},
            {"ID": "409", "MapName_lang": "Molten Core", "InstanceType": "2"},
            {"ID": "0", "MapName_lang": "Eastern Kingdoms", "InstanceType": "0"},
        ]
        self.assertEqual(
            instance_index(areas, maps),
            (
                {1581: 36, 2717: 409},
                {36: {"name": "Deadmines", "raid": False}, 409: {"name": "Molten Core", "raid": True}},
            ),
        )

    def test_raid_by_instance_or_type(self):
        instance_of = {1581: 36, 2717: 409}
        instances = {36: {"name": "Deadmines", "raid": False}, 409: {"name": "Molten Core", "raid": True}}

        def fields(zone, kind=0):
            return instance_fields({"ZoneOrSort": zone, "Type": kind}, instance_of, instances)

        self.assertEqual(fields(1581), {"dungeon": 36})
        self.assertEqual(fields(2717), {"dungeon": 409, "raid": True})
        # Paragons of Power: filed under the outdoor Zul'Gurub area (19), typed Raid.
        self.assertEqual(fields(19, 62), {"raid": True})
        self.assertEqual(fields(1581, 62), {"dungeon": 36, "raid": True})
        self.assertEqual(fields(19, 81), {})
        self.assertEqual(fields(-141), {})

    def test_area_on_an_unknown_map(self):
        # Deadmines' 1581 with Map 36 missing: whether it is an instance is unknown, so a quest filed there fails.
        instance_of, instances = instance_index([{"ID": "1581", "ContinentID": "36"}], [])
        self.assertEqual(instance_of, {1581: None})
        with self.assertRaises(ValueError):
            instance_fields({"entry": 167, "ZoneOrSort": 1581, "Type": 0}, instance_of, instances)

    def test_instance_map_named_before_an_area_row(self):
        # A Forever dungeon can sit in Map before AreaTable names one of its areas.
        _, instances = instance_index([], [{"ID": "3065", "MapName_lang": "The Hall of Thanes", "InstanceType": "1"}])
        self.assertEqual(instances, {3065: {"name": "The Hall of Thanes", "raid": False}})


class DungeonSourceTest(unittest.TestCase):
    GROUPS = [{"ID": "285", "Name_lang": "Dungeons"}, {"ID": "290", "Name_lang": "Raids"}]

    @staticmethod
    def map_row(map_id, name, kind):
        return {"ID": str(map_id), "MapName_lang": name, "InstanceType": str(kind)}

    @staticmethod
    def activity(map_id, name, low, high, group=285):
        return {
            "ID": "1",
            "FullName_lang": name,
            "GroupFinderActivityGrpID": str(group),
            "MapID": str(map_id),
            "MinLevel": str(low),
            "MaxLevelSuggestion": str(high),
        }

    @staticmethod
    def lfg(lfg_id, name, tuning):
        return {"ID": str(lfg_id), "Name_lang": name, "MapID": "0", "ContentTuningID": str(tuning)}

    @staticmethod
    def difficulty(map_id, tuning):
        return {"MapID": str(map_id), "DifficultyID": "1", "ContentTuningID": str(tuning)}

    def test_forever_party_dungeon_gets_levels_and_lfg_from_the_client(self):
        # The Hall of Thanes at 1.60.1.70862: Map 3065 InstanceType 1, GroupFinderActivity 1984 (min 13, suggested
        # max 20) and LFGDungeons 3273, joined by MapDifficulty's ContentTuningID 7000.
        self.assertEqual(
            dungeon_sources(
                [self.map_row(3065, "The Hall of Thanes", 1)],
                self.GROUPS,
                [self.activity(3065, "Hall of Thanes", 13, 20)],
                [self.lfg(3273, "Hall of Thanes", 7000)],
                [self.difficulty(3065, 7000)],
            ),
            {3065: {"name": "The Hall of Thanes", "low": 13, "high": 20, "lfg": 3273}},
        )

    def test_wings_span_their_activities_and_the_lowest_lfg_row_wins(self):
        # Scarlet Monastery's four wings at 1.60.1.70862: 30-38, 36-44, 38-46 and 33-41, one LFG row 17.
        activities = [
            self.activity(189, "Scarlet Monastery - Graveyard", 30, 38),
            self.activity(189, "Scarlet Monastery - Armory", 36, 44),
            self.activity(189, "Scarlet Monastery - Cathedral", 38, 46),
            self.activity(189, "Scarlet Monastery - Library", 33, 41),
        ]
        self.assertEqual(
            dungeon_sources(
                [self.map_row(189, "Scarlet Monastery", 1)],
                self.GROUPS,
                activities,
                [self.lfg(17, "Scarlet Monastery", 5247)],
                [self.difficulty(189, 5247)],
            ),
            {189: {"name": "Scarlet Monastery", "low": 30, "high": 46, "lfg": 17}},
        )

    def test_exact_name_answers_when_no_map_difficulty_tuning_exists(self):
        # The Drowned City at 1.60.1.70862: Map 2970 and LFGDungeons 3270 share no MapDifficulty tuning.
        self.assertEqual(
            dungeon_sources(
                [self.map_row(2970, "The Drowned City", 1)],
                self.GROUPS,
                [self.activity(2970, "The Drowned City", 35, 42)],
                [self.lfg(3270, "The Drowned City", 4522)],
                [],
            ),
            {2970: {"name": "The Drowned City", "low": 35, "high": 42, "lfg": 3270}},
        )

    def test_raids_and_other_activity_groups_are_not_party_dungeons(self):
        maps = [self.map_row(409, "Molten Core", 2), self.map_row(33, "Shadowfang Keep", 1)]
        activities = [
            self.activity(409, "Molten Core", 60, 60),
            self.activity(33, "Shadowfang Keep", 20, 30, group=290),
        ]
        self.assertEqual(dungeon_sources(maps, self.GROUPS, activities, [], []), {})

    def test_a_client_dungeon_needs_no_quest_or_entrance_for_its_card(self):
        instances = {3065: {"name": "The Hall of Thanes", "raid": False}}
        dungeons = {3065: {"name": "The Hall of Thanes", "low": 13, "high": 20, "lfg": 3273}}
        self.assertEqual(
            named_instances({}, {"areatrigger_teleport": []}, instances, dungeons),
            {3065: {"name": "The Hall of Thanes", "low": 13, "high": 20, "lfg": 3273}},
        )


class NpcTest(unittest.TestCase):
    @staticmethod
    def template(entry, flags, kind=0, klass=0, race=0, template=0):
        return {
            "Entry": entry,
            "NpcFlags": flags,
            "TrainerType": kind,
            "TrainerClass": klass,
            "TrainerRace": race,
            "TrainerTemplateId": template,
        }

    @staticmethod
    def taught(entry, spell, level=0, condition=0, skill=0):
        return {"entry": entry, "spell": spell, "reqlevel": level, "reqskillvalue": skill, "condition_id": condition}

    def test_skill_steps(self):
        # Journeyman Alchemy's teaching spell 2280 at 1.60.1.69913: LEARN_SPELL (36), then SKILL_STEP (44) rank 2.
        effects = [
            {"SpellID": "2280", "Effect": "36", "EffectMiscValue_0": "0", "EffectBasePointsF": "25"},
            {"SpellID": "2280", "Effect": "44", "EffectMiscValue_0": "171", "EffectBasePointsF": "2"},
            # CMaNGOS's old Lockpicking line 242 (1809) is no SkillLine; Frost (6, a class line) is no profession.
            {"SpellID": "1809", "Effect": "44", "EffectMiscValue_0": "242", "EffectBasePointsF": "1"},
            {"SpellID": "1", "Effect": "44", "EffectMiscValue_0": "6", "EffectBasePointsF": "1"},
        ]
        lines = [{"ID": "171", "CategoryID": "11"}, {"ID": "129", "CategoryID": "9"}, {"ID": "6", "CategoryID": "7"}]
        self.assertEqual(skill_steps(effects, lines), {2280: (171, 2)})

    def test_roles(self):
        tables = {
            "creature_template": [
                self.template(5497, 16 | 2, klass=8, template=9),  # a mage trainer, spells from a template
                self.template(198, 16, klass=8),  # a starting-area mage trainer
                self.template(5499, 16, kind=2),  # an alchemy trainer: Apprentice and Journeyman
                self.template(1, 16, kind=2),  # a profession trainer with no rank spell
                self.template(2, 16, kind=2),  # ranks of two skills
                self.template(4732, 16, kind=1, race=1),
                self.template(543, 16, kind=3, klass=3),
                self.template(2485, 16, klass=8),  # a portal trainer: spells from level 20 only
                self.template(3, 16, klass=0),  # a weapon master
                self.template(4, 16, klass=4),  # teaches only behind a condition
                self.template(6929, 128 | 1),
                self.template(347, 2048),
                self.template(5, 4),
            ],
            "npc_trainer": [
                self.taught(198, 10, 1),
                self.taught(198, 11, 6),
                self.taught(5499, 2275, 5),
                self.taught(5499, 2280, 10),
                self.taught(5499, 99),
                self.taught(1, 99),
                self.taught(2, 2275),
                self.taught(2, 2372),
                self.taught(4732, 33389, 40),
                self.taught(543, 20),
                self.taught(2485, 32, 20),
                self.taught(2485, 33, 40),
                self.taught(3, 21),
                self.taught(4, 22, 10, condition=7),
            ],
            "npc_trainer_template": [self.taught(9, 30, 60), self.taught(9, 31, 1)],
            "battlemaster_entry": [{"entry": 347, "bg_template": 1}],
        }
        steps = {2275: (171, 1), 2280: (171, 2), 2372: (182, 1)}
        self.assertEqual(
            roles(tables, steps, trainer_spells(tables)),
            {
                198: {"class": 8, "upto": 6},
                347: {"bg": 1},
                543: {"pet": True},
                4732: {"riding": True, "race": 1},
                2485: {"class": 8, "upto": 40, "from": 20},
                5497: {"class": 8, "upto": 60},
                5499: {"skill": 171, "ranks": [1, 2]},
                6929: {"inn": True},
            },
        )

    def test_professions(self):
        # Two alchemy trainers who ask differently for Journeyman, a Journeyman-only one, and a cooking trainer; a
        # recipe (99) is no rank, and a class trainer's spells are not a profession's.
        tables = {
            "creature_template": [
                self.template(1, 16, kind=2),
                self.template(2, 16, kind=2),
                self.template(3, 16, kind=2),
                self.template(4, 16, kind=2, template=9),
                self.template(5, 16, klass=8),
            ],
            "npc_trainer": [
                self.taught(1, 2275, 5),
                self.taught(1, 2280, 10, skill=50),
                self.taught(1, 99, 1),
                self.taught(2, 2280, 12, skill=40),
                self.taught(3, 2280, 10, skill=50),
                self.taught(5, 2275, 5),
            ],
            "npc_trainer_template": [self.taught(9, 2551, 5)],
            "battlemaster_entry": [],
        }
        steps = {2275: (171, 1), 2280: (171, 2), 2551: (185, 1)}
        spells = trainer_spells(tables)
        npcs = roles(tables, steps, spells)
        self.assertEqual([npcs[e].get("ranks") for e in (1, 2, 4)], [[1, 2], [2], [1]])
        lines = [
            {"ID": "171", "CategoryID": "11", "DisplayName_lang": "Alchemy"},
            {"ID": "185", "CategoryID": "9", "DisplayName_lang": "Cooking"},
        ]
        counts = Counter()
        self.assertEqual(
            professions(npcs, steps, spells, lines, counts),
            {
                171: {
                    "name": "Alchemy",
                    "ranks": [{"rank": 1, "level": 5, "skill": 0}, {"rank": 2, "level": 12, "skill": 50}],
                },
                185: {"name": "Cooking", "secondary": True, "ranks": [{"rank": 1, "level": 5, "skill": 0}]},
            },
        )
        self.assertEqual(counts["profession ranks asked differently"], 2)

    def test_reaction(self):
        # FactionTemplate.EnemyGroup at 1.60.1.69913: 12 Stormwind 4, 85 Orgrimmar 2, 120 Booty Bay 0; 12 and 10
        # add bit 8 (monsters); 1 is hostile to every player. A template the DB2 lacks has no side.
        self.assertEqual(
            [reaction(r and {"EnemyGroup": r}) for r in ("4", "2", "0", "12", "10", "1", None)],
            [1, 2, 3, 1, 2, 0, 0],
        )


class QuestPlaceTest(unittest.TestCase):
    def spawn(self, kind):
        return {"entry": (kind, 823), "name": "Deputy Willem", "options": [(1.0, 0, 1429, (0.48171, 0.42939))]}

    def test_an_npc_giver_keeps_its_creature_entry(self):
        self.assertEqual(
            quest_place(self.spawn("creature"), {1429}, None, lambda _: set()),
            {"map": 1429, "x": 0.4817, "y": 0.4294, "name": "Deputy Willem", "npc": 823},
        )

    def test_an_object_has_no_npc(self):
        self.assertNotIn("npc", quest_place(self.spawn("gameobject"), {1429}, None, lambda _: set()))

    def test_nalpak_uses_terrain_area_instead_of_the_smallest_rectangle(self):
        # Pinned CMaNGOS spawn 14989 and client UiMapAssignment rectangles. MCNK (13,7) in Kalimdor
        # tile (35,33), root ADT 785560, names area 17 (The Barrens), despite the Durotar overlap.
        rows = []
        for ui_map, bounds in [
            (1411, (-1716.666626, -7249.999512, -1e6, 1808.333252, -1962.499878, 1e6)),
            (1413, (-5143.75, -7510.416504, -1e6, 1612.499878, 2622.916504, 1e6)),
        ]:
            row = GeometryTest.row(ui_map, 1, bounds)
            row.update(OrderIndex="0", UiMin_0="0", UiMin_1="0", UiMax_0="1", UiMax_1="1")
            rows.append(row)
        spawn = {
            "entry": ("creature", 5767),
            "name": "Nalpak",
            "at": (1, -796.8, -2037.08),
            "options": options_at(rows, -796.8, -2037.08, 96.8029),
        }
        self.assertEqual(spawn["options"][0][2], 1411)
        resolver = SpawnAreas([], [], {17: {1413}}, {})
        resolver.tiles = lambda _: {(35, 33): 785560}
        resolver.cells = lambda _: {(13, 7): 17}
        self.assertEqual(
            quest_place(spawn, set(), None, resolver),
            {"map": 1413, "x": 0.4599, "y": 0.3566, "name": "Nalpak", "npc": 5767},
        )
        resolver.cells = lambda _: {(13, 7): 999}
        self.assertIsNone(quest_place(spawn, set(), None, resolver))
        resolver.cells = lambda _: {(13, 7): 18}
        resolver.parents[18] = 17
        self.assertEqual(quest_place(spawn, set(), None, resolver)["map"], 1413)
        # Established zone hints still work; a missing tile never becomes a guessed outdoor point.
        self.assertEqual(quest_place(spawn, {1413}, None, lambda _: set())["map"], 1413)
        resolver.tiles = lambda _: {}
        self.assertIsNone(quest_place(spawn, set(), None, resolver))

    def test_capital_rectangle_keeps_indoor_givers_off_the_terrain_below(self):
        resolver = SpawnAreas([], [{"ID": "1497", "ParentAreaID": "0", "Flags_0": "256"}], {1497: {1458}}, {})
        spawn = self.spawn("creature")
        spawn["options"] = [(1, 0, 1458, (0.5, 0.5)), (2, 0, 1420, (0.6, 0.6))]
        self.assertEqual(quest_place(spawn, set(), None, resolver)["map"], 1458)
        # Two remaining candidate maps are still ambiguous and must never become a destination.
        self.assertIsNone(quest_place(spawn, set(), None, lambda _: {1458, 1420}))

    def test_client_terrain_cell_headers_and_truncation(self):
        body = bytearray(128)
        struct.pack_into("<3I", body, 0, 0, 13, 7)
        struct.pack_into("<I", body, 52, 17)
        data = struct.pack("<4sI", b"KNCM", len(body)) + body
        self.assertEqual(terrain_cells(data), {(13, 7): 17})
        for broken in (data[:-1], data[:4], data + data):
            with self.assertRaises(ValueError):
                terrain_cells(broken)


class OverlayTest(unittest.TestCase):
    MAPS = [{"ID": "1439", "Type": "3"}, {"ID": "1414", "Type": "2"}]
    ART = [
        {"UiMapID": "1439", "UiMapArtID": "2171", "PhaseID": "0"},
        {"UiMapID": "1414", "UiMapArtID": "2171", "PhaseID": "0"},
    ]
    AREAS = [
        {"ID": "447", "AreaName_lang": "Ameth'Aran", "ExplorationLevel": "11"},
        {"ID": "442", "AreaName_lang": "Auberdine", "ExplorationLevel": "12"},
        {"ID": "616", "AreaName_lang": "Mount Hyjal", "ExplorationLevel": "0"},
    ]

    @staticmethod
    def row(overlay, area, offset, size=(256, 256), hit=(350, 420, 395, 460), condition=0):
        keys = ("HitRectTop", "HitRectBottom", "HitRectLeft", "HitRectRight")
        row = {"ID": str(overlay), "UiMapArtID": "2171", "AreaID_0": str(area), "PlayerConditionID": str(condition)}
        row.update(
            OffsetX=str(offset[0]), OffsetY=str(offset[1]), TextureWidth=str(size[0]), TextureHeight=str(size[1])
        )
        row.update(zip(keys, map(str, hit), strict=True))
        return row

    def test_darkshore_overlay_matches_the_probe(self):
        # WorldMapOverlay 5385 at 1.60.1.69913; the probe's GetExploredMapTextures(1439) gave offset 324, 306 and this
        # hit rectangle. The Kalimdor map shares the art but is no zone map.
        self.assertEqual(
            overlays(self.MAPS, self.ART, [self.row(5385, 447, (324, 306))], self.AREAS),
            {1439: [{"area": 447, "name": "Ameth'Aran", "level": 11, "ox": 324, "oy": 306, "x": 0.4266, "y": 0.5763}]},
        )

    def test_unknowable_or_unsuggestable_overlays_left_out(self):
        rows = [
            self.row(1, 616, (10, 10)),  # ExplorationLevel 0
            self.row(2, 447, (20, 20), size=(0, 0)),  # no texture: never returned as explored
            self.row(3, 447, (30, 30), condition=5),  # drawn only under a condition
            self.row(4, 999, (40, 40)),  # no AreaTable row
            self.row(5, 447, (50, 50)),  # shares its offset with 6
            self.row(6, 442, (50, 50)),
        ]
        self.assertEqual(overlays(self.MAPS, self.ART, rows, self.AREAS), {})


class FlightMastersTest(unittest.TestCase):
    @staticmethod
    def node(node, name="Lakeshire, Redridge", continent=0, flags=3, mounts=(1, 1), conditions=(0, 0)):
        return {
            "ID": str(node),
            "Name_lang": name,
            "ContinentID": str(continent),
            "Pos_0": "10",
            "Pos_1": "20",
            "Flags": str(flags),
            "ConditionID": str(conditions[0]),
            "VisibilityConditionID": str(conditions[1]),
            "MountCreatureID_0": str(mounts[0]),
            "MountCreatureID_1": str(mounts[1]),
        }

    def test_filter_mirrors_shortest_path(self):
        rows = [
            self.node(1),
            self.node(2, flags=1024),
            self.node(3275, flags=0, mounts=(0, 5)),
            self.node(4, continent=530),
            self.node(5, name="zzOLD Lakeshire"),
            self.node(6, name="Quest - Test"),
            self.node(7, conditions=(9, 0)),
            self.node(8, conditions=(0, 9)),
            self.node(9, mounts=(0, 0)),
            self.node(62),
        ]
        self.assertEqual([n[0] for n in flight_masters(rows)], [1, 3275])
        self.assertEqual(flight_masters(rows[:1]), [(1, 0, 10.0, 20.0, "Lakeshire, Redridge")])


class TownAreasTest(unittest.TestCase):
    # Two zone maps share one art; only a map with a `centres` rectangle ships.
    CENTRES = {1439: {"name": "Darkshore"}, 1440: {"name": "Ashenvale"}}
    ART = [
        {"UiMapID": "1439", "UiMapArtID": "2171", "PhaseID": "0"},
        {"UiMapID": "1440", "UiMapArtID": "2171", "PhaseID": "0"},
    ]
    AREAS = [
        {"ID": "447", "AreaName_lang": "Ameth'Aran"},
        {"ID": "442", "AreaName_lang": "Auberdine"},
        {"ID": "616", "AreaName_lang": ""},
    ]

    @staticmethod
    def row(overlay, area, offset, size=(256, 256), hit=(350, 420, 395, 460)):
        row = {"ID": str(overlay), "UiMapArtID": "2171", "AreaID_0": str(area)}
        row.update(
            OffsetX=str(offset[0]), OffsetY=str(offset[1]), TextureWidth=str(size[0]), TextureHeight=str(size[1])
        )
        keys = ("HitRectLeft", "HitRectTop", "HitRectRight", "HitRectBottom")
        row.update(dict(zip(keys, map(str, hit), strict=True)))
        return row

    def test_rectangles_and_the_hit_centre(self):
        # Offset 250, 150 with a 256 x 256 texture on the 1002 x 668 canvas; the hit rectangle holds the centre
        # (350, 420, 395, 460). Both maps sharing the art get the area.
        towns, names = town_areas(self.CENTRES, self.ART, [self.row(1, 442, (250, 150))], self.AREAS)
        entry = {"area": 442, "x0": 0.2495, "y0": 0.2246, "x1": 0.505, "y1": 0.6078, "cx": 0.3718, "cy": 0.6587}
        self.assertEqual(towns, {1439: [entry], 1440: [entry]})
        self.assertEqual(names, {442: "Auberdine"})

    def test_a_rect_with_no_hit_takes_the_texture_centre(self):
        towns, _ = town_areas(self.CENTRES, self.ART, [self.row(1, 442, (250, 150), hit=(0, 0, 0, 0))], self.AREAS)
        self.assertEqual((towns[1439][0]["cx"], towns[1439][0]["cy"]), (0.3772, 0.4162))

    def test_unnamed_sizeless_and_unplaced_left_out(self):
        rows = [
            self.row(1, 616, (10, 10)),  # no area name
            self.row(2, 442, (20, 20), size=(0, 0)),  # no texture: never revealed
            self.row(3, 999, (30, 30)),  # no AreaTable row
        ]
        self.assertEqual(town_areas(self.CENTRES, self.ART, rows, self.AREAS), ({}, {}))
        world = [{"UiMapID": "1414", "UiMapArtID": "2172", "PhaseID": "0"}]
        row = self.row(4, 447, (40, 40))
        row["UiMapArtID"] = "2172"
        self.assertEqual(town_areas(self.CENTRES, world, [row], self.AREAS), ({}, {}))


class SpawnHeightsTest(unittest.TestCase):
    @staticmethod
    def spawn(kind, entry, x, y, z):
        return {"entry": (kind, entry), "at": (0, x, y), "z": z}

    def test_only_an_entity_with_one_spawn_keeps_its_height(self):
        single = self.spawn("creature", 820, 10, 20, 95.8)
        twice = [self.spawn("creature", 821, 30, 40, 12.2), self.spawn("creature", 821, 31, 41, 13.0)]
        locations = {
            ("creature", "questrelation"): {1: [single, twice[0]], 2: [single, twice[1]]},
            ("gameobject", "questrelation"): {3: [self.spawn("gameobject", 9, 50, 60, -3.6)]},
        }
        role_found = {
            900: [self.spawn("creature", 900, 70, 80, 7.5)],
            901: [self.spawn("creature", 901, 32, 42, 14.0), self.spawn("creature", 901, 33, 43, 15.0)],
        }
        self.assertEqual(
            spawn_heights(locations, role_found),
            {"npc": {820: 96, 900: 8}, "object": {9: -4}},
        )

    def test_the_same_spawn_under_two_quests_is_still_one(self):
        spawn = self.spawn("creature", 197, 10, 20, 82.4)
        heights = spawn_heights({("creature", "questrelation"): {1: [spawn], 2: [spawn]}}, {})
        self.assertEqual(heights, {"npc": {197: 82}, "object": {}})


def quest_row(**fields):
    columns = ("ReqCreatureOrGOId", "ReqCreatureOrGOCount", "ReqItemId", "ReqItemCount")
    row = {f"{column}{i}": 0 for column in columns for i in range(1, 5)}
    row.update(SrcItemId=0, SpecialFlags=0, LimitTime=0, QuestLevel=10, RewMoneyMaxLevel=0)
    row.update(fields)
    return row


def zone_map(ui_map, region):
    row = {f"Region_{i}": v for i, v in enumerate(region)}
    row.update(UiMin_0="0", UiMin_1="0", UiMax_0="1", UiMax_1="1", OrderIndex="0", UiMapID=str(ui_map))
    return row


class ObjectiveTest(unittest.TestCase):
    # Two zone maps side by side, each 1000 yd square; map x runs against world y, map y against world x.
    WORLD = {0: [zone_map(1429, (0, 0, -500, 1000, 1000, 500)), zone_map(1436, (0, -1000, -500, 1000, 0, 500))]}

    def spawns(self, *points):
        return [{"options": options_at(self.WORLD[0], x, y), "at": (0, x, y)} for x, y in points]

    def test_slots(self):
        # A kill, an item the quest gives at pickup (a delivery, done at the turn-in), a collect, and an explore.
        row = quest_row(ReqCreatureOrGOId1=6, ReqCreatureOrGOCount1=10, ReqItemId1=50, ReqItemCount1=1, SrcItemId=50)
        row.update(ReqItemId2=60, ReqItemCount2=8)
        self.assertEqual(objectives(row, False), {0: 10, 5: 8})
        self.assertEqual(objectives(row, True), {0: 10, 5: 8, EXPLORE: 1})
        self.assertEqual(objectives(quest_row(), False), {})

    def test_xp_follows_the_core(self):
        # Quest::XPValue: RewMoneyMaxLevel / 0.6 rounded up. Kobold Camp Cleanup gives 170; Wanted: Gath'Ilzogg 2650.
        self.assertEqual(full_xp(quest_row(QuestLevel=2, RewMoneyMaxLevel=102)), 170)
        self.assertEqual(full_xp(quest_row(QuestLevel=26, RewMoneyMaxLevel=1590)), 2650)
        self.assertEqual(full_xp(quest_row(QuestLevel=1, RewMoneyMaxLevel=1)), 2)
        for level, money in ((-1, 600), (0, 600), (61, 600), (10, 0)):
            self.assertIsNone(full_xp(quest_row(QuestLevel=level, RewMoneyMaxLevel=money)))

    def test_flags(self):
        self.assertEqual(quest_flags(quest_row(SpecialFlags=2), False), {"event": True})
        self.assertEqual(quest_flags(quest_row(SpecialFlags=2), True), {}, "an area trigger explores")
        self.assertEqual(quest_flags(quest_row(LimitTime=900), False), {"timed": 900})

    def test_a_shape_point_is_inside_it_or_one_of_its_vertices(self):
        square = [(0, 0), (100, 0), (100, 100), (0, 100)]
        self.assertEqual(shape_area(square), ((50, 50), 71))
        # A C: the vertex mean lies in the gap, so the vertex nearest it stands in.
        c = [(0, 0), (100, 0), (100, 20), (20, 20), (20, 80), (100, 80), (100, 100), (0, 100)]
        self.assertFalse(inside((57.5, 50), c))
        self.assertIn(shape_area(c)[0], c)
        for line in ([(5, 5)], [(0, 0), (10, 0)]):
            self.assertIn(shape_area(line)[0], line)

    def test_unknown_objindex_values_dropped(self):
        indices = (-1, 0, 4, 9, 10, 11, 12, 13, 16)
        tables = {
            "quest_poi": [
                {"questId": 1, "poiId": i, "objIndex": o, "mapId": 0, "mapAreaId": 0} for i, o in enumerate(indices)
            ],
            "quest_poi_points": [{"questId": 1, "poiId": i, "x": 5, "y": 5} for i in range(len(indices))],
        }
        self.assertEqual([slot for slot, _, _, _ in quest_shapes(tables)[1]], [0, 4, EXPLORE])

    def test_a_spawn_area_is_a_real_spawn(self):
        # Two camps 400 yd apart, and a spawn on the next map; the bigger camp first, at its middle spawn.
        found = self.spawns((100, 100), (130, 100), (160, 110), (500, 500), (520, 500), (500, -300))
        areas = spawn_areas(found, 1429)
        self.assertEqual([a[:2] for a in areas], [found[1]["options"][0][3], found[3]["options"][0][3]])
        spread = self.spawns(*((i * 150, 900 - i * 150) for i in range(6)))
        self.assertEqual(len(spawn_areas(spread, 1429)), AREAS)

    def test_objective_areas(self):
        square = [(100, 100), (200, 100), (200, 200), (100, 200)]
        shapes = [(0, 0, square, 0)] * 5 + [(4, 0, [(x, y - 700) for x, y in square], 0), (7, 0, square, 0)]
        found = {0: [], 4: [], 5: self.spawns((800, 800)), 6: []}
        areas = objective_areas({0: 10, 4: 1, 5: 2, 6: 1}, shapes, found, self.WORLD, {1429}, 1429, {})
        # Slot 0: its shape, at most AREAS times; slot 4: its shape on the next map, which it names; slot 5: its spawn;
        # slot 6 has neither; slot 7's shape is no objective of the quest's.
        self.assertEqual(areas, [[0, 850, 850, 71]] * AREAS + [[4, 550, 850, 71, 1436], [5, 200, 200, 0]])

    def test_an_area_is_on_the_quests_zone_then_the_map_blizzard_names(self):
        # 1430 spans both zones, so it is never the smallest map holding a point.
        world = {0: [*self.WORLD[0], zone_map(1430, (0, -1000, -500, 1000, 1000, 500))]}
        square = [(100, 100), (200, 100), (200, 200), (100, 200)]
        shapes = [(0, 0, square, 30), (4, 0, [(x, y - 700) for x, y in square], 34)]
        slots = {0: 1, 4: 1}
        # Filed under a subzone with no map: the quest's zone still holds slot 0, whatever map its shape names.
        self.assertEqual(
            objective_areas(slots, shapes, {}, world, set(), 1429, {30: {1430}, 34: {1430}}),
            [[0, 850, 850, 71], [4, 775, 850, 71, 1430]],
        )
        # A shape whose WorldMapArea is unknown goes on the smallest map that holds it.
        self.assertEqual(objective_areas(slots, shapes, {}, world, set(), 1429, {})[1], [4, 550, 850, 71, 1436])


class ShippedTest(unittest.TestCase):
    def test_roles_ship_without_inns(self):
        roles_ = {1: {"inn": True}, 2: {"bg": 3, "inn": True}, 3: {"class": 8, "upto": 60}}
        self.assertEqual(shipped_roles(roles_), {2: {"bg": 3}, 3: {"class": 8, "upto": 60}})

    def test_geometry_ships_no_places(self):
        text = OUTPUT.read_text(encoding="utf-8")
        for name in ("townAnchors", "hubs", "npcs", "skills", "factions"):
            self.assertNotIn(f"\t{name} = {{", text)
        self.assertNotIn("place = {", text)
        self.assertIn("\ttowns = {", text)
        self.assertIn("\tareaNames = {", text)


class LuaTest(unittest.TestCase):
    def test_integer_keys(self):
        self.assertEqual(lua({0: 10, 16: 1}), "{ [0] = 10, [16] = 1 }")
        self.assertEqual(lua({"a": [1, 2]}), "{ a = { 1, 2 } }")


if __name__ == "__main__":
    unittest.main()
