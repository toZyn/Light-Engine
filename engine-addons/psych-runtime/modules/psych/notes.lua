local Notes = {}
local Reflection = require "engine-addons.psych-runtime.modules.psych.reflection"
local PsychSkin = require "engine-addons.psych-runtime.modules.psych.note-skin"
local TimeIndex = require "funkin.backend.timeindex"
local receptorFields = {x = true, y = true, angle = true, alpha = true, visible = true, direction = true}
local noteFields = {
	noteType = "type", noteData = "direction", ignoreNote = "ignoreNote", noAnimation = "noAnimation",
	wasGoodHit = "wasGoodHit", tooLate = "tooLate", alpha = "alpha", visible = "visible",
	gfNote = "gf", hitHealth = "hitHealth", missHealth = "missHealth",
	hitCausesMiss = "hitCausesMiss", noMissAnimation = "noMissAnimation",
	-- Fields Psych mods read and do arithmetic with in note callbacks. Leaving them
	-- out answered nil, which surfaced as "attempt to perform arithmetic on a nil
	-- value" inside otherwise healthy onCreate/onStepHit handlers.
	speed = "speed", angle = "angle", offsetX = "offsetX",
	offsetY = "offsetY", scaleX = "scaleX", scaleY = "scaleY", column = "direction",
	sustainNote = "sustainNote", animationPlayed = "animationPlayed",
	hitByOpponent = "hitByOpponent", prevNote = "prevNote", nextNote = "nextNote",
	rating = "rating", hits = "hits", misses = "misses", animSuffix = "animSuffix",
}
local editable = {
	ignoreNote = true, noAnimation = true, alpha = true, visible = true, gfNote = true,
	hitHealth = true, missHealth = true, hitCausesMiss = true, noMissAnimation = true,
	speed = true, offsetX = true, offsetY = true, scaleX = true, scaleY = true,
	animSuffix = true, angle = true,
}
-- Psych leaves these at 0/false on a fresh note; returning nil here is what broke
-- mods that immediately use the value in arithmetic.
local defaults = {
	hitHealth = 0.023, missHealth = 0.0475, hitCausesMiss = false, noMissAnimation = false,
	gfNote = false, speed = 1, angle = 0, offsetX = 0, offsetY = 0,
	scaleX = 1, scaleY = 1, column = 0, hits = 0, misses = 0,
}

function Notes.applyType(note, noteType, mustPress)
	note.type = noteType
	if noteType == "Alt Animation" then
		note.animSuffix = "-alt"
	elseif noteType == "No Animation" then
		note.noAnimation, note.noMissAnimation = true, true
	elseif noteType == "GF Sing" then
		note.gf = true
	elseif noteType == "Hurt Note" then
		note.ignoreNote, note.psychIgnoreNote = mustPress, mustPress
		note.hitCausesMiss, note.missHealth = true, 0.1
	end
end

