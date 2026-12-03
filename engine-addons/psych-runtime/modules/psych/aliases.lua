local Aliases = {}
local AnimationController = loxreq "animation"
local Animation = loxreq "animation.instance"
local Hud = require "engine-addons.psych-runtime.modules.psych.hud"

local function readOnly(get)
	return {get = get}
end

local function cameraOffsets(character)
	return readOnly(function(state)
		local data = state.stage and state.stage.data
		local config = data and data.characters[character]
		return config and config.cameraOffsets or {0, 0}
	end)
end

Aliases.playstate = {
	songSpeed = readOnly(function(state) return state.playerNotefield and state.playerNotefield.speed or 1 end),
	boyfriendCameraOffset = cameraOffsets("bf"),
	opponentCameraOffset = cameraOffsets("dad"),
	girlfriendCameraOffset = cameraOffsets("gf"),
	camFollowPos = {get = function(state) return state.camFollow end,
		set = function(state, value) state.camFollow = value end},
	camGame = {get = function(state) return state.camGame or game.camera end,
		set = function(state, value) state.camGame = value end},
	defaultCamZoom = {get = function(state) return state.camZoom end,
		set = function(state, value)
			state.defaultCamZoom = value
			state.camZoom = value
		end},
	cameraSpeed = {get = function(state) return state.camSpeed end,
		set = function(state, value) state.camSpeed = value end},
	songScore = {field = "score"},
	songMisses = {field = "misses"},
	songHits = {field = "songHits"},
	health = {field = "health"},
	songLength = readOnly(function() return (game.sound.music and game.sound.music.duration or 0) * 1000 end),
	scoreTxt = {get = function(state) return Hud.scoreText(state) end},
	botplayTxt = {get = function(state) return Hud.botplayText(state) end},
	timeBar = readOnly(function(state) return Hud.timeBar(state, "timeBar") end),
	timeTxt = readOnly(function(state) return Hud.timeBar(state, "timeTxt") end),
	timeBarBG = readOnly(function(state) return Hud.timeBar(state, "timeBarBG") end),
	mustHitNoteGroup = readOnly(function(state) return state.playerNotefield end),
	opponentNoteGroup = readOnly(function(state) return state.enemyNotefield end),
	healthBarBG = readOnly(function(state)
		local bar = state.healthBar
		if not bar or not bar.bg then return end
		return setmetatable({}, {
			__index = function(_, key)
				if key == "x" or key == "y" then return bar[key] + bar.bg[key] end
				return bar.bg[key]
			end,
			__newindex = function(_, key, value)
				bar.bg[key] = (key == "x" or key == "y") and value - bar[key] or value
			end,
		})
	end),
	eventNotes = readOnly(function(state)
		return setmetatable({}, {__index = function(_, key)
			local events = state.events or {}
			if key == "length" then return #events end
			local event = events[key]
			if event then
				local values = type(event.v) == "table" and event.v
				return {
					event = event.e, strumTime = event.t,
					value1 = values and values[1] or "",
					value2 = values and values[2] or "",
				}
			end
		end})
	end),
	camZoomingDecay = {field = "camZoomSpeed"},
	generatedMusic = {field = "psychGeneratedMusic"},
	updateTime = {field = "psychUpdateTime"},
	canPause = {field = "canPause"},
	startedCountdown = {field = "startedCountdown"},
	seenCutscene = {get = function() return PlayState.seenCutscene end,
		set = function(_, value) PlayState.seenCutscene = value end},
	inCutscene = {field = "inCutscene"},
	endingSong = {field = "endingSong"},
	isDead = {field = "isDead"},
	cpuControlled = {field = "cpuControlled"},
	healthGainMult = {field = "healthGain"},
	healthLossMult = {field = "healthLoss"},
	playbackRate = {field = "playback"},
	freezeCamera = {field = "psychFreezeCamera"},
	skipCountdown = {field = "psychSkipCountdown"},
	isCameraOnForcedPos = {field = "psychCameraForced"},
}

