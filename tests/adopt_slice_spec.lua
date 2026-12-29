-- Run from the repository root: luajit tests/adopt_slice_spec.lua
-- #1173: adopting the saved catalogue is sliced across frames under the same frame budget as a fresh build, so
-- login and /reload do not stall the client while decoding thousands of saved quests, towns and NPCs.
local harness = dofile("tests/harness.lua")
local SLICE_MS = 2
local RECORD_MS = 1 / 64
local checks = 0

local function equal(actual, expected, label)
	checks = checks + 1
	assert(actual == expected, ("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)))
end

local function check(cond, label)
	checks = checks + 1
	assert(cond, label)
end

local function Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, item in pairs(value) do
		out[key] = Copy(item)
	end
	return out
end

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
			return false, path .. "." .. tostring(key) .. ": extra key"
		end
	end
	return true
end

-- Reference synchronous decode of a packed save, matching Assemble's output without slicing.
local function SyncDecode(saved, bundled)
	local function Expand(value)
		if type(value) ~= "table" then
			return value
		end
		local out = {}
		for key, item in pairs(value) do
			local name = type(key) == "number" and key < 0 and saved.fields[-key] or key
			out[name] = Expand(item)
		end
		return out
	end
	local expanded = {}
	for section, value in pairs(saved.data) do
		expanded[section] = Expand(value)
	end
	for _, quest in pairs(expanded.quests) do
		if quest.finish == false then
			if quest.start then
				local copy = {}
				for key, value in pairs(quest.start) do
					copy[key] = value
				end
				quest.finish = copy
			else
				quest.finish = nil
			end
		end
	end
	local heights = bundled.heights and bundled.heights.npc
	if heights then
		for _, quest in pairs(expanded.quests) do
			if quest.start and quest.start.npc then
				quest.start.z = heights[quest.start.npc]
			end
			if quest.finish and quest.finish.npc then
				quest.finish.z = heights[quest.finish.npc]
			end
		end
		for id, npc in pairs(expanded.npcs or {}) do
			if npc.place then
				npc.place.z = heights[id]
			end
		end
	end
	return expanded
end

local function SmallFake()
	return {
		quests = {
			[900002] = {
				name = "Fresh quest",
				questLevel = 19,
				requiredLevel = 17,
				startedBy = { { 197 } },
				finishedBy = { { 197 } },
				zoneOrSort = 12,
			},
		},
		npcs = {
			[197] = { name = "Giver", spawns = { [12] = { { 49, 42 } } }, zoneID = 12 },
		},
		items = {},
		objects = {},
		zones = { area = { [12] = 1429 } },
	}
end

-- Build a real corpus-sized saved catalogue once and reuse copies of it across every case.
local source = harness.data()
local mirror = harness.questieMirror(source)
local built = harness.load({ questiedb = mirror, version = "0.8.0" })
equal(#built.errors, 0, "corpus build errors: " .. table.concat(built.errors, "\n"))
equal(built.ns.QuestieStatus.state, "questie", "corpus build lands")
local corpusCharDB = built.G.AdventureGuideForeverCharDB
local reference = SyncDecode(corpusCharDB.catalogue, source)

-- Loads the addon with a per-record clock over QuestieSource's table walks and a pauseable QuestieSource timer queue
-- so each test can inspect mid-adoption state, fire callbacks between slices, and measure every tick.
local function LoadSliced(options)
	local charDB = options.charDB and Copy(options.charDB) or nil
	local questiedb = options.questiedb or SmallFake()
	local queue, slices, reads = {}, {}, 0
	local readyFn, deadlineFn, loginMs
	local stepping = false
	local sections = {}
	local function TrackSections(catalogue)
		if type(catalogue) == "table" and type(catalogue.data) == "table" then
			for _, section in pairs(catalogue.data) do
				if type(section) == "table" then
					sections[section] = true
				end
			end
		end
	end
	if charDB then
		TrackSections(charDB.catalogue)
	end
	local h = harness.load({
		version = "0.8.0",
		questiedb = questiedb,
		charDB = charDB,
		setup = function(loaded)
			loaded.framerate = 60
			loaded.frameTime = 1000 / 60
			if options.beforeLoad then
				options.beforeLoad(loaded)
			end
			if options.questie == "ready" then
				loaded.G.Questie = {
					API = {
						isReady = true,
						RegisterOnReady = function(fn)
							fn()
						end,
					},
				}
				loaded.G.QuestieLoader = {
					ImportModule = function()
						return {
							IsDoable = function()
								return true
							end,
						}
					end,
				}
			elseif options.questie == "delayed" then
				loaded.G.Questie = {
					API = {
						isReady = false,
						RegisterOnReady = function(fn)
							readyFn = fn
						end,
					},
				}
				loaded.G.QuestieLoader = {
					ImportModule = function()
						return {
							IsDoable = function()
								return true
							end,
						}
					end,
				}
			end
			local ids = loaded.G.LibQuestieDB.Quest.GetAllIds
			loaded.G.LibQuestieDB.Quest.GetAllIds = function()
				reads = reads + 1
				return ids()
			end
			-- Advance debugprofilestop by RECORD_MS per record walked inside QuestieSource (saved sections and the
			-- finish/height loops over expanded.quests and expanded.npcs).
			local rawPairs = loaded.G.pairs
			loaded.G.pairs = function(t)
				local iter, state, init = rawPairs(t)
				if not stepping and not sections[t] then
					return iter, state, init
				end
				local isSection, count = sections[t] == true, 0
				return function(s, key)
					local nk, nv = iter(s, key)
					if nk ~= nil then
						count = count + 1
						if isSection or count > 20 then
							loaded.clock = loaded.clock + RECORD_MS
						end
					end
					return nk, nv
				end,
					state,
					init
			end
			local rawFire = loaded.fire
			loaded.fire = function(event, ...)
				if event == "PLAYER_LOGIN" then
					local start = loaded.clock
					stepping = true
					rawFire(event, ...)
					stepping = false
					loginMs = loaded.clock - start
					return
				end
				return rawFire(event, ...)
			end
			local after = loaded.G.C_Timer.After
			loaded.G.C_Timer.After = function(delay, fn)
				if delay >= 60 then
					deadlineFn = fn
					return
				end
				if debug.getinfo(fn, "S").source:find("QuestieSource", 1, true) then
					queue[#queue + 1] = fn
					return
				end
				return after(delay, fn)
			end
		end,
	})
	local function stepOne()
		local fn = table.remove(queue, 1)
		if not fn then
			return false
		end
		h.clock = h.clock + h.frameTime
		local start = h.clock
		stepping = true
		h.call(fn)
		stepping = false
		slices[#slices + 1] = h.clock - start
		return true
	end
	local function drain()
		local steps = 0
		while stepOne() do
			steps = steps + 1
			assert(steps < 2000, "QuestieSource timer did not finish")
		end
		h.flush()
		return steps
	end
	local function maxSlice()
		local biggest = 0
		for _, elapsed in ipairs(slices) do
			if elapsed > biggest then
				biggest = elapsed
			end
		end
		return biggest
	end
	return {
		h = h,
		queue = queue,
		slices = slices,
		reads = function()
			return reads
		end,
		loginMs = function()
			return loginMs or 0
		end,
		ready = function()
			h.G.Questie.API.isReady = true
			readyFn()
		end,
		deadline = function()
			deadlineFn()
		end,
		stepOne = stepOne,
		drain = drain,
		maxSlice = maxSlice,
		track = TrackSections,
	}
end

local largestOverall = 0

-- 1. Exact corpus-sized save: PLAYER_LOGIN checks eligibility only; decoding spans many frames with no slice over
-- SLICE_MS, never publishes a partial table, and matches a synchronous decode value for value.
do
	local run = LoadSliced({ charDB = corpusCharDB, questie = "delayed" })
	local h = run.h
	check(run.loginMs() <= SLICE_MS, ("PLAYER_LOGIN stayed within budget: %.2f ms"):format(run.loginMs()))
	equal(h.ns.QuestieStatus.state, "building", "while adopting: state is building")
	equal(h.ns.QuestieStatus.settled, false, "while adopting: settled is false")
	equal(h.ns.QuestieBuilding(), true, "while adopting: QuestieBuilding is true")
	equal(next(h.ns.Data.quests), nil, "while adopting: no partial catalogue published")

	check(run.stepOne(), "first adoption slice runs")
	equal(h.ns.QuestieStatus.state, "building", "after first slice: still building")
	equal(h.ns.QuestieStatus.settled, false, "after first slice: still unsettled")
	equal(next(h.ns.Data.quests), nil, "after first slice: ns.Data still empty")

	run.drain()
	local frames = #run.slices
	local biggest = run.maxSlice()
	if biggest > largestOverall then
		largestOverall = biggest
	end
	check(frames > 50, ("adoption spanned several frames: %d"):format(frames))
	check(biggest <= SLICE_MS, ("no adoption slice exceeded %.2f ms: max %.4f ms"):format(SLICE_MS, biggest))
	equal(h.ns.QuestieStatus.state, "questie", "adopted: state is questie")
	equal(h.ns.QuestieStatus.settled, true, "adopted: settled is true")
	equal(h.ns.QuestieBuilding(), false, "adopted: QuestieBuilding is false")
	equal(run.reads(), 0, "adopted: QuestieDB was never read")
	equal(h.ns.QuestieStatus.timing.adoptedFrames, frames, "timing records adoption frame count")
	check(h.ns.QuestieStatus.timing.adopted > 0, "timing records adoption work")
	local line = h.ns.LoginTiming()
	check(line:find("saved catalogue adopted in", 1, true) ~= nil, "timing line keeps adopted wording: " .. line)
	check(line:find(("over %d frames"):format(frames), 1, true) ~= nil, "timing line reports adoption frames: " .. line)
	for _, section in ipairs({ "quests", "hubs", "npcs", "books", "itemIDs", "sourceItems" }) do
		local same, why = Same(h.ns.Data[section], reference[section], section)
		equal(same, true, "adopted " .. section .. " equals synchronous decode: " .. tostring(why))
	end
	equal(#h.errors, 0, "exact sliced adoption errors: " .. table.concat(h.errors, "\n"))
end

-- 2. Questie ready firing mid-adoption for an exact save: does not start a build, finishes adoption, and plans once
-- with live policy already active.
do
	local run = LoadSliced({ charDB = corpusCharDB, questie = "delayed" })
	local h = run.h
	check(run.stepOne() and run.stepOne(), "two exact adoption slices run")
	equal(h.ns.QuestieStatus.state, "building", "exact mid-adoption: still building")
	run.ready()
	equal(run.reads(), 0, "exact mid-adoption ready: does not read QuestieDB")
	run.drain()
	local biggest = run.maxSlice()
	if biggest > largestOverall then
		largestOverall = biggest
	end
	check(biggest <= SLICE_MS, ("exact mid-adoption max slice %.4f ms"):format(biggest))
	equal(run.reads(), 0, "exact mid-adoption ready: never builds")
	equal(h.ns.QuestieStatus.state, "questie", "exact mid-adoption: lands as questie")
	equal(h.ns.QuestieStatus.settled, true, "exact mid-adoption: settled")
	equal(h.ns.QuestieStatus.timing.built, nil, "exact mid-adoption: no build recorded")
	check(next(h.ns.Data.quests) ~= nil, "exact mid-adoption: adopted quests published")
	equal(#h.errors, 0, "exact mid-adoption errors: " .. table.concat(h.errors, "\n"))
end

-- 3. Questie ready firing mid-adoption for a stale (interim) save: adoption finishes first and publishes the interim
-- catalogue before the fresh build starts and replaces it.
do
	local staleDB = Copy(corpusCharDB)
	staleDB.catalogue.key = staleDB.catalogue.key:gsub("catalogue=%x+", "catalogue=0123abcd")
	local run = LoadSliced({ charDB = staleDB, questie = "delayed" })
	local h = run.h
	check(run.stepOne() and run.stepOne(), "two stale adoption slices run")
	equal(h.ns.QuestieStatus.state, "building", "stale mid-adoption: still building")
	run.ready()
	equal(run.reads(), 0, "stale mid-adoption ready: build waits for adoption")

	local landed = false
	while run.stepOne() do
		if h.ns.QuestieStatus.state == "questie" then
			landed = true
			break
		end
		equal(run.reads(), 0, "stale adoption in progress: no QuestieDB read before landing")
	end
	check(landed, "stale adoption landed")
	equal(run.reads(), 0, "at stale adoption landing: build has not started yet")
	equal(h.ns.Data.quests[900002], nil, "at stale adoption landing: interim catalogue is published")
	check(next(h.ns.Data.quests) ~= nil, "at stale adoption landing: interim quests present")
	check(#run.queue > 0, "at stale adoption landing: deferred build is now queued")

	run.drain()
	check(run.reads() > 0, "after stale adoption: fresh build ran")
	equal(
		h.ns.Data.quests[900002] ~= nil and h.ns.Data.quests[900002].title,
		"Fresh quest",
		"fresh build replaced interim"
	)
	local line = h.ns.LoginTiming()
	check(line:find("saved one adopted in", 1, true) ~= nil, "stale timing line keeps adopted wording: " .. line)
	check(line:find("over ", 1, true) ~= nil, "stale timing line reports frames: " .. line)
	check(line:find("built ", 1, true) ~= nil, "stale timing line reports subsequent build: " .. line)
	equal(#h.errors, 0, "stale mid-adoption errors: " .. table.concat(h.errors, "\n"))
end

-- 4. No-Questie path with a stale save: adoption finishes before the replacement build starts.
do
	local staleDB = Copy(corpusCharDB)
	staleDB.catalogue.key = staleDB.catalogue.key:gsub("catalogue=%x+", "catalogue=0123abcd")
	local run = LoadSliced({ charDB = staleDB })
	local h = run.h
	equal(h.ns.QuestieStatus.state, "building", "no-Questie stale: starts adopting")
	equal(run.reads(), 0, "no-Questie stale: does not read QuestieDB at login")
	local landed = false
	while run.stepOne() do
		if h.ns.QuestieStatus.state == "questie" then
			landed = true
			break
		end
		equal(run.reads(), 0, "no-Questie stale: no build while adopting")
	end
	check(landed, "no-Questie stale: adoption landed first")
	equal(run.reads(), 0, "no-Questie stale: build begins only after adoption lands")
	run.drain()
	check(run.reads() > 0, "no-Questie stale: replacement build ran")
	equal(h.ns.Data.quests[900002].title, "Fresh quest", "no-Questie stale: replacement landed")
	equal(#h.errors, 0, "no-Questie stale errors: " .. table.concat(h.errors, "\n"))
end

-- 5. READY_WAIT firing mid-adoption for a stale save: waits for adoption to land, then builds.
do
	local staleDB = Copy(corpusCharDB)
	staleDB.catalogue.key = staleDB.catalogue.key:gsub("catalogue=%x+", "catalogue=0123abcd")
	local run = LoadSliced({ charDB = staleDB, questie = "delayed" })
	local h = run.h
	check(run.stepOne(), "READY_WAIT stale: first slice")
	run.deadline()
	equal(run.reads(), 0, "READY_WAIT mid-adoption: build waits for adoption")
	local landed = false
	while run.stepOne() do
		if h.ns.QuestieStatus.state == "questie" then
			landed = true
			break
		end
		equal(run.reads(), 0, "READY_WAIT stale: no build while adopting")
	end
	check(landed, "READY_WAIT stale: adoption landed")
	equal(run.reads(), 0, "READY_WAIT stale: build starts after landing")
	run.drain()
	check(run.reads() > 0, "READY_WAIT stale: build ran after landing")
	equal(h.ns.Data.quests[900002].title, "Fresh quest", "READY_WAIT stale: fresh catalogue replaced interim")
	equal(#h.errors, 0, "READY_WAIT stale errors: " .. table.concat(h.errors, "\n"))
end

-- 6. Corrupt saves that pass Shape (because Shape checks one quest) fail during sliced decode and fall back to a
-- normal build without publishing a partial table or raising errors.
do
	-- Pick a quest ID other than the first key next() visits, so Shape passes and decode hits it mid-stream.
	local firstId = next(corpusCharDB.catalogue.data.quests)
	local otherId
	for id in pairs(corpusCharDB.catalogue.data.quests) do
		if id ~= firstId then
			otherId = id
			break
		end
	end
	assert(otherId, "corpus has more than one quest")

	for _, case in ipairs({
		{
			label = "unknown token (synchronous ready)",
			questie = "ready",
			corrupt = function(save)
				save.data.quests[otherId][-999999] = "bad"
			end,
		},
		{
			label = "unknown token (no Questie)",
			questie = nil,
			corrupt = function(save)
				save.data.quests[otherId][-999999] = "bad"
			end,
		},
		{
			label = "unknown token (delayed ready mid-adoption)",
			questie = "delayed",
			fireReady = true,
			corrupt = function(save)
				save.data.quests[otherId][-999999] = "bad"
			end,
		},
		{
			label = "unknown token (delayed ready after failure)",
			questie = "delayed",
			fireReadyAfter = true,
			corrupt = function(save)
				save.data.quests[otherId][-999999] = "bad"
			end,
		},
		{
			label = "non-table quest record (synchronous ready)",
			questie = "ready",
			corrupt = function(save)
				save.data.quests[otherId] = 42
			end,
		},
		{
			label = "decode error (synchronous ready)",
			questie = "ready",
			corrupt = function() end,
			beforeLoad = function(loaded, markThrew)
				local save = loaded.G.AdventureGuideForeverCharDB.catalogue
				local raw, hits = save.fields, 0
				local limit = 0
				for index, name in ipairs(raw) do
					if name == "title" or name == "level" then
						limit = index
					end
				end
				local proxy = {}
				for index = 1, limit do
					proxy[index] = raw[index]
				end
				save.fields = setmetatable(proxy, {
					__index = function(_, key)
						hits = hits + 1
						if hits > 10 then
							markThrew()
							error("corrupt field table")
						end
						return raw[key]
					end,
				})
			end,
		},
	}) do
		local corruptDB = Copy(corpusCharDB)
		case.corrupt(corruptDB.catalogue)
		local threw = false
		local run = LoadSliced({
			charDB = corruptDB,
			questie = case.questie,
			beforeLoad = case.beforeLoad and function(loaded)
				case.beforeLoad(loaded, function()
					threw = true
				end)
			end or nil,
		})
		local h = run.h
		if case.fireReady then
			check(run.stepOne(), case.label .. ": first slice")
			run.ready()
		end
		run.drain()
		if case.beforeLoad then
			check(threw, case.label .. ": decode actually threw an error")
		end
		if case.fireReadyAfter then
			equal(run.reads(), 0, case.label .. ": waits for Questie ready after decode failure")
			equal(h.ns.QuestieStatus.state, "building", case.label .. ": still building before ready")
			equal(next(h.ns.Data.quests), nil, case.label .. ": no partial data published on failure")
			run.ready()
			run.drain()
		end
		check(run.reads() > 0, case.label .. ": fell back to QuestieDB build")
		equal(h.ns.QuestieStatus.state, "questie", case.label .. ": fallback build landed")
		equal(h.ns.QuestieStatus.settled, true, case.label .. ": fallback build settled")
		equal(h.ns.QuestieStatus.timing.adopted, nil, case.label .. ": corrupt save not reported as adopted")
		equal(h.ns.Data.quests[900002].title, "Fresh quest", case.label .. ": fallback built fresh quest")
		equal(#h.errors, 0, case.label .. " errors: " .. table.concat(h.errors, "\n"))
	end
end

-- 7. Start's own Adopt call is sliced too: no save at PLAYER_LOGIN, then a valid save appears before ready triggers
-- Start.
do
	local run = LoadSliced({ questie = "delayed" })
	local h = run.h
	equal(h.ns.QuestieStatus.state, "building", "Start adopt: waits for Questie")
	local lateSave = Copy(corpusCharDB.catalogue)
	run.track(lateSave)
	h.G.AdventureGuideForeverCharDB.catalogue = lateSave
	run.ready()
	equal(h.ns.QuestieStatus.state, "building", "Start adopt: does not decode synchronously in ready")
	equal(next(h.ns.Data.quests), nil, "Start adopt: ns.Data still empty before slices")
	run.drain()
	local frames = #run.slices
	local biggest = run.maxSlice()
	if biggest > largestOverall then
		largestOverall = biggest
	end
	check(frames > 50, ("Start adopt spanned several frames: %d"):format(frames))
	check(biggest <= SLICE_MS, ("Start adopt max slice %.4f ms"):format(biggest))
	equal(run.reads(), 0, "Start adopt: never built from QuestieDB")
	equal(h.ns.QuestieStatus.state, "questie", "Start adopt: lands as questie")
	equal(h.ns.QuestieStatus.settled, true, "Start adopt: settled")
	equal(#h.errors, 0, "Start adopt errors: " .. table.concat(h.errors, "\n"))
end

print(
	("adopt_slice_spec: %d checks passed (largest slice %.4f ms, budget %.2f ms)"):format(
		checks,
		largestOverall,
		SLICE_MS
	)
)
