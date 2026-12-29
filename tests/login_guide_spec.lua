-- Run from the repository root: luajit tests/login_guide_spec.lua
-- A login that has to build the QuestieDB catalogue (#373): with a RestedXP guide chosen, the tracker shows the guide's
-- step while the catalogue builds, since the guide's steps come from RestedXP; once the catalogue lands, the full
-- build keeps the same step and fills in its quests. Without a guide the loading line stands, as before.
local harness = dofile("tests/harness.lua")

local ready
local function Login(charDB)
	local data = harness.data()
	local h = harness.load({
		questiedb = harness.questieMirror(data),
		charDB = charDB,
		setup = function(loaded)
			loaded.G.Questie = {
				API = {
					isReady = false,
					RegisterOnReady = function(fn)
						ready = fn
					end,
				},
			}
			-- The harness runs every timer at once: hold back QuestieSource's wait for a Questie that never reports ready.
			local after = loaded.G.C_Timer.After
			loaded.G.C_Timer.After = function(delay, fn)
				if delay < 60 then
					after(delay, fn)
				end
			end
		end,
	})
	h.flush()
	return h
end

local function Loading(h)
	local loading = h.tracker.liveBlocks.loading
	return loading ~= nil and loading.used == true
end

-- A guide chosen on an earlier login, and the catalogue not built yet.
local first = Login()
dofile("tests/rxp_fixture.lua")(first)
local guide = assert(first.ns.RestedXP.Journey())
first.ns.Choose(guide.key)
first.flush()
local h = Login(first.G.AdventureGuideForeverCharDB)
dofile("tests/rxp_fixture.lua")(h)
h.flush()
assert(h.ns.QuestieBuilding(), "the catalogue waits for Questie")
local route = h.ns.Route()
assert(route.chosen and route.journey == guide.key, "the chosen guide stands while the catalogue builds")
assert(route.steps[1] and route.steps[1].rxpIndex == 2, "the guide's current step leads")
assert(h.ns.Guidance.CurrentStep() == route.steps[1], "the tracker's step is the guide's")
assert(not Loading(h), "the tracker shows the guide's step, not the loading line")
assert(#h.errors == 0, table.concat(h.errors, "\n"))

-- The catalogue lands: the full build keeps the guide's step.
h.G.Questie.API.isReady = true
ready()
h.flush()
assert(not h.ns.QuestieBuilding(), "the catalogue has landed")
route = h.ns.Route()
assert(route.journey == guide.key and route.steps[1].rxpIndex == 2, "the full build keeps the guide's step")
assert(#h.errors == 0, table.concat(h.errors, "\n"))

-- No guide: the loading line stands until the catalogue lands.
local plain = Login()
assert(plain.ns.QuestieBuilding(), "the catalogue waits for Questie")
assert(#plain.ns.Route().steps == 0, "no route is planned before the catalogue")
assert(Loading(plain), "the tracker shows the loading line")

-- #1173: while adopting a saved catalogue, a chosen RestedXP guide does not publish a provisional route, sends nothing
-- to Shortest Path, and keeps saved focus; once the catalogue lands, guidance restores as usual.
do
	local adopt = dofile("tests/adopt_helper.lua")
	local save = adopt.CorpusSave()
	local run = adopt.Load({
		charDB = save,
		prefs = { journey = guide.key, guided = guide.key, focus = 845 },
		questie = "ready",
		spf = "v1",
		db = { autoStart = false, followQuest = true, restedxpChoiceMade = true, restedxpGuide = true },
		log = { { id = 845, title = "The Zhevra", level = 13, complete = false } },
		beforeLoad = function(loaded)
			loaded.superTrackedQuest = 845
		end,
	})
	local late = run.h
	dofile("tests/rxp_fixture.lua")(late)
	late.flush()
	assert(late.ns.QuestieStatus.adopting == true, "reload with guide: adoption is in progress")
	assert(late.ns.QuestieBuilding(), "reload with guide: still building")
	assert(late.ns.Route().chosen == false, "reload with guide: no provisional guide route while adopting")
	assert(#late.ns.Route().steps == 0, "reload with guide: route held empty while adopting")
	assert(late.spf.NavigateRoute == 0, "reload with guide: nothing sent to Shortest Path while adopting")
	assert(late.ns.Prefs().focus == 845, "reload with guide: saved focus kept while adopting")
	assert(late.superTrackedQuest == 845, "reload with guide: super-tracked quest kept while adopting")

	run.drain()
	assert(late.ns.QuestieStatus.adopting == false, "reload with guide: adoption finished")
	assert(not late.ns.QuestieBuilding(), "reload with guide: catalogue landed")
	assert(late.ns.Route().journey == guide.key, "reload with guide: full build keeps the guide")
	assert(late.spf.NavigateRoute == 1, "reload with guide: Shortest Path restores once after landing")
	assert(#late.errors == 0, table.concat(late.errors, "\n"))

	-- A save that fails to decode starts the long build, where the guide's own route stands again.
	local corrupt = adopt.Copy(save)
	local quests = corrupt.catalogue.data.quests
	quests[next(quests, (next(quests)))][-999999] = "bad"
	local broken = adopt.Load({
		charDB = corrupt,
		prefs = { journey = guide.key },
		questie = "delayed",
		db = { autoStart = false, restedxpChoiceMade = true, restedxpGuide = true },
	})
	dofile("tests/rxp_fixture.lua")(broken.h)
	broken.h.flush()
	assert(Loading(broken.h), "damaged save: the loading line stands while it is read")
	broken.drain()
	assert(broken.h.ns.QuestieBuilding(), "damaged save: waits for the build")
	assert(not Loading(broken.h), "damaged save: the tracker shows the guide's step while it builds")
end

print("login_guide_spec: passed")