Aliases.sprite = {
	width = readOnly(function(object) return object.width end),
	height = readOnly(function(object) return object.height end),
	frameWidth = readOnly(function(object)
		local ok, value = pcall(object.getFrameWidth, object)
		return ok and value or nil
	end),
	frameHeight = readOnly(function(object)
		local ok, value = pcall(object.getFrameHeight, object)
		return ok and value or nil
	end),
	numFrames = readOnly(function(object) return object.frames and #object.frames.frames or 1 end),
	graphic = {get = function(object) return object.texture end,
		set = function(object, value) object.texture = value end},
	offset = {get = function(object) return object.offset end,
		set = function(object, value) object.offset:set(value.x or value[1] or 0, value.y or value[2] or 0) end},
	origin = {get = function(object) return object.origin end,
		set = function(object, value) object.origin:set(value.x or value[1] or 0, value.y or value[2] or 0) end},
	scale = {get = function(object) return object.scale end,
		set = function(object, value) object.scale:set(value.x or value[1] or 1, value.y or value[2] or 1) end},
}

Aliases.animation = {
	frameName = readOnly(function(controller)
		local frame = controller:getCurrentFrame()
		return frame and frame.name
	end),
	curAnimName = readOnly(function(controller)
		return controller.curAnim and controller.curAnim.name or nil
	end),
	curAnimFrame = readOnly(function(controller)
		return controller.curAnim and (controller.curAnim.frame - 1) or -1
	end),
	curAnimFinished = readOnly(function(controller)
		return controller.curAnim ~= nil and controller.curAnim.finished == true
	end),
	frameRate = readOnly(function(controller)
		return controller.curAnim and controller.curAnim.framerate or 0
	end),
}

Aliases.animationFrame = {
	curFrame = readOnly(function(animation) return math.floor(animation.frame) - 1 end),
}

Aliases.character = {
	imageFile = readOnly(function(character) return character.data and character.data.sprite end),
	curCharacter = {get = function(character) return character.char end,
		set = function(character, value) character.char = value end},
	healthIcon = {field = "icon"},
	healthColorArray = readOnly(function(character)
		local r, g, b = Color.get(Color.fromString(character.iconColor or "#FF0000"))
		return {math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)}
	end),
	cameraPosition = {field = "cameraPosition"},
	animOffsets = {field = "animOffsets"},
	animationsArray = {field = "animationsTable"},
	danceEveryNumBeats = {field = "danceEveryNumBeats"},
	heldKeys = {field = "heldKeys"},
	shouldDance = {field = "shouldDance"},
	singDuration = {field = "singDuration"},
}

Aliases.text = {
	text = {get = function(text) return text.content end,
		set = function(text, value)
			text.content = tostring(value or "")
			if text.__updateDimension then text:__updateDimension() end
		end},
	size = readOnly(function(text)
		return text.font and text.font:getHeight() or 0
	end),
	borderSize = {get = function(text)
		return text.outline and text.outline.width or 0
	end,
		set = function(text, value)
			if text.outline then text.outline.width = tonumber(value) or 0 end
		end},
	borderStyle = {get = function(text)
		if text.outline and text.outline.style == "simple" then return "shadow" end
		return text.outline and text.outline.width > 0 and "outline" or "none"
	end},
	color = {get = function(text) return text.color end,
		set = function(text, value) text.color = value end},
	alignment = {get = function(text) return text.alignment end,
		set = function(text, value) text.alignment = tostring(value or "left") end},
	width = readOnly(function(text)
		local ok, value = pcall(text.getWidth, text)
		return ok and value or text.limit
	end),
	height = readOnly(function(text)
		local ok, value = pcall(text.getHeight, text)
		return ok and value or nil
	end),
	fieldWidth = {get = function(text) return text.limit end,
		set = function(text, value)
			text.limit = value
			if text.__updateDimension then text:__updateDimension() end
		end},
}

Aliases.healthBar = setmetatable({
	percent = readOnly(function(object) return object.bar.percent end),
	width = readOnly(function(object) return object.bar.width end),
	height = readOnly(function(object) return object.bar.height end),
	flipX = {get = function(object) return object.bar.flipX end,
		set = function(object, value) object.bar.flipX = value end},
}, {__index = Aliases.sprite})

Aliases.camera = {
	_fxShakeIntensity = {field = "__shakeIntensity"},
	_fxShakeDuration = {field = "__shakeDuration"},
	initialZoom = readOnly(function() return 1 end),
	scaleX = readOnly(function() return 1 end),
	scaleY = readOnly(function() return 1 end),
}

local function group(object)
	if object == nil then return nil end
	if type(object) ~= "table" then return nil end
	if object.__psychAlias then return object.__psychAlias end
	if type(object.is) ~= "function" then return nil end
	if Camera and object:is(Camera) then return Aliases.camera end
	if HealthBar and object:is(HealthBar) then
		return Aliases.healthBar
	end
	if Character and object:is(Character) then return Aliases.character end
	if Text and object:is(Text) then return Aliases.text end
	if AnimationController and object:is(AnimationController) then return Aliases.animation end
	if Animation and object:is(Animation) then return Aliases.animationFrame end
	if Object and object:is(Object) then return Aliases.sprite end
	return nil
end

function Aliases.get(object, key)
	local set = group(object)
	local entry = set and set[key]
	if entry == nil then return nil, false end
	if entry.field then return object[entry.field], true end
	if entry.get then return entry.get(object), true end
	return nil, false
end

function Aliases.set(object, key, value)
	local set = group(object)
	local entry = set and set[key]
	if entry == nil then return false end
	if entry.field then
		object[entry.field] = value
		return true
	end
	if entry.set then
		entry.set(object, value)
		return true
	end
	return false
end

return Aliases