function Notes.note(note, playerField, state)
	-- Keep extra script fields on the note so every proxy sees the same values.
	local extra = note.psychProperties or {}
	note.psychProperties = extra
	local function basePosition(key)
		local field = note.parent
		local lane = field and field.lanes[note.direction + 1]
		if not lane then return 0, 1 end
		local receptor = lane.receptor
		local scale = field.groupScale[key] * lane.scale[key]
		if key == "y" and field.downscroll then scale = -scale end
		local origin = field.groupOrigin[key]
		local offset = field[key] + lane[key]
		if key == "x" then offset = offset - field.__offsetX end
		offset = origin + (offset - origin) * field.groupScale[key]
		local position = receptor[key] + receptor.noteOffsets[key]
		if key == "y" then
			position = position + Note.toPos(note.time - field.time + field.offsetTime, field.speed * lane.speed * note.speed)
		end
		return offset + position * scale, scale
	end
	local proxy
	proxy = setmetatable({}, {
		__index = function(_, key)
			if key == "x" or key == "y" then
				local position, scale = basePosition(key)
				return position + note[key] * scale
			end
			if note.scale and (key == "scaleX" or key == "scaleY") then return note.scale[key:sub(-1):lower()] end
			if key == "scale" then return note.scale end
			if key == "offsetX" or key == "offsetY" then return note[key] or 0 end
			if key == "noteSplashDisabled" then return note.psychSplashDisabled == true end
			if key == "texture" then return note.skin.psychTexture or (state and state.psychArrowSkin) or "" end
			if key == "strumTime" then return note.time * 1000 end
			if key == "sustainLength" then return (note.sustainTime or 0) * 1000 end
			if key == "mustPress" then return note.parent == playerField end
			if key == "isSustainNote" then return false end
			if key == "noteType" then return note.type or "" end
			if key == "extraParams" then return extra end
			local native = noteFields[key]
			if native then
				local value = note[native]
				if value ~= nil then return value end
				return defaults[key]
			end
			-- Psych exposes a fixed set of numeric note fields. Answering nil for a
			-- known one is what turned into "arithmetic on a nil value" inside the
			-- mod, far from the read that caused it.
			if defaults[key] ~= nil then return defaults[key] end
			return extra[key]
		end,
		__newindex = function(_, key, value)
			if key == "x" or key == "y" then
				local position, scale = basePosition(key)
				if type(value) == "number" and scale ~= 0 then note[key] = (value - position) / scale end
				return
			end
			if note.scale and (key == "scaleX" or key == "scaleY") then
				if type(value) == "number" then note.scale[key:sub(-1):lower()] = value end
				return
			end
			if key == "noteData" or key == "column" then
				if type(value) ~= "number" or value < 0 or value % 1 ~= 0 then return end
				local direction = value % 4
				if direction == note.direction then return end
				local x, y, alpha = note.x, note.y, note.alpha
				local sx, sy, sz = note.scale.x, note.scale.y, note.scale.z
				note:setSkin(note.skin, direction)
				note.x, note.y, note.alpha = x, y, alpha
				note.scale:set(sx, sy, sz)
				return
			end
			if key == "sustainLength" then
				local length = tonumber(value)
				if length and length >= 0 and length < math.huge then note:setSustainTime(length / 1000) end
				return
			end
			if key == "noteType" then
				if type(value) == "string" and value ~= note.type then
					Notes.applyType(note, value, note.parent == playerField)
				end
				return
			end
			if key == "noteSplashDisabled" then note.psychSplashDisabled = value == true; return end
			if key == "texture" and state then
				local base = note.parent and note.parent.skin or note.skin
				local skin = PsychSkin.resolve(state, base, value)
				if skin then
					if value ~= "" then skin = PsychSkin.withoutRgb(state, skin) end
					note:setSkin(skin)
				end
				return
			end
			local native = noteFields[key]
			if not editable[key] and not (native and editable[native]) then
				-- Psych lets mods stash anything on a note (onSpawnNote callbacks are
				-- the usual place). Remember it and keep the callback alive.
				extra[key] = value
				return
			end
			if key == "ignoreNote" then note.psychIgnoreNote = true end
			if key == "hitHealth" or key == "missHealth" then
				value = tonumber(value) or value
			end
			note[native or key] = value
		end
	})
	return proxy
end

local function receptor(field, index)
	local lane = field and field.lanes[index]
	if not lane then return end
	local object = lane.receptor
	local function transform(key)
		local scale = field.groupScale[key] * field.scale[key]
		if key == "y" and field.downscroll then scale = -scale end
		local origin = field.groupOrigin[key]
		local offset = field[key] + lane[key]
		if key == "x" then offset = offset - field.__offsetX end
		offset = origin + (offset - origin) * field.groupScale[key]
		return scale, offset
	end
	return setmetatable({}, {
		__index = function(_, key)
			if key == "x" or key == "y" then
				local scale, offset = transform(key)
				return offset + object[key] * scale
			end
			if key == "direction" then return 90 + object.directions.z end
			if key == "scale" or receptorFields[key] then return object[key] end
		end,
		__newindex = function(_, key, value)
			if not receptorFields[key] then
				-- Receptors answer extra reads from the native object; writes the engine
				-- cannot model land there directly instead of killing the callback.
				pcall(function() object[key] = value end)
				return
			end
			if key == "x" or key == "y" then
				local scale, offset = transform(key)
				if scale == 0 then return end
				value = (value - offset) / scale
			end
			if key == "direction" then object.directions.z = value - 90
			else object[key] = value end
		end
	})
