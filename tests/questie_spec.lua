-- Integration contract: canonical provider catalogue, live policy and startup/failure behaviour.
local harness = dofile("tests/harness.lua")
local checks = 0
local function equal(actual, expected, label)
	checks = checks + 1
	assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function Fake()
	return {
		quests = {
			[900001] = {
				name = "Provider-only quest",
				questLevel = 20,
				requiredLevel = 18,
				startedBy = { { 197 } },
				finishedBy = { { 197 } },
				zoneOrSort = 12,
				objectives = { { { 800, nil, 0 } } },
			},
			[900002] = {
				name = "Collect",
				questLevel = 19,
				requiredLevel = 17,
				startedBy = { { 197 } },
				zoneOrSort = 12,
				objectives = { nil, nil, { { 700, nil, 4 } } },
			},
		},
		npcs = {
			[197] = { name = "Giver", spawns = { [12] = { { 49, 42 } } }, zoneID = 12 },
			[800] = { name = "Enemy", spawns = { [12] = { { 50, 50 }, { 50.1, 50.1 } } } },
		},
		items = { [700] = { npcDrops = { 800 } } },
		objects = {},
		zones = { area = { [12] = 1429 } },
	}
end
local function Policy(h, available)
	h.G.Questie = { API = {
		isReady = true,
		RegisterOnReady = function(fn)
			fn()
		end,
	} }
	h.G.QuestieLoader = {
		ImportModule = function()
			return { IsDoable = available or function()
				return true
			end }
		end,
	}
