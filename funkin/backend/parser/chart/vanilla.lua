local SceneJob = require "funkin.backend.scenejob"
local vanilla = {name = "Vanilla/Psych"}

local function getFromMeta(data, tbl)
	Parser.pset(tbl, "song", data.songName or data.song or data.name)
	Parser.pset(tbl, "stage", data.stage)
	local metaSkin = type(data.skin) == "table" and (data.skin.skin or data.skin.name) or data.skin
	Parser.pset(tbl, "skin", metaSkin)

	Parser.pset(tbl, "difficulties", data.difficulties)

	local char = data.characters or data
	Parser.pset(tbl, "player1", char.player)
	Parser.pset(tbl, "player2", char.opponent)
	Parser.pset(tbl, "gfVersion", char.girlfriend)
end

local function appendPsychEvents(rawEvents, events, seen)
	if type(rawEvents) ~= "table" then return end
	local list = rawEvents
	if #list == 0 then
		if type(list.song) == "table" and type(list.song.events) == "table" then
			list = list.song.events
		elseif type(list.events) == "table" then
			list = list.events
		end
	end
	if type(list) ~= "table" then return end

	for _, e in ipairs(list) do
		if type(e) == "table" then
			local etime = tonumber(e[1]) or 0
			if type(e[2]) == "table" then
				for _, i in ipairs(e[2]) do
					if type(i) == "table" and i[1] ~= nil then
						local eevent = tostring(i[1])
						local v1, v2 = i[2], i[3]
						local sig = string.format("%.4f|%s|%s|%s", etime, eevent, tostring(v1 or ""), tostring(v2 or ""))
						if not seen[sig] then
							seen[sig] = true
							table.insert(events, {
								t = etime,
								e = eevent,
								v = {v1, v2},
								psych = true
							})
						end
					end
				end
			elseif type(e[2]) == "string" then
				local eevent = e[2]
				local v1, v2 = e[3], e[4]
				local sig = string.format("%.4f|%s|%s|%s", etime, eevent, tostring(v1 or ""), tostring(v2 or ""))
				if not seen[sig] then
					seen[sig] = true
					table.insert(events, {
						t = etime,
						e = eevent,
						v = {v1, v2},
						psych = true
					})
				end
			end
		end
	end
end

local legacyNoteTypes = {"Alt Animation", "Hey!", "Hurt Note", "GF Sing", "No Animation"}

