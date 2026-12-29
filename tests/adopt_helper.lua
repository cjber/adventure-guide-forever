-- Shared helper for specs that drive sliced saved-catalogue adoption frame by frame.
local harness = dofile("tests/harness.lua")
local RECORD_MS = 1 / 64
local M = { ADOPT_MS = 8 }

function M.Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, item in pairs(value) do
		out[key] = M.Copy(item)
	end
	return out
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

local cachedSave, cachedSource

-- Builds a corpus-sized saved catalogue once per process so specs reuse copies without rebuilding it.
function M.CorpusSave()
	if not cachedSave then
		cachedSource = harness.data()
		local built = harness.load({ questiedb = harness.questieMirror(cachedSource), version = "0.8.0" })
		assert(#built.errors == 0, "corpus build errors: " .. table.concat(built.errors, "\n"))
		assert(built.ns.QuestieStatus.state == "questie", "corpus build lands")
		cachedSave = built.G.AdventureGuideForeverCharDB
	end
	return cachedSave, cachedSource
end

-- Loads the addon with a per-record clock over QuestieSource's table walks and a pauseable QuestieSource timer queue
-- so a spec can inspect mid-adoption state, fire callbacks between slices, and measure every tick.
function M.Load(options)
	local charDB = options.charDB and M.Copy(options.charDB) or nil
	if options.prefs then
		charDB = charDB or {}
		for key, value in pairs(options.prefs) do
			charDB[key] = M.Copy(value)
		end
	end
	local queue, slices, reads, decodeOps = {}, {}, 0, 0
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
	local loadOpts = {
		version = "0.8.0",
		questiedb = SmallFake(),
		charDB = charDB,
		db = options.db,
		player = options.player,
		log = options.log,
		completed = options.completed,
		spf = options.spf,
		initialLogin = options.initialLogin,
		setup = function(loaded)
			loaded.framerate = options.framerate or 60
			loaded.frameTime = options.frameTime or (1000 / loaded.framerate)
			if options.beforeLoad then
				options.beforeLoad(loaded)
			end
			if options.questie then
				local ready = options.questie == "ready"
				loaded.G.Questie = {
					API = {
						isReady = ready,
						RegisterOnReady = function(fn)
							if ready then
								fn()
							else
								readyFn = fn
							end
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
						if isSection then
							decodeOps = decodeOps + 1
						end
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
	}
	local h = harness.load(loadOpts)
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
		decodeOps = function()
			return decodeOps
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

return M