end
-- #739: QuestieDB 1.1.0 stopped listing object 423901 among item 215824's drops, but the quest's own start object
-- and collected item still name both. A book is read from those authoritative quest records, not from the item's
-- drop table, so it does not vanish when that table loses the link.
do
	local noDrop = Fake()
	noDrop.npcs[211033] = { name = "Garion Wendell", spawns = { [12] = { { 49, 42 } } }, zoneID = 12 }
	noDrop.objects[423901] = { name = "Library Book", spawns = { [12] = { { 50, 50 } } }, zoneID = 12 }
	noDrop.items[215824] = { name = "A Ludite's Guide to Caring for Your Demonic Pet" }
	noDrop.quests[900006] = {
		name = "A Ludite's Guide to Caring for Your Demonic Pet",
		questLevel = 35,
		requiredLevel = 1,
		startedBy = { nil, { 423901 } },
		finishedBy = { { 211033 } },
		zoneOrSort = 12,
		objectives = { nil, nil, { { 215824, nil, 0 } } },
	}
	local bookLoad = harness.load({
		questiedb = noDrop,
		setup = function(loaded)
			-- Old code asked the item's drop helper; QuestieDB 1.1.0 answers nil for this item.
			loaded.G.LibQuestieDB.Item.objectDrops = function()
				return nil
			end
		end,
	})
	equal(bookLoad.ns.QuestieStatus.state, "questie", "book without a drop link: provider ready")
	local found
	for _, book in ipairs(bookLoad.ns.Data.books or {}) do
		found = book.id == 900006 and book or found
	end
	equal(found ~= nil, true, "book without a drop link: read from its own start object and collected item")
	equal(found and found.items[1], 215824, "book without a drop link: the collected item")
	equal(found and found.spots[1] and found.spots[1].map, 1429, "book without a drop link: the start object's spawn")
	equal(found and found.finish and found.finish.npc, 211033, "book without a drop link: the librarian takes it")
	equal(#bookLoad.errors, 0, "book without a drop link: errors\n" .. table.concat(bookLoad.errors, "\n"))
end
for _, case in ipairs({
	{ false, "QUESTIE_ABSENT" },
	{ { contract = 5 }, "QUESTIE_CONTRACT" },
	{ { flavor = "Vanilla" }, "QUESTIE_FLAVOUR" },
	{ { missing = "questLevel" }, "QUESTIE_FIELD" },
	{ { noZones = true }, "QUESTIE_ZONES" },
}) do
	local h = harness.load({ questiedb = case[1] })
	equal(#h.errors, 0, case[2] .. " errors")
	equal(h.ns.QuestieStatus.state, "unavailable", case[2] .. " state")
	equal(next(h.ns.Data.quests), nil, case[2] .. " no stale fallback")
end
-- The guide asks for contract 6 by its own name, once. A QuestieDB from before contract 6 has no GetLibQuestieDB and
-- serves the global; a refusal leaves the catalogue unavailable with the contract's reason, and neither errors.
do
	local asked = harness.load({ questiedb = Fake() })
	equal(asked.questieAsked and asked.questieAsked.contract, 6, "asks QuestieDB for contract 6")
	equal(asked.questieAsked and asked.questieAsked.addon, "AdventureGuideForever", "names itself")
	equal(asked.ns.LibQuestieDB, asked.G.LibQuestieDB, "the library the call returned")
	local legacy = Fake()
	legacy.legacy = true
	local old = harness.load({ questiedb = legacy })
	equal(old.G.GetLibQuestieDB, nil, "legacy: no GetLibQuestieDB")
	equal(#old.errors, 0, "legacy: errors")
	equal(old.ns.LibQuestieDB, old.G.LibQuestieDB, "legacy: reads the global")
	equal(old.ns.QuestieStatus.state, "questie", "legacy: the catalogue loads")
	local refusing = Fake()
	refusing.contract = 5
	local refused = harness.load({ questiedb = refusing })
	equal(#refused.errors, 0, "refused: errors")
	equal(refused.ns.LibQuestieDB, nil, "refused: no library, and the global is not read instead")
	equal(refused.ns.QuestieStatus.reason, refused.ns.L.QUESTIE_CONTRACT, "refused: says the contract is why")
end
-- QuestieDB is another addon, so its support modules are read through the shape its contract documents. An install
-- that lacks part of that shape, or throws, leaves the catalogue unavailable with one plain reason, and a dungeon
-- card reading its entrance never errors.
local function Broken(change)
	local broken = harness.load({
		questiedb = Fake(),
		setup = function(loaded)
			change(loaded.G.LibQuestieDB)
		end,
	})
	equal(#broken.errors, 0, "off-contract QuestieDB: load errors")
	equal(broken.ns.QuestieStatus.state, "unavailable", "off-contract QuestieDB: state")
	equal(broken.ns.QuestieStatus.reason, broken.ns.L.QUESTIE_ZONES, "off-contract QuestieDB: reason")
	local ok, point = pcall(broken.ns.DungeonEntrance, 36)
	equal(ok, true, "off-contract QuestieDB: a dungeon card's entrance read does not error")
	equal(point, nil, "off-contract QuestieDB: no dungeon entrance")
end
for _, change in ipairs({
	function(lib)
		lib.Support = nil
	end,
	function(lib)
		lib.Support.Get = nil
	end,
	function(lib)
		lib.Support.Get = function()
			return true
		end
	end,
	function(lib)
		lib.Support.Get = function()
			error("off contract")
		end
	end,
}) do
	Broken(change)
end
-- QuestieDB's quest XP is optional: a support module that cannot be read costs the XP, never the catalogue.
do
	local unreadable = harness.load({
		questiedb = Fake(),
		setup = function(loaded)
			local get = loaded.G.LibQuestieDB.Support.Get
			loaded.G.LibQuestieDB.Support.Get = function(name)
				if name == "QuestXP" then
					return true
				end
				return get(name)
			end
		end,
	})
	equal(#unreadable.errors, 0, "unreadable QuestXP: errors")
	equal(unreadable.ns.QuestieStatus.state, "questie", "unreadable QuestXP: the catalogue lands")
	equal(unreadable.ns.Data.quests[900001] ~= nil, true, "unreadable QuestXP: its quests are read")
end
local h = harness.load({ questiedb = Fake(), setup = Policy })
equal(#h.errors, 0, "build errors")
equal(h.ns.QuestieStatus.state, "questie", "provider ready")
equal(h.ns.Data.quests[7], nil, "bundled-only quest absent")
local q = h.ns.Data.quests[900001]
equal(q.title, "Provider-only quest", "new quest imported")
equal(q.start.npc, 197, "new quest giver")
equal(q.start.z, h.ns.Data.heights.npc[197], "a giver with one spawn carries its bundled height")
equal(q.need[0], 0, "zero icon does not erase an objective")
equal(q.obj[1][5], 1429, "provider objective map")
equal(q.obj[1][2], 500, "provider spawn")
equal(h.ns.Data.quests[900002].need[4], 0, "icon override is not an item count")
equal(h.ns.Data.quests[900002].obj[1][2], 500, "item drop location")
-- Only a single spawn can carry a height: a stop at an NPC or object with several cannot say which one it means.
do
	local heights = Fake()
	heights.quests[900004] = {
		name = "Object giver",
		questLevel = 10,
		requiredLevel = 1,
		startedBy = { nil, { 31 } },
		zoneOrSort = 12,
	}
	heights.quests[900005] = {
		name = "Two spots",
		questLevel = 10,
		requiredLevel = 1,
		startedBy = { { 198 } },
		zoneOrSort = 12,
	}
	heights.objects[31] = { name = "Chest", spawns = { [12] = { { 49, 42 } } }, zoneID = 12 }
	heights.npcs[198] = { name = "Two spots", spawns = { [12] = { { 48, 42 }, { 50, 44 } } }, zoneID = 12 }
	local placed = harness.load({ questiedb = heights, setup = Policy })
	local object = placed.ns.Data.quests[900004].start
	equal(object.z, placed.ns.Data.heights.object[31], "an object with one spawn carries its bundled height")
	equal(object.npc, nil, "an object is no NPC")
	equal(placed.ns.Data.quests[900005].start.z, nil, "two spawns carry no height")
end
-- A quest both sides take is placed at a giver friendly to the player's side, not the lowest map's (a hostile city).
-- A quest only the other side's giver starts keeps that place.
do
	local fake = Fake()
	fake.zones.area[25] = 1450
	fake.zones.area[26] = 1454
	fake.zones.area[27] = 1455
	fake.npcs[230317] = {
		name = "Mokvar",
		spawns = { [26] = { { 50, 50 } } },
		zoneID = 26,
		friendlyToFaction = "H",
	}
	fake.npcs[230319] = {
		name = "Deliana",
		spawns = { [27] = { { 50, 50 } } },
		zoneID = 27,
		friendlyToFaction = "A",
	}
	fake.quests[900010] = {
		name = "Both sides",
		questLevel = 10,
		requiredLevel = 1,
		startedBy = { { 230317, 230319 } },
		finishedBy = { { 230317, 230319 } },
		zoneOrSort = 25,
	}
	fake.quests[900011] = {
		name = "Horde only",
		questLevel = 10,
		requiredLevel = 1,
		startedBy = { { 230317 } },
		zoneOrSort = 25,
	}
	for _, side in ipairs({ { "Alliance", "Deliana" }, { "Horde", "Mokvar" } }) do
		local sided = harness.load({
			questiedb = fake,
			setup = function(loaded)
				Policy(loaded)
				loaded.G.UnitFactionGroup = function()
					return side[1], side[1]
				end
			end,
		})
		equal(#sided.errors, 0, side[1] .. " giver side: errors")
		local quest = sided.ns.Data.quests[900010]
		equal(quest.start.name, side[2], side[1] .. " starts at its own side's giver")
		equal(quest.finish.name, side[2], side[1] .. " finishes at its own side's giver")
		equal(sided.ns.Data.quests[900011].start.name, "Mokvar", side[1] .. " keeps a place only the other side offers")
	end
end
-- A QuestieDB without NPC levels still builds: only the spots' level weighting (#152) is lost.
do
	local fake = Fake()
	fake.missing = "minLevel"
	local plain = harness.load({ questiedb = fake, setup = Policy })
	equal(#plain.errors, 0, "no minLevel: errors")
	equal(plain.ns.QuestieStatus.state, "questie", "no minLevel: provider ready")
	equal(plain.ns.Data.quests[900001].obj[1][6], nil, "no minLevel: no spot level")
	equal(plain.ns.Data.quests[900001].obj[1][2], 500, "no minLevel: the spot is still placed")
end
local player = h.ns.State.Player()
player.level = 20
local Model = h.ns.Model
equal(Model.Eligible(h.ns.Data, player, {}, {}, 900001), true, "canonical quest eligible")
-- The provider's zero icon must produce pickup -> work -> hand-in, never a delivery shortcut.
local replay = harness.load({
	questiedb = Fake(),
	setup = Policy,
	player = { level = 20, map = 1429, x = 0.49, y = 0.42 },
})
local picked, worked, returned
for index, step in ipairs(replay.ns.Route().steps) do
	for _, id in ipairs(step.pickups or {}) do
		if id == 900001 then
			picked = index
		end
	end
	for _, objective in ipairs(step.objectives or {}) do
		if objective.id == 900001 then
			worked = index
		end
	end
	for _, id in ipairs(step.handins or {}) do
		if id == 900001 then
			returned = index
		end
	end
end
equal(picked ~= nil and worked ~= nil and returned ~= nil, true, "provider route includes all three actions")
equal(picked < worked and worked < returned, true, "provider route cannot hand in before doing the work")
local replaySteps = replay.ns.Route().steps
equal(replaySteps[picked].z, replay.ns.Data.heights.npc[197], "a pickup town carries its giver's height")
equal(replaySteps[returned].z, replay.ns.Data.heights.npc[197], "a hand-in town carries its giver's height")
equal(replaySteps[worked].z, nil, "an objective area over many spawns carries no height")
-- Two quests need the same creature: one kills it, one loots it. One build asks QuestieDB for its spawns once, and
-- for the looted item's droppers once, however many quests share them.
local shared = Fake()
shared.quests[900003] = {
	name = "Collect again",
	questLevel = 19,
	requiredLevel = 17,
	startedBy = { { 197 } },
	zoneOrSort = 12,
	objectives = { nil, nil, { { 700, nil, 2 } } },
}
local spawnReads, dropReads = 0, 0
local once = harness.load({
	questiedb = shared,
	setup = function(loaded)
		Policy(loaded)
		local lib = loaded.G.LibQuestieDB
		local npc, item = lib.Npc.GetAll, lib.Item.GetAll
		lib.Npc.GetAll = function(id, keys)
			spawnReads = spawnReads + (id == 800 and keys[1] == "spawns" and 1 or 0)
			return npc(id, keys)
		end
		lib.Item.GetAll = function(id, keys)
			dropReads = dropReads + (id == 700 and 1 or 0)
			return item(id, keys)
		end
	end,
})
equal(once.ns.QuestieStatus.state, "questie", "shared build ready")
equal(spawnReads, 1, "a creature three quests share is read once a build")
equal(dropReads, 1, "an item two quests collect is read once a build")
for _, id in ipairs({ 900001, 900002, 900003 }) do
	equal(once.ns.Data.quests[id].obj[1][2], 500, "shared spawn still places quest " .. id)
end
-- A quest giver's place and its service flags are one NPC read, and the objective pass takes the giver's spawns
-- rather than asking again: the same creature gives 900014 and is 900014's own objective. A giver tested for the
-- trainer bit shares that same read.
local service = Fake()
service.npcs[900199] = { name = "Giver objective", spawns = { [12] = { { 49, 42 } } }, zoneID = 12 }
service.npcs[900200] = { name = "Class trainer", spawns = { [12] = { { 48, 42 } } }, zoneID = 12, npcFlags = 16 }
service.quests[900014] = {
	name = "Kill the giver",
	questLevel = 20,
	requiredLevel = 18,
	startedBy = { { 900199 } },
	zoneOrSort = 12,
	objectives = { { { 900199, nil, 0 } } },
}
service.quests[900015] = {
	name = "Trainer's task",
	questLevel = 20,
	requiredLevel = 18,
	requiredClasses = 64,
	startedBy = { { 900200 } },
	zoneOrSort = 12,
}
local giverReads, sharedSpawns, trainerReads = 0, 0, 0
local readOnce = harness.load({
	questiedb = service,
	setup = function(loaded)
		Policy(loaded)
		local lib = loaded.G.LibQuestieDB
		local npc = lib.Npc.GetAll
		lib.Npc.GetAll = function(id, keys)
			if id == 900199 then
				giverReads = giverReads + 1
				for _, key in ipairs(keys) do
					sharedSpawns = sharedSpawns + (key == "spawns" and 1 or 0)
				end
			elseif id == 900200 then
				trainerReads = trainerReads + 1
			end
			return npc(id, keys)
		end
	end,
})
equal(readOnce.ns.QuestieStatus.state, "questie", "one-read build ready")
equal(giverReads, 1, "a quest giver's place and service flags are one read")
equal(sharedSpawns, 1, "the objective pass takes the giver's spawns, not a second read")
equal(trainerReads, 1, "a giver tested for the trainer bit is read once")
equal(readOnce.ns.Data.quests[900015].start.trainer, 7, "the shared read still names the class")
-- QuestieDB's own skill, reputation and exclusive gates become the model's fields.
local gated = Fake()
gated.quests[900004] = {
	name = "Gated",
	questLevel = 20,
	requiredLevel = 18,
	startedBy = { { 197 } },
	finishedBy = { { 197 } },
	zoneOrSort = 12,
	requiredSkill = { 197, 230 },
	requiredMinRep = { 576, 3000 },
	availableUntilCompleted = 900006,
	availableStartingWith = 900005,
	exclusiveTo = { 900005 },
}
gated.quests[900005] = {
	name = "Sibling",
	questLevel = 20,
	requiredLevel = 18,
	startedBy = { { 197 } },
	zoneOrSort = 12,
	requiredMaxRep = { 576, 9000 },
	exclusiveTo = { 900004 },
}
gated.quests[900006] = {
	name = "Two factions",
	questLevel = 20,
	requiredLevel = 18,
	startedBy = { { 197 } },
	zoneOrSort = 12,
	requiredMinRep = { 576, 3000 },
	requiredMaxRep = { 21, -6000 },
}
local gates = harness.load({ questiedb = gated, setup = Policy })
equal(gates.ns.QuestieStatus.state, "questie", "gated build ready")
local locked = gates.ns.Data.quests[900004]
equal(locked.availableUntilCompleted, 900006, "build reads the quest whose completion closes this pickup")
equal(locked.availableStartingWith, 900005, "build reads the quest whose taking opens this pickup")
equal(locked.skill.id, 197, "requiredSkill: the line")
equal(locked.skill.value, 230, "requiredSkill: the rank")
equal(locked.rep.faction, 576, "requiredMinRep: the faction")
equal(locked.rep.min, 3000, "requiredMinRep: the value")
equal(locked.rep.max, nil, "a minimum alone leaves no maximum")
equal(gates.ns.Data.quests[900005].rep.max, 9000, "requiredMaxRep: the value")
equal(locked.group, gates.ns.Data.quests[900005].group, "exclusiveTo: one group holds both")
equal(locked.group ~= nil, true, "exclusiveTo: a group id")
equal(gates.ns.Data.quests[900006].start, nil, "two reputation factions leave no pickup")
-- QuestieDB 1.1.13 lists exclusiveTo only on a chain's head. A follower of a mutually exclusive head is closed by
-- the same quests, since taking one closes the head it requires, so it takes the head's mutual links; a one-way link
-- (a breadcrumb closes once its target is taken, never the other way) and a several-way any-of close no follower.
local chains = Fake()
local function Mirrored(id, name, fields)
	local quest = {
		name = name,
		questLevel = 20,
		requiredLevel = 18,
		startedBy = { { 197 } },
		zoneOrSort = 12,
	}
	for key, value in pairs(fields or {}) do
		quest[key] = value
	end
	chains.quests[id] = quest
end
Mirrored(900020, "Head A", { exclusiveTo = { 900021 } })
Mirrored(900021, "Head B", { exclusiveTo = { 900020 } })
Mirrored(900022, "Follower", { preQuestGroup = { 900023 } })
Mirrored(900023, "Middle", { preQuestGroup = { 900020 } })
Mirrored(900024, "Breadcrumb Head", { exclusiveTo = { 900025 } })
Mirrored(900025, "Breadcrumb Target", { breadcrumbForQuestId = 900024 })
Mirrored(900026, "Breadcrumb Follower", { preQuestGroup = { 900024 } })
Mirrored(900027, "Any-of Head", { exclusiveTo = { 900028 } })
Mirrored(900028, "Any-of Sibling", { exclusiveTo = { 900027 } })
Mirrored(900029, "Any-of Follower", { preQuestSingle = { 900027, 900030 } })
Mirrored(900030, "Other Alternative")
-- The walk reads the graph, not the order the ids are walked: 900040 requires 900031 (three links below the mutual
-- pair 900034/900035) and 900036 (a mutual pair itself); the nearer head wins, whichever id was walked first. A head
-- whose links are all one-way passes nothing, so a follower above it reaches the mutual head further up.
Mirrored(900031, "Link One", { preQuestGroup = { 900032 } })
Mirrored(900032, "Link Two", { preQuestGroup = { 900033 } })
Mirrored(900033, "Link Three", { preQuestGroup = { 900034 } })
Mirrored(900034, "Far Head", { exclusiveTo = { 900035 } })
Mirrored(900035, "Far Sibling", { exclusiveTo = { 900034 } })
Mirrored(900036, "Near Head", { exclusiveTo = { 900037 } })
Mirrored(900037, "Near Sibling", { exclusiveTo = { 900036 } })
Mirrored(900040, "Two Branches", { preQuestGroup = { 900031, 900036 } })
Mirrored(900041, "One-way Head", { exclusiveTo = { 900042 }, preQuestGroup = { 900043 } })
Mirrored(900042, "One-way Target")
Mirrored(900043, "Upper Head", { exclusiveTo = { 900044 } })
Mirrored(900044, "Upper Sibling", { exclusiveTo = { 900043 } })
Mirrored(900045, "Above One-way", { preQuestGroup = { 900041 } })
local inherited = harness.load({ questiedb = chains, setup = Policy })
equal(inherited.ns.QuestieStatus.state, "questie", "inherited exclusivity build ready")
local heirs = inherited.ns.Data.quests
equal(heirs[900023].group, heirs[900020].group, "a follower of a head takes its group")
equal(heirs[900022].group, heirs[900020].group, "a follower two links down too")
equal(table.concat(heirs[900023].closedBy or {}, ","), "900021", "the head's mutual sibling closes the follower")
equal(table.concat(heirs[900022].closedBy or {}, ","), "900021", "and every follower behind it")
equal(heirs[900024].group ~= nil, true, "a one-way link still names its own quest's group")
equal(heirs[900026].group, nil, "a follower of a one-way link takes no group")
equal(heirs[900026].closedBy, nil, "nor a closer")
equal(heirs[900027].group ~= nil, true, "a mutual pair is a group")
equal(heirs[900029].group, nil, "an any-of alternative closes no follower")
equal(heirs[900029].closedBy, nil, "nor a closer either")
equal(heirs[900040].group, heirs[900036].group, "the nearest head wins, not a shortcut through another branch")
equal(table.concat(heirs[900040].closedBy or {}, ","), "900037", "the nearer mutual head's sibling closes it")
equal(heirs[900045].group, heirs[900043].group, "a one-way head passes nothing: the mutual head above it is taken")
equal(table.concat(heirs[900045].closedBy or {}, ","), "900044", "and its sibling closes the follower")
equal(heirs[900045].group ~= heirs[900041].group, true, "never the one-way head's own group")
-- A class quest's giver is its class's trainer only when QuestieDB's flags say it trains. A plain giver of the same
-- class quest is never called a trainer, and a flagged trainer still names the quest's single class.
local classes = Fake()
classes.quests[900007] = {
	name = "Plain giver",
	questLevel = 20,
	requiredLevel = 18,
	requiredClasses = 64,
	startedBy = { { 900197 } },
	zoneOrSort = 12,
}
classes.quests[900008] = {
	name = "Flagged trainer",
	questLevel = 20,
	requiredLevel = 18,
	requiredClasses = 64,
	startedBy = { { 900198 } },
	zoneOrSort = 12,
}
classes.npcs[900197] = { name = "Plain giver", spawns = { [12] = { { 48, 42 } } }, zoneID = 12 }
classes.npcs[900198] = { name = "Class trainer", spawns = { [12] = { { 49, 42 } } }, zoneID = 12, npcFlags = 16 }
local classed = harness.load({ questiedb = classes, setup = Policy })
equal(classed.ns.QuestieStatus.state, "questie", "class quest build ready")
equal(classed.ns.Data.quests[900007].start.trainer, nil, "a plain giver is no class trainer")
equal(classed.ns.Data.quests[900008].start.trainer, 7, "QuestieDB's trainer flag names the quest's class")
-- QuestieDB puts a lone prerequisite in preQuestSingle; it is exactly that quest, so the model gets `pre` and can
-- prove the chain's total. Several alternatives stay `preAny`, a group stays `pre`, and both together keep their two
-- meanings: the group all-of and the single any-of.
local prereqs = Fake()
local function Linked(id, single, group)
	prereqs.quests[id] = {
		name = "Linked " .. id,
		questLevel = 20,
		requiredLevel = 18,
		startedBy = { { 197 } },
		zoneOrSort = 12,
		preQuestSingle = single,
		preQuestGroup = group,
	}
end
Linked(900010, { 900001 })
Linked(900011, { 900001, 900002 })
Linked(900012, nil, { 900001 })
Linked(900013, { 900001 }, { 900002 })
Linked(900014)
prereqs.quests[900014].parentQuest = 900010
Linked(94316)
prereqs.quests[94316].startedBy = { { 8379 }, nil, { 264116 } }
prereqs.quests[94316].finishedBy = { { 8379 } }
prereqs.npcs[8379] = { name = "Archmage Xylem", zoneID = 12, spawns = { [12] = { { 48, 42 } } } }
local linked = harness.load({ questiedb = prereqs, setup = Policy })
equal(linked.ns.QuestieStatus.state, "questie", "prerequisite build ready")
equal(linked.ns.Data.quests[900014].pre[1], 900001, "a child needs the prerequisite that unlocked its parent")
equal(linked.ns.Data.quests[94316].start, nil, "the writ has no actionable NPC pickup")
equal(linked.ns.Data.quests[94316].finish.npc, 8379, "Xylem remains the writ destination")
linked.ns.Data.quests[900014].provider = nil
local parentModel, parentData = linked.ns.Model, linked.ns.Data
local beforeParent = { [900001] = true }
equal(parentModel.Eligible(parentData, player, beforeParent, {}, 900014), false, "child waits for parent pickup")
equal(
	parentModel.Eligible(parentData, player, beforeParent, { [900010] = {} }, 900014),
	true,
	"active parent opens child"
)
linked.ns.Data.quests[900010].provider = nil
equal(parentModel.ChainStart(parentData, player, beforeParent, {}, 900014), 900010, "chain search locates the parent")
beforeParent[900010] = true
equal(
	parentModel.Remaining(parentData.quests[900014], 900014, beforeParent, {}),
	false,
	"parent hand-in closes outline"
)
equal(parentModel.PickupClosed(parentData.quests[900014], beforeParent), true, "parent hand-in closes route pickup")
equal(parentModel.Eligible(parentData, player, beforeParent, {}, 900014), false, "parent hand-in closes child")
local lone = linked.ns.Data.quests[900010]
equal(lone.pre and lone.pre[1], 900001, "a lone preQuestSingle is the required quest")
equal(lone.preAny, nil, "a lone preQuestSingle leaves no any-of set")
equal(#linked.ns.Data.quests[900011].preAny, 2, "several preQuestSingle stay alternatives")
equal(linked.ns.Data.quests[900011].pre, nil, "several preQuestSingle leave no all-of set")
equal(linked.ns.Data.quests[900012].pre[1], 900001, "a preQuestGroup stays the all-of set")
equal(linked.ns.Data.quests[900012].preAny, nil, "a preQuestGroup alone leaves no any-of set")
equal(linked.ns.Data.quests[900013].pre[1], 900002, "both fields: the group is the all-of set")
equal(linked.ns.Data.quests[900013].preAny[1], 900001, "both fields: the single is the any-of set")
-- A correction to the exclusive or breadcrumb links alone also moves a record off Questie's live policy over the
-- uncorrected record, so the model judges the corrected link instead of Questie judging the record it does not have.
local corrected = Fake()
corrected.quests[469] = {
	name = "Daily Delivery",
	questLevel = 21,
	requiredLevel = 18,
	startedBy = { { 197 } },
	finishedBy = { { 197 } },
	zoneOrSort = 12,
}
corrected.quests[94792] = {
	name = "Taming the Beast",
	questLevel = 10,
	requiredLevel = 10,
	startedBy = { { 197 } },
	zoneOrSort = 12,
}
corrected.quests[4771] = {
	name = "Dawn's Gambit",
	questLevel = 60,
	requiredLevel = 57,
	startedBy = { { 197 } },
	finishedBy = { { 197 } },
	preQuestSingle = { 5522 },
	zoneOrSort = 12,
}
corrected.quests[5531] = {
	name = "Betina Bigglezink",
	questLevel = 60,
	requiredLevel = 57,
	startedBy = { { 197 } },
	finishedBy = { { 197 } },
	nextQuestInChain = 0,
	zoneOrSort = 12,
}
local fixed = harness.load({ questiedb = corrected, setup = Policy })
equal(fixed.ns.QuestieStatus.state, "questie", "corrected links: build ready")
equal(fixed.ns.Data.quests[469].provider, false, "a breadcrumb correction leaves Questie's policy")
equal(fixed.ns.Data.quests[469].breadcrumb, 484, "the corrected breadcrumb is the target quest")
equal(fixed.ns.Data.quests[94792].provider, false, "an exclusive correction leaves Questie's policy")
equal(fixed.ns.Data.quests[4771].pre and #fixed.ns.Data.quests[4771].pre, 1, "Dawn's Gambit has one prerequisite")
equal(fixed.ns.Data.quests[4771].pre and fixed.ns.Data.quests[4771].pre[1], 5531, "Dawn's Gambit needs 5531")
equal(fixed.ns.Data.quests[4771].preAny, nil, "Dawn's Gambit leaves no any-of set")
equal(fixed.ns.Data.quests[4771].provider, false, "a prerequisite correction leaves Questie's policy")
equal(fixed.ns.Data.quests[5531].next, 4771, "Betina Bigglezink leads to Dawn's Gambit")
equal(fixed.ns.Data.quests[900001].provider, true, "an uncorrected record stays on Questie's policy")
local unsupported = Fake()
unsupported.quests[900001].objectives = { nil, nil, nil, { { 72, 3000 } } }
local unknown =
	harness.load({ questiedb = unsupported, setup = Policy, player = { level = 20, map = 1429, x = 0.49, y = 0.42 } })
equal(unknown.ns.Data.quests[900001].objectivesUnknown, true, "unsupported objective stays explicit")
for _, step in ipairs(unknown.ns.Route().steps) do
	for _, id in ipairs(step.pickups or {}) do
		equal(id == 900001, false, "unsupported objective is never offered as delivery")
	end
end
local calls = 0
Policy(h, function()
	calls = calls + 1
	return false
end)
player = h.ns.State.Player()
player.level = 20
equal(Model.Eligible(h.ns.Data, player, {}, {}, 900001), false, "provider policy rejects unavailable quest")
Model.Eligible(h.ns.Data, player, {}, {}, 900001)
equal(calls, 1, "policy cached per snapshot")
Policy(h, function()
	error("provider failure")
end)
player = h.ns.State.Player()
player.level = 20
equal(Model.Eligible(h.ns.Data, player, {}, {}, 900001), false, "policy failure is closed")
equal(#h.errors, 0, "policy error contained")
local alone = harness.load({ questiedb = Fake() })
player = alone.ns.State.Player()
player.level = 20
equal(
	Model.Eligible(alone.ns.Data, player, {}, {}, 900001),
	false,
	"database alone cannot prove live event availability"
)
equal(alone.ns.Data.quests[900001].finish.npc, 197, "logged quest still has finish without policy")
-- Questie initializes policy corrections asynchronously. Publish no old quest data while waiting.
local ready, deadline
-- Questie loaded but not ready. The harness runs every timer at once, so the wait for Questie is held back in
-- `deadline` and runs only when a test says the wait is over.
local function NotReady(h2)
	Policy(h2)
	h2.G.Questie.API.isReady = false
	h2.G.Questie.API.RegisterOnReady = function(fn)
		ready = fn
	end
	local after = h2.G.C_Timer.After
	h2.G.C_Timer.After = function(delay, fn)
		if delay >= 60 then
			deadline = fn
		else
			after(delay, fn)
		end
	end
end
local delayed = harness.load({
	questiedb = Fake(),
	spf = "v1",
	charDB = { journey = "zone:1429", guided = "zone:1429" },
	setup = NotReady,
})
equal(next(delayed.ns.Data.quests), nil, "empty until provider ready")
equal(delayed.ns.QuestieStatus.settled, false, "provider startup remains provisional before ready")
equal(delayed.ns.QuestieBuilding(), true, "deferred provider blocks provisional route builds")
delayed.ns.Route()
equal(delayed.ns.Prefs().journey, "zone:1429", "saved story survives an initial route read")
equal(delayed.spf.NavigateRoute, 0, "Questie loading does not start a provisional route")
delayed.G.LibQuestieDB.Quest.GetAllIds = function()
	return { 900002 }
end
delayed.G.Questie.API.isReady = true
equal(delayed.ns.QuestieBuilding(), true, "provider remains blocked until its queued build starts")
ready()
delayed.flush()
equal(delayed.ns.QuestieStatus.settled, true, "provider marks startup settled after ready")
equal(delayed.ns.Route().journey, "zone:1429", "provider rebuild restores the saved story identity")
equal(delayed.spf.NavigateRoute, 1, "restored story commits guidance once")
equal(delayed.ns.Data.quests[900001], nil, "snapshot taken after policy corrections")
equal(delayed.ns.Data.quests[900002].title, "Collect", "ready callback publishes composed catalogue")
deadline()
delayed.flush()
equal(delayed.ns.Data.quests[900002].title, "Collect", "the wait ending after ready changes nothing")
-- Questie that never reports ready does not hold the guide for the whole session.
local stuck = harness.load({ questiedb = Fake(), setup = NotReady })
equal(stuck.ns.QuestieBuilding(), true, "the guide waits for Questie at first")
deadline()
stuck.flush()
equal(stuck.ns.QuestieBuilding(), false, "the wait for Questie ends")
equal(stuck.ns.QuestieStatus.state, "questie", "the catalogue is read without Questie's policy")
equal(stuck.ns.Data.quests[900001].title, "Provider-only quest", "the catalogue lands without Questie ready")
equal(stuck.ns.SourceHint(), stuck.ns.L.QUESTIE_POLICY, "the guide says recommendations need Questie")
stuck.G.LibQuestieDB.Quest.GetAllIds = function()
	return { 900002 }
end
stuck.G.Questie.API.isReady = true
ready()
stuck.flush()
equal(stuck.ns.Data.quests[900001], nil, "a late ready callback reads the catalogue again")
equal(stuck.ns.Data.quests[900002].title, "Collect", "the late read publishes the corrected catalogue")
-- The hint under the cards names the problem: what to install without QuestieDB, what to enable with it turned off,
-- and why a loaded QuestieDB isn't used when it doesn't fit.
do
	local absent = harness.load({ questiedb = false })
	equal(absent.ns.SourceHint(), absent.ns.L.QUESTIE_INSTALL, "not installed: says what to install")
	local off = harness.load({ questiedb = false, installed = { QuestieDB = true } })
	equal(off.ns.SourceHint(), off.ns.L.QUESTIE_ENABLE, "installed but turned off: says to enable it")
	local unfit = harness.load({ questiedb = { contract = 5 } })
	equal(
		unfit.ns.SourceHint(),
		unfit.ns.L.AUDIT_QUESTIE_UNUSED:format(unfit.ns.L.QUESTIE_CONTRACT),
		"loaded but unfit: says why it isn't used"
	)
end
-- A missing coordinate never inherits the bundled location for the same NPC/quest.
local fake = Fake()
fake.quests[7] = fake.quests[900001]
fake.npcs[197].spawns = {}
local unplaced = harness.load({ questiedb = fake, setup = Policy })
equal(unplaced.ns.Data.quests[7].start, nil, "no stale coordinates")
-- An exception leaves no partial catalogue.
local failed = harness.load({
	questiedb = Fake(),
	setup = function(h2)
		h2.G.LibQuestieDB.Quest.GetAll = function()
			error("unreadable")
		end
	end,
})
equal(failed.ns.QuestieStatus.state, "unavailable", "failed build")
equal(next(failed.ns.Data.quests), nil, "failed build never publishes partial records")
-- The full catalogue is time sliced, including provider-only IDs.
do
	local many = Fake()
	for id = 910000, 913000 do
		many.quests[id] = many.quests[900001]
	end
	local frames, reads, most = 0, 0, 0
	local sliced = harness.load({
		questiedb = many,
		setup = function(h2)
			h2.clockStep = 0.01
			local after = h2.G.C_Timer.After
			h2.G.C_Timer.After = function(delay, fn)
				frames = frames + 1
				most = math.max(most, reads)
				reads = 0
				return after(delay, fn)
			end
			local get = h2.G.LibQuestieDB.Quest.GetAll
			h2.G.LibQuestieDB.Quest.GetAll = function(...)
				reads = reads + 1
				return get(...)
			end -- multi-value: transparent wrapper
		end,
	})
	equal(#sliced.errors, 0, "sliced errors")
	equal(sliced.ns.QuestieStatus.questCount, 3003, "full catalogue count")
	equal(sliced.ns.QuestieStatus.catalogueCount, 3003, "provider count")
	equal(frames > 10, true, "build yields across frames")
	equal(most <= 501, true, "quest reads within slice")
end
-- A slice is a share of the frame the client measures, so at a third of the frame rate the build takes a third of the
-- frames and the same wall time; above 60 fps the slice stays at its floor.
do
	-- framerate is GetFramerate's smoothed answer; frameTime how long each frame takes (default: that rate's frame).
	local function Frames(framerate, frameTime)
		local many, frames = Fake(), 0
		for id = 910000, 913000 do
			many.quests[id] = many.quests[900001]
		end
		local built = harness.load({
			questiedb = many,
			setup = function(h2)
				h2.clockStep, h2.framerate = 0.01, framerate
				h2.frameTime = frameTime or 1000 / framerate
				local after = h2.G.C_Timer.After
				h2.G.C_Timer.After = function(delay, fn)
					if debug.getinfo(fn, "S").source:find("QuestieSource") then
						frames = frames + 1
					end
					return after(delay, fn)
				end
			end,
		})
		equal(built.ns.QuestieStatus.state, "questie", "built at " .. framerate .. " fps")
		return frames
	end
	local at60, at20, at144 = Frames(60), Frames(20), Frames(144)
	-- Each slice ends at the first yield check past its budget, so the counts are near, not exactly, a third.
	equal(at60 / at20 > 2.5 and at60 / at20 < 3.5, true, "a third of the frame rate takes a third of the frames")
	-- The slices are equal; where a slice's last yield check falls moves with the frame's length by one frame at most.
	equal(math.abs(at144 - at60) <= 1, true, "above 60 fps the slice stays at its floor")
	equal(Frames(0, 1000 / 60), at60, "an unmeasured frame rate keeps the floor")
	-- The time since the last step includes the step's own slice, so the frame it measures is a little longer.
	local stale = Frames(5, 1000 / 60)
	equal(
		stale > at60 * 0.8,
		true,
		"a smoothed rate still low after a slow spell does not stretch a 60 fps frame's slice"
	)
end
-- The read the wait for Questie starts is still sliced when Questie reports ready: the corrected read replaces it,
-- and the older read neither publishes nor saves its uncorrected quests.
do
	local many = Fake()
	for id = 910000, 913000 do
		many.quests[id] = many.quests[900001]
	end
	local raced = harness.load({
		questiedb = many,
		setup = function(h2)
			NotReady(h2)
			h2.clockStep = 0.01
		end,
	})
	deadline()
	for _ = 1, 3 do
		raced.tick()
	end
	equal(raced.ns.QuestieStatus.state, "building", "the uncorrected read is still sliced")
	raced.G.LibQuestieDB.Quest.GetAllIds = function()
		return { 900002 }
	end
	raced.G.Questie.API.isReady = true
	ready()
	raced.flush()
	equal(raced.ns.Data.quests[910000], nil, "the superseded read does not publish")
	equal(raced.ns.Data.quests[900002].title, "Collect", "the corrected read stands")
end
-- The composed catalogue is saved per character and reloaded in place of the build. These checks drive the
-- production save path through tests/harness.lua: a save is only adopted for the exact inputs that produced it
-- (catalogue revision, QuestieDB version and flavour, client build, locale, class, faction), a save that fails the
-- shape check rebuilds, and an adopted save is the built catalogue, value for value.
-- Counts Questie's quest id reads: a build asks, an adopted save never does.
local function Cat(version, charDB, change)
	local reads = 0
	local built = harness.load({
		version = version,
		questiedb = Fake(),
		charDB = charDB,
		setup = function(loaded)
			local ids = loaded.G.LibQuestieDB.Quest.GetAllIds
			loaded.G.LibQuestieDB.Quest.GetAllIds = function()
				reads = reads + 1
				return ids()
			end
			if change then
				change(loaded)
			end
			Policy(loaded)
		end,
	})
	return built, reads
end

-- The saved variables of one build, for a spec to reload.
local function SavedOnce(version)
	local built, reads = Cat(version)
	equal(reads > 0, true, "the first login builds")
	equal(built.ns.QuestieStatus.state, "questie", "the first login is ready")
	return built.G.AdventureGuideForeverCharDB
end

-- A saved catalogue is adopted the moment the saved variables and the character's class and faction are known, not
-- when Questie reports ready: the tracker shows the planned route, not the loading line. Questie's late ready joins
-- the live policy with one route rebuild and never rebuilds the catalogue.
do
	local charDB = SavedOnce("0.8.0")
	local log = {
		{ id = 900001, title = "Provider-only quest", level = 20, complete = false, map = 1429, x = 0.5, y = 0.5 },
	}
	local adopted = harness.load({
		version = "0.8.0",
		questiedb = Fake(),
		charDB = charDB,
		log = log,
		setup = NotReady,
	})
	equal(adopted.ns.QuestieStatus.state, "questie", "a saved catalogue is ready before Questie")
	equal(adopted.ns.QuestieStatus.settled, true, "an adopted save is settled, so no route is held")
	equal(adopted.ns.QuestieBuilding(), false, "the guide does not wait for Questie")
	equal(adopted.ns.Data.quests[900001].title, "Provider-only quest", "the saved records are the route's records")
	equal(#adopted.ns.Route().steps > 0, true, "an adopted save shows a planned route at once")
	equal(
		adopted.tracker.liveBlocks.loading == nil or not adopted.tracker.liveBlocks.loading.used,
		true,
		"the tracker shows no loading line"
	)
	equal(#adopted.errors, 0, "adoption raises no error")
	-- Questie ready afterwards: one route rebuild for the live policy, no catalogue read.
	local reads = 0
	local ids = adopted.G.LibQuestieDB.Quest.GetAllIds
	adopted.G.LibQuestieDB.Quest.GetAllIds = function()
		reads = reads + 1
		return ids()
	end
	local plans = adopted.modelCalls.Plan
	adopted.G.Questie.API.isReady = true
	ready()
	adopted.flush()
	equal(reads, 0, "Questie becoming ready never rebuilds the catalogue")
	equal(adopted.modelCalls.Plan - plans, 1, "Questie becoming ready costs exactly one route rebuild")
	equal(adopted.ns.Data.quests[900001].title, "Provider-only quest", "the adopted records stand after ready")
	equal(#adopted.errors, 0, "the late ready raises no error")
end
-- A save one update old (a new catalogue revision, QuestieDB release or client build) stands in at login: the tracker
-- shows its route at once, not the loading line for the sliced build's half a minute or more (#895). Questie's ready
-- callback still builds the fresh catalogue, which replaces it and is saved, and /agf timing names the input that
-- changed and when the build ran.
for _, case in ipairs({
	{
		"questiedb",
		function(loaded)
			loaded.metadata.QuestieDB.Version = "0.0-other"
		end,
	},
	{
		"catalogue",
		function(loaded)
			local saved = loaded.G.AdventureGuideForeverCharDB.catalogue
			saved.key = saved.key:gsub("catalogue=%x+", "catalogue=0123abcd")
		end,
	},
}) do
	local charDB = SavedOnce("0.8.0")
	local log = {
		{ id = 900001, title = "Provider-only quest", level = 20, complete = false, map = 1429, x = 0.5, y = 0.5 },
	}
	local changed = harness.load({
		version = "0.8.0",
		questiedb = Fake(),
		charDB = charDB,
		log = log,
		setup = function(loaded)
			case[2](loaded)
			NotReady(loaded)
		end,
	})
	local name = "a changed " .. case[1] .. " "
	equal(changed.ns.QuestieStatus.settled, true, name .. "settles at login")
	equal(changed.ns.QuestieBuilding(), false, name .. "does not hold the route")
	equal(changed.ns.Data.quests[900001].title, "Provider-only quest", name .. "adopts the saved records meanwhile")
	equal(#changed.ns.Route().steps > 0, true, name .. "shows a planned route at once")
	equal(
		changed.tracker.liveBlocks.loading == nil or not changed.tracker.liveBlocks.loading.used,
		true,
		name .. "shows no loading line"
	)
	changed.G.LibQuestieDB.Quest.GetAllIds = function()
		return { 900002 }
	end
	changed.G.Questie.API.isReady = true
	ready()
	changed.flush()
	equal(changed.ns.QuestieStatus.state, "questie", name .. "builds and lands")
	equal(changed.ns.Data.quests[900002].title, "Collect", name .. "builds the fresh catalogue")
	equal(changed.ns.Data.quests[900001], nil, name .. "replaces the interim records")
	local saved = changed.G.AdventureGuideForeverCharDB.catalogue
	equal(saved.key:find("catalogue=0123abcd", 1, true), nil, name .. "saves the fresh catalogue's key")
	local line = changed.ns.LoginTiming()
	equal(
		line:find("(saved one: " .. case[1] .. ")", 1, true) ~= nil,
		true,
		"the timing line names the changed input: " .. line
	)
	equal(line:find("saved one adopted in", 1, true) ~= nil, true, "the timing line says it stood in: " .. line)
	equal(line:find("Questie ready +", 1, true) ~= nil, true, "the timing line has Questie's ready: " .. line)
	equal(line:find("first route +", 1, true) ~= nil, true, "the timing line has the first route: " .. line)
	equal(#changed.errors, 0, name .. "raises no error")
end

-- A save another character's rows could be (a changed locale here) never stands in: the guide waits for the build.
do
	local charDB = SavedOnce("0.8.0")
	local changed = harness.load({
		version = "0.8.0",
		questiedb = Fake(),
		charDB = charDB,
		setup = function(loaded)
			loaded.G.GetLocale = function()
				return "deDE"
			end
			NotReady(loaded)
		end,
	})
	equal(changed.ns.QuestieStatus.settled, false, "a changed locale waits for Questie")
	equal(changed.ns.QuestieBuilding(), true, "and holds the route")
	equal(next(changed.ns.Data.quests), nil, "no saved records are adopted")
	changed.G.Questie.API.isReady = true
	ready()
	changed.flush()
	equal(changed.ns.QuestieStatus.state, "questie", "the build lands")
	equal(#changed.errors, 0, "the rebuild raises no error")
end

-- An update to this addon that leaves the catalogue's producers alone keeps the saved catalogue: the addon version is
-- not in the key, so the first login after updating adopts it rather than building for most of a minute (#373).
do
	local charDB = SavedOnce("0.8.0")
	local updated, reads = Cat("0.8.1", charDB)
	equal(reads, 0, "an update adopts the saved catalogue")
	equal(updated.ns.QuestieStatus.state, "questie", "the adopted catalogue is ready")
	local line = updated.ns.LoginTiming()
	equal(line:find("saved catalogue adopted in", 1, true) ~= nil, true, "the timing line says it adopted: " .. line)
	equal(#updated.errors, 0, "the update adopts without an error")
end

-- One Lua literal per value, as the client writes saved variables: the round trip proves the save is plain data
-- (no cycles, functions or userdata) as much as it proves the two loads agree.
local function Write(value)
	local kind = type(value)
	if kind == "string" then
		return ("%q"):format(value)
	end
	if kind == "number" or kind == "boolean" then
		return tostring(value)
	end
	assert(kind == "table", "a saved catalogue value is savable data, got " .. kind)
	local parts, n = {}, #value
	for index = 1, n do
		parts[#parts + 1] = "[" .. index .. "]=" .. Write(value[index])
	end
	for key, item in pairs(value) do
		if type(key) ~= "number" or key < 1 or key > n then
			parts[#parts + 1] = "[" .. Write(key) .. "]=" .. Write(item)
		end
	end
	return "{" .. table.concat(parts, ",") .. "}"
end

-- Deep equality, so a reloaded catalogue is compared value for value, not by identity.
local function Same(a, b, path)
	if type(a) ~= type(b) then
		return false, path .. ": " .. type(a) .. " vs " .. type(b)
	end
	if type(a) ~= "table" then
		return a == b, path .. ": " .. tostring(a) .. " vs " .. tostring(b)
	end
	for key, value in pairs(a) do
		local ok, why = Same(value, b[key], path .. "." .. tostring(key))
		if not ok then
			return false, why
		end
	end
	for key in pairs(b) do
		if a[key] == nil then
			return false, path .. "." .. tostring(key) .. ": absent from the build"
		end
	end
	return true
end

-- A build, a client-side save and a reload: the two catalogues are deeply the same and the reload reads no
-- QuestieDB, so the saved catalogue has completely replaced the build.
do
	local build, firstReads = Cat("0.8.0")
	equal(firstReads > 0, true, "the cache source build reads QuestieDB")
	local charDB = build.G.AdventureGuideForeverCharDB
	local reloaded = assert(loadstring("return " .. Write(charDB)))()
	local again, reads = Cat("0.8.0", reloaded)
	equal(reads, 0, "an unchanged save is adopted without a QuestieDB read")
	equal(again.ns.QuestieStatus.state, "questie", "an adopted save is ready")
	local same, why = Same(build.ns.Data.quests, again.ns.Data.quests, "quests")
	equal(same, true, "saved quests equal the built ones: " .. tostring(why))
	same, why = Same(build.ns.Data.hubs, again.ns.Data.hubs, "hubs")
	equal(same, true, "saved hubs equal the built ones: " .. tostring(why))
	same, why = Same(build.ns.Data.npcs, again.ns.Data.npcs, "npcs")
	equal(same, true, "saved npcs equal the built ones: " .. tostring(why))
	equal(#build.errors, 0, "the build raises no error")
	equal(#again.errors, 0, "the adopted save raises no error")
end

-- Branch installs retain a cache too, under the catalogue producer's fingerprint.
do
	local built, firstReads = Cat("@project-version@")
	equal(firstReads > 0, true, "development first login builds")
	local again, reads = Cat("@project-version@", built.G.AdventureGuideForeverCharDB)
	equal(reads, 0, "unchanged development reload adopts the cache")
	equal(again.ns.Data.quests[900001].title, "Provider-only quest", "development cache keeps quest data")
	equal(#again.errors, 0, "development adoption has no errors")
end

-- Every input in the key invalidates the save on its own: a changed value rebuilds rather than adopting.
for _, case in ipairs({
	{
		"QuestieDB version",
		function(loaded)
			loaded.metadata.QuestieDB.Version = "0.0-other"
		end,
	},
	{
		"client build",
		function(loaded)
			loaded.G.GetBuildInfo = function()
				return "1.60.2", "69914", "Sep 2 2026", 16002
			end
		end,
	},
	{
		"locale",
		function(loaded)
			loaded.G.GetLocale = function()
				return "deDE"
			end
		end,
	},
	{
		"class",
		function(loaded)
			loaded.G.UnitClassBase = function()
				return "MAGE"
			end
		end,
	},
	{
		"faction",
		function(loaded)
			loaded.G.UnitFactionGroup = function()
				return "Alliance"
			end
		end,
	},
}) do
	local charDB = SavedOnce("0.8.0")
	local rebuilt, reads = Cat("0.8.0", charDB, case[2])
	equal(reads > 0, true, "a changed " .. case[1] .. " rebuilds")
	equal(rebuilt.ns.QuestieStatus.state, "questie", "a changed " .. case[1] .. " still lands")
	equal(#rebuilt.errors, 0, "a changed " .. case[1] .. " raises no error")
end

-- A QuestieDB flavour this addon cannot read is never matched against a saved catalogue: the catalogue is
-- unavailable, not stale.
do
	local charDB = SavedOnce("0.8.0")
	local rebuilt, reads = Cat("0.8.0", charDB, function(loaded)
		loaded.metadata.QuestieDB["X-Flavor"] = "Camelot"
	end)
	equal(reads, 0, "a foreign flavour never reads the provider")
	equal(rebuilt.ns.QuestieStatus.state, "unavailable", "a foreign flavour is unavailable")
	equal(next(rebuilt.ns.Data.quests), nil, "a foreign flavour uses no saved quests")
end

-- A save that fails the shape check is rebuilt, never trusted and never an error.
for _, damage in ipairs({
	function(save)
		save.data.quests = "nope"
	end,
	function(save)
		save.data.quests = {}
	end,
	function(save)
		save.data.quests = { [7] = "not a quest" }
	end,
	function(save)
		save.data.hubs = nil
	end,
	function(save)
		save.data.npcs = 5
	end,
}) do
	local charDB = SavedOnce("0.8.0")
	damage(charDB.catalogue)
	local rebuilt, reads = Cat("0.8.0", charDB)
	equal(reads > 0, true, "a damaged save rebuilds")
	equal(rebuilt.ns.QuestieStatus.state, "questie", "a damaged save still lands")
	equal(#rebuilt.errors, 0, "a damaged save raises no error")
end
-- A legacy expanded catalogue is rebuilt once after the cache shape revision.
do
	local charDB = SavedOnce("0.8.0")
	local save = charDB.catalogue
	charDB.catalogue = { key = save.key, quests = save.data.quests, hubs = save.data.hubs, npcs = save.data.npcs }
	local rebuilt, reads = Cat("0.8.0", charDB)
	equal(reads > 0, true, "an old-shape save rebuilds")
	equal(rebuilt.ns.QuestieStatus.state, "questie", "an old-shape save is rebuilt")
	equal(#rebuilt.errors, 0, "an old-shape save raises no error")
end
do
	local charDB = SavedOnce("0.8.0")
	charDB.catalogue = 5
	local rebuilt, reads = Cat("0.8.0", charDB)
	equal(reads > 0, true, "a foreign catalogue rebuilds")
	equal(#rebuilt.errors, 0, "a foreign catalogue raises no error")
end
-- A Questie update that leaves the quest's availability where the last plan found it buys no rebuild, however many
-- objectives it carries; one that moves it buys exactly one, and the client event it accompanies shares that plan.
do
	local availability = { [900001] = true }
	local update
	local both = harness.load({
		questiedb = Fake(),
		setup = function(loaded)
			loaded.G.Questie = {
				API = {
					isReady = true,
					RegisterOnReady = function(fn)
						fn()
					end,
					RegisterForQuestUpdates = function(fn)
						update = fn
					end,
				},
			}
			loaded.G.QuestieLoader = {
				ImportModule = function()
					return {
						IsDoable = function(id)
							return availability[id] == true
						end,
					}
				end,
			}
		end,
	})
	equal(type(update), "function", "Questie update callbacks are registered")
	local base = both.modelCalls.Plan
	for _ = 1, 13 do
		update(900001, 1, 2)
		both.tick()
	end
	both.flush()
	equal(both.modelCalls.Plan, base, "an unchanged availability costs no rebuild")
	availability[900001] = false
	update(900001, 1, 2)
	both.tick()
	both.flush()
	equal(both.modelCalls.Plan, base + 1, "a moved availability rebuilds once")
	-- Both handlers in the same frame cost one plan, whatever order they run in.
	for _, order in ipairs({ "questie first", "client first" }) do
		local mark = both.modelCalls.Plan
		for _ = 1, 3 do
			if order == "questie first" then
				update(900001, 1, 2)
				both.fire("QUEST_LOG_UPDATE")
			else
				both.fire("QUEST_LOG_UPDATE")
				update(900001, 1, 2)
			end
			both.tick()
			both.flush()
		end
		equal(both.modelCalls.Plan - mark, 3, order .. ": one plan per frame, not one per handler")
	end
	equal(#both.errors, 0, "the update coalescing raises no error")
end
-- QuestieDB's Forever record for Ira's Dagger (96137) lists Bath'rah the Windwatcher (6176) in Alterac Mountains as a
-- starter beside item 281143. The quest is the Duskwood one that item begins, so it has no giver and no pickup
-- waypoint at all, and Bath'rah is not where it starts (#591).
do
	local dagger = Fake()
	dagger.zones.area[10], dagger.zones.area[36] = 1431, 1416
	dagger.quests[96137] = {
		name = "Ira's Dagger",
		questLevel = 25,
		requiredLevel = 18,
		requiredRaces = 77 + 2 ^ 32,
		startedBy = { { 6176 }, nil, { 281143 } },
		finishedBy = { { 268 } },
		zoneOrSort = 10,
		objectives = { { { 272260, nil, 0 } } },
	}
	dagger.npcs[6176] = { name = "Bath'rah the Windwatcher", spawns = { [36] = { { 80.5, 66.92 } } }, zoneID = 36 }
	dagger.npcs[272260] = { name = "Lost Stalker", spawns = { [10] = { { 30, 40 } } }, zoneID = 10, minLevel = 24 }
	dagger.npcs[268] = { name = "Sirra Von'Indi", spawns = { [10] = { { 72.62, 47.62 } } }, zoneID = 10 }
	dagger.items[281143] = { name = "Ira's Dagger", startQuest = 96137, npcDrops = { 272260 } }
	local dropped = harness.load({
		questiedb = dagger,
		setup = Policy,
		player = { level = 25, faction = "Alliance", raceID = 1, classID = 1, map = 1431, x = 0.5, y = 0.5 },
	})
	equal(#dropped.errors, 0, "Ira's Dagger: build errors")
	local quest = dropped.ns.Data.quests[96137]
	equal(quest ~= nil, true, "Ira's Dagger: the catalogue holds it")
	local start = quest and quest.start
	equal(start == nil or start.map ~= 1416, true, "Ira's Dagger: Bath'rah is never its start")
	local pickups = {}
	for _, step in ipairs(dropped.ns.Route().steps) do
		for _, id in ipairs(step.pickups or {}) do
			if id == 96137 then
				pickups[#pickups + 1] = step
			end
		end
	end
	equal(#pickups, 0, "Ira's Dagger: an item-started quest has no pickup step, in Alterac Mountains or anywhere else")
end
print(("questie_spec: %d checks passed"):format(checks))