local function getStuff(data, eventData, inlineEvents, bpm, psych, consume, psychLayout)
	local dad, bf, events, timeChanges, sectionChanges, sections =
		{}, {}, {}, {}, {}, {}

	local time, steps, total, add, focus, lastFocus = 0, 0, 0
	table.insert(timeChanges, Parser.newTimeChange(0, bpm))
	timeChanges[1].stepCrotchet, timeChanges[1].id =
		((60 / bpm) * 1000) / 4, 0
	local lastSectionBeats = 0

	local seenEvents = {}
	appendPsychEvents(eventData, events, seenEvents)
	if inlineEvents and inlineEvents ~= eventData then
		appendPsychEvents(inlineEvents, events, seenEvents)
	end

	for i, s in ipairs(data) do
		sections[#sections + 1] = {
			step = steps, mustHitSection = s.mustHitSection == true,
			altAnim = s.altAnim == true, gfSection = s.gfSection == true
		}
		if s.sectionNotes then
			for noteIndex, n in ipairs(s.sectionNotes) do
				local column = n[2]
				if psychLayout and column < 0 then
					if inlineEvents == nil then
						appendPsychEvents({{n[1], n[3], n[4], n[5]}}, events, seenEvents)
					end
				else
					local kind = n[4]
					if psychLayout and type(kind) == "number" then kind = legacyNoteTypes[kind] end
					local gf = kind == "gf" or kind == "GF Sing"
					local hit = psych or s.mustHitSection
					if column > 3 then hit = not hit end
					local animSuffix
					if psychLayout then
						animSuffix = (not hit and s.altAnim) and "-alt" or ""
						gf = gf or (s.gfSection == true and (hit == true) == (s.mustHitSection == true))
						if type(kind) ~= "string" then kind = nil end
					elseif kind == true or kind == 1 or kind == "Alt Animation" or (not hit and s.altAnim) then
						kind = "alt"
					elseif gf or type(kind) ~= "string" then
						kind = nil
					end

					local newNote = {
						t = n[1],
						d = column % 4,
						l = n[3],
						gf = gf or (not psychLayout and s.gfSection),
						animSuffix = animSuffix
					}
					if kind ~= nil then newNote.k = kind end
					table.insert(hit and bf or dad, newNote)
				end
    if consume then s.sectionNotes[noteIndex] = nil end
    if noteIndex % 4096 == 0 then
     collectgarbage("step",128)
     SceneJob.poll("Preparing chart notes")
    end
			end

			focus = s.gfSection and 2 or (s.mustHitSection and 0 or 1)
			if focus ~= lastFocus then
				table.insert(events, {
					t = time,
					e = "FocusCamera",
					v = focus
				})
				lastFocus = focus
			end
			if s.changeBPM and s.bpm ~= nil and s.bpm ~= bpm then
				bpm, total = s.bpm, total + 1

				local timeChange = Parser.newTimeChange(time or 0, bpm)
				timeChange.step = steps
				timeChange.stepCrotchet = ((60 / bpm) * 1000) / 4
				timeChange.id = total

				if #sectionChanges > 0 then
					timeChange.n, timeChange.d =
						sectionChanges[#sectionChanges].n, sectionChanges[#sectionChanges].d
				end

				table.insert(timeChanges, timeChange)
			end

			add = s.sectionBeats and s.sectionBeats * 4 or 16
			steps = steps + add
			local stepCrotchet = timeChanges[#timeChanges].stepCrotchet
			time = time + stepCrotchet * add
		end
	end

	if #timeChanges > 1 then table.sort(timeChanges, Parser.sortByTime) end

	return {enemy = dad, player = bf}, events, timeChanges, sections
end

function vanilla.parse(data, events, meta, diff, options)
	if type(data) ~= "table" then
		error("chart root must be a JSON object", 0)
	end
	local baseData = data.song
	if baseData ~= nil and type(baseData) ~= "table" and type(baseData) ~= "string" then
		error("field 'song' must be a table or string", 0)
	end
	local consume = options and options.consume == true
 data = type(baseData) == "table" and baseData or data
 if not consume then
  local copy = {}
  for key,value in pairs(data) do copy[key]=value end
  data=copy
 end

	local diffKey = type(diff) == "string" and diff:lower() or "normal"
	if type(data.speed) == "table" then
		data.speed = tonumber(data.speed[diffKey] or data.speed.normal or data.speed.default) or 1
	elseif data.speed ~= nil then
		data.speed = tonumber(data.speed) or 1
	end
	if data.stage == nil and type(data.stageDefault) == "string" then
		data.stage = data.stageDefault
	end

	local chart = Parser.getDummyChart()

	Parser.pset(chart, "song", data.song)

	if meta then getFromMeta(meta, chart) end

	Parser.pset(chart, "bpm", data.bpm)
	Parser.pset(chart, "speed", data.speed)

	local rawSkin = type(data.skin) == "table" and (data.skin.skin or data.skin.name) or data.skin
	Parser.pset(chart, "stage", data.stage)
	Parser.pset(chart, "skin", rawSkin)
	Parser.pset(chart, "arrowSkin", data.arrowSkin)
	Parser.pset(chart, "disableNoteRGB", data.disableNoteRGB)
	Parser.pset(chart, "needsVoices", data.needsVoices)

	Parser.pset(chart, "player1", data.player1)
	Parser.pset(chart, "player2", data.player2)
	Parser.pset(chart, "gfVersion", data.gfVersion or data.player3)

	local song = paths.formatToSongPath(chart.song)
	if not chart.stage then
		switch(song, {
			["test"] = function() chart.stage = "test" end,
			[{"spookeez", "south", "monster"}] = function() chart.stage = "spooky" end,
			[{"pico", "philly-nice", "blammed"}] = function() chart.stage = "philly" end,
			[{"satin-panties", "high", "milf"}] = function() chart.stage = "limo" end,
			[{"cocoa", "eggnog"}] = function() chart.stage = "mall" end,
			["winter-horrorland"] = function() chart.stage = "mall-evil" end,
			[{"senpai", "roses"}] = function() chart.stage = "school" end,
			["thorns"] = function() chart.stage = "school-evil" end,
			[{"ugh", "guns", "stress"}] = function() chart.stage = "tank" end,
			default = function() chart.stage = "stage" end
		})
	end
	if not chart.skin then
		switch(chart.stage, {
			[{"school", "school-evil"}] = function() chart.skin = "default-pixel" end,
			default = function() chart.skin = "default" end
		})
	end
	if not chart.gfVersion then
		switch(chart.stage, {
			["limo"] = function() chart.gfVersion = "gf-car" end,
			[{"mall", "mall-evil"}] = function() chart.gfVersion = "gf-christmas" end,
			[{"school", "school-evil"}] = function() chart.gfVersion = "gf-pixel" end,
			["tank"] = function()
				chart.gfVersion = song == "stress" and "pico-speaker" or "gf-tankmen"
			end,
			default = function() chart.gfVersion = "gf" end
		})
	end

	local rawNotes = data.notes
	if rawNotes ~= nil and type(rawNotes) ~= "table" then
		error("field 'notes' must be a table", 0)
	end
	if type(rawNotes) == "table" and #rawNotes == 0 and next(rawNotes) ~= nil then
		local picked = rawNotes[diffKey] or rawNotes.normal or rawNotes.default
		if type(picked) ~= "table" then
			for _, v in pairs(rawNotes) do
				if type(v) == "table" then
					picked = v
					break
				end
			end
		end
		rawNotes = picked
	end

	if rawNotes then
		chart.notes, chart.events, chart.timeChanges, chart.sections =
			getStuff(rawNotes, events, data.events, chart.bpm,
				type(data.format) == "string" and data.format:match("^psych"), consume,
				options and options.psychLayout)
	end

	return chart
end

return vanilla