end

function Notes.prepare(state, chart)
	state.psychChartNotes = chart.notes
	state.psychNoteEntries = setmetatable({}, {__mode = "kv"})
	state.psychPendingNotes = nil
end

local function pendingNotes(state)
	local chart = state.psychChartNotes
	if not chart then return {} end

	local player, enemy = state.playerNotefield, state.enemyNotefield
	local cache = state.psychPendingNotes
	local playerQueue, enemyQueue = player and player.chartNotes, enemy and enemy.chartNotes
	local playerIndex, enemyIndex = player and player.chartIndex, enemy and enemy.chartIndex
	if cache and cache.playerQueue == playerQueue and cache.enemyQueue == enemyQueue
		and cache.playerIndex == playerIndex and cache.enemyIndex == enemyIndex then return cache.entries end

	local entries = {}
	local function collect(queue, first, mustPress, field)
		for index = first, #queue do
			local note = queue[index]
			local entry = state.psychNoteEntries[note] or {t = note.t, note = note}
			entry.mustPress, entry.field, entry.index = mustPress, field, index
			state.psychNoteEntries[note] = entry
			entries[#entries + 1] = entry
		end
	end
	collect(enemyQueue or chart.enemy or {}, enemyIndex or 1, false, enemyQueue and enemy)
	collect(playerQueue or chart.player or {}, playerIndex or 1, true, player)
	TimeIndex.sort(entries)
	state.psychPendingNotes = {entries = entries, playerQueue = playerQueue, enemyQueue = enemyQueue,
		playerIndex = playerIndex, enemyIndex = enemyIndex}
	return entries
end

function Notes.applyPending(state)
	if not state.psychPendingNotes then return state.psychChartNotes end
	local chart = {player = {}, enemy = {}}
	local entries = state.psychPendingNotes.entries
	TimeIndex.sort(entries)
	for _, entry in ipairs(entries) do
		local queue = entry.mustPress and chart.player or chart.enemy
		queue[#queue + 1] = entry.note
	end
	return chart
end

local function ownedQueue(field)
	if field.psychOwnedQueue ~= field.chartNotes then
		local queue = {}
		for index, note in ipairs(field.chartNotes) do queue[index] = note end
		field.chartNotes = queue
		field.psychOwnedQueue = queue
	end
	return field.chartNotes
end

local function updatePending(state, entry, note, mustPress)
	if entry.removed then return end
	local side = entry.mustPress and "playerNotefield" or "enemyNotefield"
	local source = entry.field or state[side]
	if source then
		local queue = source.chartNotes
		local index = entry.index
		-- HScript can retain a note reference while the queue advances or
		-- another script moves a different note ahead of it.
		if not index or index < source.chartIndex or queue[index] ~= entry.note then
			index = TimeIndex.lowerBound(queue, entry.t, source.chartIndex)
			while queue[index] and queue[index].t == entry.t and queue[index] ~= entry.note do index = index + 1 end
			if queue[index] ~= entry.note then return end
		end
		local target = state[mustPress and "playerNotefield" or "enemyNotefield"]
		if note and not target then return end
		queue = ownedQueue(source)
		if source == target and note and note.t == entry.t then
			queue[index] = note
		else
			table.remove(queue, index)
			if note then
				local destination = ownedQueue(target)
				-- Leave the consumed prefix alone during playback. A seek
				-- sorts the entire queue again before using a binary search.
				index = TimeIndex.lowerBound(destination, note.t, target.chartIndex)
				local previous = destination[index - 1]
				if previous and previous.t > note.t then target.psychQueueNeedsSort = true end
				table.insert(destination, index, note)
			end
		end
		entry.field, entry.index = target, index
		state.psychPendingNotes = nil
	elseif note then
		if note.t ~= entry.t then
			entry.t = note.t
			TimeIndex.sort(state.psychPendingNotes.entries)
		end
	else
		table.delete(state.psychPendingNotes.entries, entry)
	end
	state.psychNoteEntries[entry.note] = nil
	if note then
		entry.note, entry.t, entry.mustPress = note, note.t, mustPress
		state.psychNoteEntries[note] = entry
	else
		entry.removed = true
	end
end

local function pendingMember(state, entry)
	if not entry then return end
	return setmetatable({}, {
		__index = function(_, key)
			local note = entry.note
			if key == "mustPress" then return entry.mustPress end
			if key == "noteType" then return note.k or "" end
			if key == "noteData" then return note.d end
			if key == "strumTime" then return note.t end
			if key == "sustainLength" then return note.l or 0 end
			if key == "isSustainNote" then return false end
			return note.psychProperties and note.psychProperties[key]
		end,
		__newindex = function(_, key, value)
			if key == "isSustainNote" then return end
			local note, mustPress = {}, entry.mustPress
			for field, current in pairs(entry.note) do note[field] = current end
			if key == "mustPress" then
				mustPress = value == true
			elseif key == "noteType" then
				if type(value) ~= "string" then return end
				note.k = value
			elseif key == "noteData" or key == "strumTime" or key == "sustainLength" then
				value = tonumber(value)
				if not value or value ~= value or value < 0 or value == math.huge then return end
				if key == "noteData" then note.d = math.floor(value) % 4
				elseif key == "strumTime" then note.t = value
				else note.l = value end
			else
				local properties = {}
				for field, current in pairs(note.psychProperties or {}) do properties[field] = current end
				properties[key] = value
				note.psychProperties = properties
			end
			updatePending(state, entry, note, mustPress)
		end,
	})
end

function Notes.install(compat, api)
	local state = compat.state
	local function count(field, kind)
		if not field then return 0 end
		local members = field[kind]
		if kind ~= "activeNotes" or not next(field.removedNotes) then return #members end
		local total = 0
		for _, note in ipairs(members) do
			if not field.removedNotes[note] then total = total + 1 end
		end
		return total
	end
	local function activeMember(field, position)
		if not field then return end
		if not next(field.removedNotes) then return field.activeNotes[position] end
		for _, note in ipairs(field.activeNotes) do
			if not field.removedNotes[note] then
				position = position - 1
				if position == 0 then return note end
			end
		end
	end
	local function fields(group)
		if group == "playerStrums" then return state.playerNotefield end
		if group == "opponentStrums" then return state.enemyNotefield end
		return state.enemyNotefield, state.playerNotefield
	end
	local function kind(group)
		return group == "notes" and "activeNotes" or "lanes"
	end

	local function splash(position)
		local count = 0
		for _, side in ipairs({"enemyNotefield", "playerNotefield"}) do
			local field = state[side]
			for _, receptor in ipairs(field and field.receptors or {}) do
				local members = receptor.splashes.members
				if position and position <= count + #members then return members[position - count] end
				count = count + #members
			end
		end
		if not position then return count end
	end

	local function member(group, index)
		index = tonumber(index)
		if not index or index < 0 or index % 1 ~= 0 then return end
		if group == "grpNoteSplashes" then return splash(index + 1) end
		if group == "unspawnNotes" then return pendingMember(state, pendingNotes(state)[index + 1]) end
		local first, second = fields(group)
		local size = count(first, kind(group))
		local field, position = first, index + 1
		if index >= size then field, position = second, index - size + 1 end
		if group ~= "notes" then return receptor(field, position) end
		local note = activeMember(field, position)
		if note then return Notes.note(note, state.playerNotefield, state) end
	end

	local groups = {grpNoteSplashes = true, unspawnNotes = true, notes = true, strumLineNotes = true, playerStrums = true, opponentStrums = true}
	local get, set = api.getPropertyFromGroup, api.setPropertyFromGroup
	api.getPropertyFromGroup = function(group, index, property)
		if not groups[group] then return get(group, index, property) end
		local object = member(group, index)
		if not object then return end
		if type(property) == "string" and property:find("[.%[]") then
			return Reflection.readPath(object, Reflection.split(property))
		end
		return object[property]
	end
	api.setPropertyFromGroup = function(group, index, property, value)
		if not groups[group] then return set(group, index, property, value) end
		local object = member(group, index)
		-- Psych indexes group members with #group at the boundary; a miss is a no-op
		-- in Psych, not a script failure. Out-of-range writes are dropped.
		if not object then return false end
		if type(property) == "string" and property:find("[.%[]") then
			Reflection.writePath(object, Reflection.split(property), Reflection.coerce(value))
		else
			object[property] = value
		end
		return true
	end
	local removeFromGroup = api.removeFromGroup
	api.removeFromGroup = function(group, index, ...)
		if group ~= "notes" and group ~= "unspawnNotes" then return removeFromGroup(group, index, ...) end
		index = tonumber(index)
		if not index or index < 0 or index % 1 ~= 0 then return end
		if group == "unspawnNotes" then
			local entry = pendingNotes(state)[index + 1]
			if entry then updatePending(state, entry) end
			return
		end
		local enemy = count(state.enemyNotefield, "activeNotes")
		local field = index < enemy and state.enemyNotefield or state.playerNotefield
		local note = activeMember(field, (index < enemy and index or index - enemy) + 1)
		if note then field:removeNote(note) end
	end
	local getProperty = api.getProperty
	api.getProperty = function(path)
		if type(path) ~= "string" then return getProperty(path) end
		local name, index, field = path:match("^([%w_]+)%.members%[(%d+)%]%.(.+)$")
		if groups[name] then return api.getPropertyFromGroup(name, tonumber(index), field) end
		local group = path:match("^([%w_]+)%.length$")
		if not groups[group] then return getProperty(path) end
		if group == "grpNoteSplashes" then return splash() end
		if group == "unspawnNotes" then
			local player, enemy = state.playerNotefield, state.enemyNotefield
			if not player or not enemy then return #pendingNotes(state) end
			return #player.chartNotes - player.chartIndex + #enemy.chartNotes - enemy.chartIndex + 2
		end
		local first, second = fields(group)
		return count(first, kind(group)) + count(second, kind(group))
	end

	for _, property in ipairs({"x", "y", "alpha", "angle", "direction"}) do
		local name = "noteTween" .. property:sub(1, 1):upper() .. property:sub(2)
		api[name] = function(tag, index, value, duration, ease)
			local object = assert(member("strumLineNotes", index), "Psych receptor index out of range")
			compat:_tweenObject(tag, object, property, value, duration, ease, "strumLineNotes." .. tostring(index) .. "." .. property)
		end
	end
	compat.psychNoteIndex = function(note)
		local field = note.parent
		if not field or field.removedNotes[note] then return -1 end
		local index = field == state.playerNotefield and count(state.enemyNotefield, "activeNotes") or 0
		for _, current in ipairs(field.activeNotes) do
			if current == note then return index end
			if not field.removedNotes[current] then index = index + 1 end
		end
		return -1
	end
	return function(gameProxy)
		for name in pairs(groups) do
			local members = setmetatable({}, {__index = function(_, index) return member(name, index) end})
			gameProxy[name] = setmetatable({members = members}, {
				__index = function(_, key)
					if key == "length" then return api.getProperty(name .. ".length") end
				end
			})
		end
	end
end

return Notes
