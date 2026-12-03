local FreeplayState = State:extend("FreeplayState")
local Psych = require "engine-addons.psych-runtime.modules.adapter"
local Difficulties = require "funkin.backend.difficulties"
FreeplayState.curDifficulty = 2

function FreeplayState:enter()
	Parser.clearCache(false)
	self.notCreated = false

	self.script = Script("data/states/freeplay", false)
	local event = self.script:call("create")
	if event == Script.Event_Cancel then
		FreeplayState.super.enter(self)
		self.notCreated = true
		self.script:call("postCreate")
		return
	end

	-- Update Presence
	if Discord then
		Discord.changePresence({details = "In the Menus", state = "Freeplay Menu"})
	end

	self.lerpScore = 0
	self.intendedScore = 0

	self.persistentUpdate = true
	self.persistentDraw = true

	self.bg = Sprite(0, 0, paths.getImage('menus/menuDesat'))
	self:add(util.responsiveBG(self.bg))

	self.songs = MenuList(paths.getSound('scrollMenu'), true)
	self.songs.changeCallback = function() self:changeDiff(0) end
	self.songs.selectCallback = bind(self, self.openSong)
	self:loadSongs()
	self:add(self.songs)

	if #self.songs.members == 0 then
		self.noSongTxt = AtlasText(0, 0, 'No songs here', "bold")
		self.noSongTxt:screenCenter()
		self:add(self.noSongTxt)
	end

	self.scoreText = Text(game.width * 0.7, 5, "", paths.getFont("vcr.ttf", 32),
		Color.WHITE, "right")
	self.scoreText.antialiasing = false

	self.scoreBG = Graphic(self.scoreText.x - 6, 0, 1, 66, Color.BLACK)
	self.scoreBG.alpha = 0.6
	self:add(self.scoreBG)

	self.diffText = Text(self.scoreText.x, self.scoreText.y + 36, "DIFFICULTY",
		paths.getFont("vcr.ttf", 24))
	self.diffText.antialiasing = false
	self:add(self.diffText)
	self:add(self.scoreText)

	if love.system.getDevice() == "Mobile" then
		self.buttons = util.createButtons(self.noSongTxt and "b" or "lrudab")
		self:add(self.buttons)
	end

	self.throttles = {}
	self.throttles.left = Throttle:make({controls.down, controls, "ui_left"})
	self.throttles.right = Throttle:make({controls.down, controls, "ui_right"})

	if #self.songs.members > 0 then
		self.songs.curSelected = math.min(#self.songs.members, self.songs.curSelected)
		self.songs:changeSelection()
		self.bg.color = self.songs:getSelected().bgColor
	end

	FreeplayState.super.enter(self)

	self.script:call("postCreate")
end

function FreeplayState:openSong(song)
	PlayState.storyMode = false
	PlayState.META = song.meta
	PlayState.psychDifficultyList = song.meta.psychDifficultyList or {'Easy','Normal','Hard'}
	local diff = song.diffs[FreeplayState.curDifficulty] or "normal"
	if game.keys.pressed.SHIFT then
		local ok, err = PlayState.loadSong(song.songName, diff)
		if not ok then
			self.songs.lock = false
			util.playSfx(paths.getSound('cancelMenu'))
			return false, err
		end
		PlayState.storyDifficulty = diff
		game.switchState(ChartingState())
	else
		self.skipTransOut = false
		self.transOut = self.transOut or TransitionData(0.18)
		game.switchState(LoadState(PlayState.deferred(false, song.songName, diff)))
	end
	return true
end

function FreeplayState:update(dt)
	self.script:call("update", dt)
	if self.notCreated then
		FreeplayState.super.update(self, dt)
		self.script:call("postUpdate", dt)
		return
	end

	self.lerpScore = util.coolLerp(self.lerpScore, self.intendedScore, 24, dt)
	if math.abs(self.lerpScore - self.intendedScore) <= 10 then
		self.lerpScore = self.intendedScore
	end
	local dispScore = math.floor(self.lerpScore)
	if self._lastDispScore ~= dispScore then
		self._lastDispScore = dispScore
		self.scoreText.content = "PERSONAL BEST: " .. util.formatNumber(dispScore)
		self:positionHighscore()
	end

	if not self.songs.lock then
		if #self.songs.members > 0 and self.throttles then
			if self.throttles.left:check() then self:changeDiff(-1) end
			if self.throttles.right:check() then self:changeDiff(1) end
			if controls:pressed("debug_1") then
				local selected = self.songs:getSelected()
				if selected then
					local diff = selected.diffs[FreeplayState.curDifficulty] or "normal"
					PlayState.storyMode = false
					PlayState.META = selected.meta
					if not PlayState.loadSong(selected.songName, diff) then
						self.songs.lock = false
						util.playSfx(paths.getSound('cancelMenu'))
						return
					end
					PlayState.storyDifficulty = diff
					game.switchState(ChartingState())
					return
				end
			end
		end
		if controls:pressed("back") then
			self.songs.lock = true
			util.playSfx(paths.getSound('cancelMenu'))
			game.switchState(MainMenuState())
		end
	end

	if #self.songs.members > 0 then
		local colorBG = self.songs:getSelected().bgColor
		self.bg.color = Color.lerpDelta(self.bg.color, colorBG, 3, dt)
	end
	FreeplayState.super.update(self, dt)

	self.script:call("postUpdate", dt)
end

function FreeplayState:closeSubstate()
	FreeplayState.super.closeSubstate(self)
end

function FreeplayState:changeDiff(change)
	local songDiffs = self.songs:getSelected().diffs
	if change == nil then change = 0 end

	FreeplayState.curDifficulty = FreeplayState.curDifficulty + change
	FreeplayState.curDifficulty = (FreeplayState.curDifficulty - 1) % #songDiffs + 1

	self.intendedScore = Highscore.getScore(self.songs:getSelected().songName,
		songDiffs[FreeplayState.curDifficulty])

	self.diffText.content = songDiffs[FreeplayState.curDifficulty]:upper()
	if #songDiffs > 1 then
		self.diffText.content = "< " .. self.diffText.content .. " >"
	end

	self:positionHighscore()
end

function FreeplayState:positionHighscore()
	self.scoreText.x = game.width - self.scoreText:getWidth() - 6
	self.scoreBG.width = self.scoreText:getWidth() + 12
	self.scoreBG.x = self.scoreText.x - 6
	self.diffText.x = math.floor(self.scoreBG.x + (self.scoreBG.width - self.diffText:getWidth()) / 2)
end

local function trimEntry(line)
	if type(line) ~= "string" then return "" end
	line = line:gsub("^%s+", ""):gsub("%s+$", "")
	if line == "" or line:sub(1, 1) == "#" or line:sub(1, 2) == "//" then
		return ""
	end
	return line
end

function FreeplayState:loadSongs()
	local listData, func = nil, Mods.currentMod and paths.getMods or function(...)
		return paths.getPath(..., false)
	end
	local data, seenSongs, dont = {}, {}
	local function addSongMeta(songEntry, weekDiffs)
		local songName = type(songEntry) == "table" and songEntry[1] or songEntry
		local clean = trimEntry(songName)
		if clean == "" then return end
		local key = paths.formatToSongPath(clean)
		if seenSongs[key] then return end
		seenSongs[key] = true
		local meta = Parser.getMeta(clean)
		local hasMetaFile = paths.exists(paths.getPath('songs/' .. key .. '/meta.json'), 'file')
		if not hasMetaFile and type(songEntry) == "table" then
			if type(songEntry[2]) == "string" and songEntry[2] ~= "" then
				meta.icon = songEntry[2]
			end
			if type(songEntry[3]) == "table" and #songEntry[3] >= 3 then
				meta.color = {
					(tonumber(songEntry[3][1]) or 255) / 255,
					(tonumber(songEntry[3][2]) or 255) / 255,
					(tonumber(songEntry[3][3]) or 255) / 255
				}
			end
			if type(weekDiffs) == "table" and #weekDiffs > 0 then
				meta.difficulties = weekDiffs
			end
		end
		meta.psychDifficultyList = weekDiffs or {'Easy','Normal','Hard'}
		table.insert(data, meta)
	end

	local function parseWeekDiffs(rawDiffs)
		if type(rawDiffs) == "table" and #rawDiffs > 0 then return rawDiffs end
		if type(rawDiffs) == "string" then
			local parsed = {}
			for part in rawDiffs:gmatch("([^,]+)") do
				local t = trimEntry(part)
				if t ~= "" then table.insert(parsed, t) end
			end
			if #parsed > 0 then return parsed end
		end
		return nil
	end

	if paths.exists(func('data/freeplayList.txt'), 'file') then
		listData = paths.getText('freeplayList')
	elseif paths.exists(func('data/freeplaySonglist.txt'), 'file') then
		listData = paths.getText('freeplaySonglist')
	else
		if paths.exists(func('data/weekList.txt'), 'file') then
			listData = (paths.getText('weekList') or ""):gsub('\r', ''):split('\n')
			for _, rawWeek in pairs(listData) do
				local week = trimEntry(rawWeek)
				if week ~= "" then
					local weekData = paths.getJSON('data/weeks/weeks/' .. week)
					if weekData and not weekData.hide_fm and not weekData.hideFreeplay and type(weekData.songs) == "table" then
						local wdiffs = parseWeekDiffs(weekData.difficulties)
						for _, song in ipairs(weekData.songs) do
							addSongMeta(song, wdiffs)
						end
					end
				end
			end
		else
			for _, name in pairs(paths.getItems('data/weeks/weeks', 'file', 'json',
				not Mods.currentMod, true, Mods.currentMod)) do
				local weekData = paths.getJSON('data/weeks/weeks/' .. name:withoutExt())
				if weekData and not weekData.hide_fm and not weekData.hideFreeplay and type(weekData.songs) == "table" then
					local wdiffs = parseWeekDiffs(weekData.difficulties)
					for _, song in ipairs(weekData.songs) do
						addSongMeta(song, wdiffs)
					end
				end
			end
		end
		dont = true
	end

	if not dont and listData then
		listData = listData:gsub('\r', ''):split('\n')
		for _, song in ipairs(listData) do
			addSongMeta(song)
		end
	end

	-- Auto-discover songs inside active mod's songs/ folder so mods work with zero list setup!
	if Mods.currentMod then
		local modSongsDir = paths.getMods('songs')
		if paths.exists(modSongsDir, 'directory') then
			local psych = Psych.root()
			for _, folder in ipairs(love.filesystem.getDirectoryItems(modSongsDir)) do
				local songDir = modSongsDir .. '/' .. folder
				if paths.exists(songDir, 'directory') and not seenSongs[paths.formatToSongPath(folder)]
					and (not psych or #Difficulties.forSong(folder) > 0) then
					if paths.exists(songDir .. '/charts', 'directory')
						or paths.exists(songDir .. '/Inst.ogg', 'file')
						or paths.exists(songDir .. '/Inst.wav', 'file')
						or paths.exists(songDir .. '/Inst.mp3', 'file')
						or paths.exists(songDir .. '/meta.json', 'file') then
						local meta = Parser.getMeta(folder)
						-- Infer difficulties from charts/*.json if meta.json wasn't provided
						if not paths.exists(songDir .. '/meta.json', 'file')
							and paths.exists(songDir .. '/charts', 'directory') then
							local foundDiffs = {}
							for _, cf in ipairs(love.filesystem.getDirectoryItems(songDir .. '/charts')) do
								if cf:endsWith('.json') and cf ~= 'meta.json' and cf ~= 'events.json' then
									local dname = cf:withoutExt():gsub("^%l", string.upper)
									table.insert(foundDiffs, dname)
								end
							end
							if #foundDiffs > 0 then
								meta.difficulties = foundDiffs
							end
						end
						seenSongs[paths.formatToSongPath(folder)] = true
						table.insert(data, meta)
					end
				end
			end
		end
	end

	if #data > 0 then
		for i = 1, #data do
			local songText = AtlasText(0, 0,
				data[i].displayName, "bold")

			songText.diffs = data[i].difficulties
			songText.songName = data[i].song
			songText.bgColor = data[i].color

			local icon = HealthIcon(data[i].icon)
			icon:updateHitbox()

			if songText:getWidth() > 980 then
				local textScale = 980 / songText:getWidth()
				songText.origin.x = 0
				songText.scale.x = textScale
			end
			songText.meta = data[i]

			self.songs:add(songText, icon)
		end
	end
end

function FreeplayState:leave()
	self.script:call("leave")
	if self.throttles then
		for _, v in pairs(self.throttles) do v:destroy() end
		self.throttles = nil
	end
	self.script:call("postLeave")
	self.script:close()
end

return FreeplayState
