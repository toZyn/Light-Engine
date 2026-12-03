local Psych = {}
local detected = {}

function Psych.clearDetection()
	detected = {}
end

-- LÖVE's virtual filesystem is case-sensitive on every platform.
local function variants(root, directory, song)
	local result = {}
	local fs = love.filesystem
	local dir = root .. "data/" .. directory
	for _, file in ipairs(fs.getDirectoryItems(dir)) do
		local name = file:match("^(.+)%.json$")
		if name then name = name:lower() end
		local suffix
		if name == song then
			suffix = ""
		elseif name and #name > #song + 1 and name:sub(1, #song + 1) == song .. "-" then
			suffix = name:sub(#song + 2)
		end
		if suffix and fs.getInfo(dir .. "/" .. file, "file") then
			local canonical = song .. (suffix == "" and "" or "-" .. suffix) .. ".json"
			if not result[suffix] or file == canonical then result[suffix] = file end
		end
	end
	return result
end

local function detect(root)
	local fs = love.filesystem
	for _, week in ipairs(fs.getDirectoryItems(root .. "weeks")) do
		if week:match("%.json$") and fs.getInfo(root .. "weeks/" .. week, "file") then
			return true
		end
	end

	for _, song in ipairs(fs.getDirectoryItems(root .. "data")) do
		if next(variants(root, song, song:lower())) then return true end
	end
	return false
end

function Psych.root()
	if not (Mods and Mods.currentMod) then return end
	local root = Mods.root .. "/" .. Mods.currentMod .. "/"
	if detected[root] == nil then detected[root] = detect(root) end
	if detected[root] then return root end
end

local function songDirectory(root, parent, song)
	local dir = root .. parent .. "/"
	if love.filesystem.getInfo(dir .. song, "directory") then return song end
	for _, name in ipairs(love.filesystem.getDirectoryItems(dir)) do
		if name:lower() == song then return name end
	end
	return song
end

function Psych.dataDirectory(song)
	local root = Psych.root()
	return "data/" .. (root and songDirectory(root, "data", song) or song)
end

function Psych.alias(key)
	if key == "data/weekList.txt" then return "weeks/weekList.txt" end
	if key == "data/weeks/weeks" then return "weeks" end
	if key == "data/weeks/characters" then return "images/menucharacters" end
	local week = key:match("^data/weeks/weeks/(.+)$")
	if week then return "weeks/" .. week end
	local character = key:match("^data/weeks/characters/(.+)$")
	if character then return "images/menucharacters/" .. character end
	local banner = key:match("^images/menus/storymenu/weeks/(.+)$")
	if banner then return "images/storymenu/" .. banner end
	local slug, resource = key:match("^songs/([^/]+)/(.+)$")
	if slug then
		local root = Psych.root()
		if not root then return end
		if resource == "events.json" then
			return Psych.dataDirectory(slug) .. "/events.json"
		end
		local directory = songDirectory(root, "songs", slug)
		if directory ~= slug then return "songs/" .. directory .. "/" .. resource end
	end
	return key:match("^data/(characters/.+)$") or key:match("^data/(stages/.+)$")
end

local function loadHScript(path, script)
	local source, err = love.filesystem.read(path)
	if not source then return nil, err end
	return function() script.hscriptCall, script.hscriptHas = script._psych.loadHScript(source) end
end

function Psych.prepareVideos(chart)
	local root = Psych.root()
	if not root or not love.filesystem.getInfo(root .. "videos", "directory") then return end
	local referenced = {}
	for _, event in ipairs(chart.events or {}) do
		if event.psych and type(event.v) == "table" then
			for _, value in pairs(event.v) do
				if type(value) == "string" and value:match("^[%w_%-]+$") then referenced[value] = true end
			end
		end
	end
	for _, file in ipairs(love.filesystem.getDirectoryItems(root .. "videos")) do
		local name = file:match("^(.+)%.mp4$")
		if referenced[name] and not love.filesystem.getInfo(paths.getPath("videos/" .. name .. ".ogv"), "file") then
			require("engine-addons.psych-runtime.modules.video-convert").prepare(root .. "videos/" .. file)
		end
	end
end

function Psych.loadScripts(state, handler, song, chart)
	local root = Psych.root()
	if not root then return end
	local globals = require 'engine-addons.psych-runtime.modules.psych.globals'
	globals.prepare(state, chart)
	state.psychLoadedSongPath = song
	local _, chartPath = Psych.chart(song, PlayState.songDifficulty)
	state.psychChartPath = chartPath
	local loaded, loading = {}, {}
	local conductor = state.conductor
	local bpm = chart.bpm or (conductor and conductor.bpm) or 100
	local function load(file)
		local current = loaded[file]
		if current and not current.closed then return current, false end
		if loading[file] or not love.filesystem.getInfo(root .. file, "file") then return end
		loading[file] = true
		local script = Script(root .. file, true, true, true, function(instance)
			instance.psychRegistry = loaded
			instance.psychLoadScript = load
			instance.psychValues = globals.initial(state, chart, root .. file)
			for key, value in pairs(instance.psychValues) do instance:set(key, value) end
			instance._psych = require("funkin.backend.scripts.compat").new(state, instance, true)
			-- A blocked rawset must fail the callback. Returning without mutating the
			-- table can leave a mod looping forever while it tries to empty it.
			instance:isolateLibraries()
			instance:set("rawset", function() error("rawset is unavailable in Psych scripts", 2) end)
		end, file:match("%.hx$") and loadHScript or nil)
		loading[file] = nil
		if script.closed then return end
		loaded[file] = script
		handler:add(script)
		return script, true
	end
	for _, dir in ipairs({"scripts", Psych.dataDirectory(song)}) do
		for _, name in ipairs(love.filesystem.getDirectoryItems(root .. dir)) do
			if name:match("%.lua$") or name:match("%.hx$") then load(dir .. "/" .. name) end
		end
	end
	local function loadNamed(dir, name)
		if type(name) == "string" and name ~= "" and not name:find("[/\\%z]") then
			load(dir .. "/" .. name .. ".lua")
			load(dir .. "/" .. name .. ".hx")
		end
	end
	loadNamed("stages", chart.stage)
	for _, event in ipairs(chart.events or {}) do
		loadNamed("custom_events", event.e)
	end
	if not love.filesystem.getInfo(root .. "custom_notetypes", "directory") then return end
	local SceneJob = require "funkin.backend.scenejob"
	local seenTypes = {}
	for _, notes in pairs(chart.notes or {}) do
		for index, note in ipairs(notes) do
			if note.k and not seenTypes[note.k] then
				seenTypes[note.k] = true
				loadNamed("custom_notetypes", note.k)
			end
			if index % 8192 == 0 then
				SceneJob.poll("Finding compatibility scripts")
			end
		end
	end
end

function Psych.difficultyKey(name)
	return (name or ""):gsub("[~&;:<>#%s]", "-"):gsub([=[[.,'"%%?!]]=], ""):lower()
end

function Psych.weekLocked(week)
	local previous = week.weekBefore
	local completed = game.save.data.psychCompletedWeeks
	return not week.startUnlocked and type(previous) == "string" and previous ~= ""
		and not (completed and completed[previous])
end

function Psych.completeWeek(week)
	if week == "" or not Psych.root() then return end
	local completed = game.save.data.psychCompletedWeeks or {}
	completed[week] = true
	game.save.data.psychCompletedWeeks = completed
end

function Psych.vocals(song, playerSuffix, opponentSuffix, getVoices)
	getVoices = getVoices or paths.getVoices
	local player = getVoices(song, playerSuffix or "Player") or getVoices(song)
	return player, getVoices(song, opponentSuffix or "Opponent")
end

function Psych.chart(song, difficulty)
	local root = Psych.root()
	if not root then return end
	local directory = songDirectory(root, "data", song)
	local diff = Psych.difficultyKey(difficulty)
	local charts = variants(root, directory, song)
	local file
	if diff == "" or diff == "normal" then
		file = charts[""] or charts.normal
	else
		file = charts[diff] or charts[(difficulty or ""):lower()]
	end
	if file then
		local key = "data/" .. directory .. "/" .. file:sub(1, -6)
		return key, root .. key .. ".json"
	end
end

function Psych.difficulties(song)
	local result = {}
	local root = Psych.root()
	if not root then return result end
	local directory = songDirectory(root, "data", song)
	local charts = variants(root, directory, song)
	if charts[""] or charts.normal then result[#result + 1] = "Normal" end
	for suffix in pairs(charts) do
		if suffix ~= "" and suffix ~= "normal" then result[#result + 1] = suffix end
	end
	table.sort(result)
	return result
end

return Psych
