-- Run from the repository root: luajit tests/dawns_gambit_chain_spec.lua
-- "Dawn's Gambit" (4771) follows "Betina Bigglezink" (5531) in the chain 4735 -> 5522 -> 5531 -> 4771.
-- QuestieDB 1.1.18 moved 4771's prerequisite to "Leonid Barthalomew" (5522) and cleared 5531's nextQuestInChain,
-- though CMaNGOS classic-db, forever-db and AllTheThings all require 5531 (#1169).
local harness = dofile("tests/harness.lua")
local checks = 0
local function equal(actual, expected, label)
	checks = checks + 1
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)), 2)
	end
end

local ns = {}
ns.Data = harness.data()
harness.model(ns)
local Model, data = ns.Model, ns.Data

-- The restored link: Dawn's Gambit waits for Betina Bigglezink, which points to it.
equal(data.quests[4771].pre and #data.quests[4771].pre, 1, "Dawn's Gambit has a single prerequisite")
equal(data.quests[4771].pre and data.quests[4771].pre[1], 5531, "Dawn's Gambit needs Betina Bigglezink")
equal(data.quests[4771].preAny, nil, "the link is an all-of prerequisite, not an alternative")
equal(data.quests[5531].next, 4771, "Betina Bigglezink leads to Dawn's Gambit")

local player = {
	level = 60,
	maxLevel = 60,
	side = 1,
	raceBit = 1, -- Human
	classBit = 1, -- Warrior
	map = 1423,
	x = 0.7166, -- at Betina Bigglezink, where Dawn's Gambit starts
	y = 0.4994,
	logMax = 20,
}
local completed = { [4735] = true, [5522] = true }

equal(Model.Eligible(data, player, completed, {}, 4771), false, "before Betina Bigglezink: Dawn's Gambit is locked")

completed[5531] = true
equal(Model.Eligible(data, player, completed, {}, 4771), true, "after Betina Bigglezink: Dawn's Gambit is open")

print(("dawns_gambit_chain_spec: %d checks passed"):format(checks))
