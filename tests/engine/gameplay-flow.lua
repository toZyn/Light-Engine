check('quick menu taps move once and accept the selected item', function()
	for _, navigation in ipairs({{'vertical', 's'}, {'horizontal', 'd'}}) do
		local menu = MenuList(nil, false, navigation[1])
		for _ = 1, 3 do menu:add(Sprite()) end
		controls:onKeyPress(navigation[2])
		controls:onKeyRelease(navigation[2])
		controls:update()
		Throttle:update(0.016)
		menu:update(0.016)
		assert(menu.curSelected == 2, 'a quick direction tap did not move the menu')
		controls:update()
		Throttle:update(0.016)
		menu:update(0.016)
		assert(menu.curSelected == 2, 'one direction tap moved twice')
		local selected, calls = nil, 0
		menu.selectCallback = function(item) selected = item; calls = calls + 1 end
		controls:onKeyPress('return')
		controls:onKeyRelease('return')
		controls:update()
		menu:update(0.016)
		assert(selected == menu.members[2] and calls == 1, 'a quick accept tap did not select the second item')
		for _, throttle in pairs(menu.throttles) do throttle:destroy() end
		menu:destroy()
	end
end)

check('keyboard hits, misses and pause preserve a native song and mod HUD', function()
	ClientPrefs.data.botplayMode = false
	ClientPrefs.data.ghostTap = false
	ClientPrefs.data.autoPause = false
	local root = 'tests-gameplay-addons'
	assert(love.filesystem.createDirectory(root .. '/judgement-tools-addon/modules'))
	assert(love.filesystem.write(root .. '/judgement-tools-addon/modules/statistics.lua',
		assert(love.filesystem.read('examples/judgement-tools-addon/modules/statistics.lua'))))
	Addons.root = root
	Addons.all = {{path = 'judgement-tools-addon', active = true}}
	local state = PlayState(false, 'bopeebo', 'normal')
	state:preload()
	paths.async.stop()
	game.switchState(state, true)
	game.update(0)
	local trainer = Script('examples/timing-trainer-mod/data/scripts/timing-trainer.lua', true, true, true)
	assert(trainer.chunk and not trainer.closed)
	state.scripts:add(trainer)
	trainer:call('postCreate')
	local label
	for _, member in ipairs(state.members) do
		if member.content and member.content:find('0 hits', 1, true) then label = member end
	end
	assert(label, 'timing trainer HUD was not created')
	state.startingSong, state.startedCountdown = false, true
	local field = state.playerNotefield
	field.time = field.chartNotes[1].t / 1000
	field:update(0)
	local note = assert(field:getNotes(field.time)[1], 'chart did not spawn a hittable note')
	state:playSong(note.time)
	local score, combo = state.score, state.combo
	local keys = {'a', 's', 'w', 'd'}
	state.lastTick = love.timer.getTime()
	state:onKeyPress(keys[note.direction + 1], 'key', nil, false, state.lastTick + 0.03)
	assert(note.wasGoodHit and state.score > score and state.combo == combo + 1, 'keyboard hit did not score')
	assert(label.content:find('1 hits', 1, true) and label.content:find('+30.0 ms', 1, true), label.content)
	state:onKeyRelease(keys[note.direction + 1], 'key', nil, state.lastTick + 0.04)
	local missed = assert(field.activeNotes[1], 'chart did not spawn a second note')
	local misses = state.misses
	state:miss(missed)
	assert(state.misses == misses + 1 and label.content:find('1 misses', 1, true), 'miss did not reach score and HUD')
	state:pauseSong()
	assert(state.paused and not game.sound.music:isPlaying(), 'pause left music playing')
	local position = game.sound.music.time
	state:playSong()
	assert(not state.paused and game.sound.music:isPlaying(), 'resume did not restart music')
	assert(math.abs(game.sound.music.time - position) < 0.05, 'resume rewound the song')
	state:pauseSong()
	trainer:call('leave')
	assert(not table.find(state.members, label) and next(trainer.__failedfunc) == nil, 'trainer cleanup failed')
	state.scripts:remove(trainer)
	trainer:close()

	local field = state.playerNotefield
	local note = field:addNote(Note(10, 0, 0, "Hazard", field.skin))
	local proxy = require("engine-addons.psych-runtime.modules.psych.notes").note(note, field, state)
	proxy.ignoreNote = true
	proxy.hitCausesMiss = true
	proxy.missHealth = 0.4
	assert(table.find(field:getNotes(10, 0), note))
	assert(not table.find(field:getNotes(10, nil, true), note))
	state.health = 1
	local misses, hits = state.misses, state.songHits
	state:goodNoteHit(note, 10)
	assert(math.abs(state.health - 0.6) < 0.0001)
	assert(state.misses == misses + 1 and state.songHits == hits)
end)

check('Psych stage separators preserve strict JSON as the default', function()
	local decode = (loxreq "lib.json").decode
	local source = '{"opponent":[100,100]\n"hide_girlfriend":true,}'
	assert(not pcall(decode, source))
	local stage = decode(source, nil, {relaxedObjectSeparators = true})
	assert(stage.hide_girlfriend and stage.opponent[2] == 100)
	assert(not pcall(decode, source))
end)

check("Psych Camera Follow Pos holds coordinates until explicitly released", function()
	local state = setmetatable({
		camFollow = Point(),
		cameraOffset = Point(),
		scripts = ScriptsHandler(),
		eventScripts = {},
		camSpeed = 1
	}, PlayState)
	state:executeEvent({e = "Camera Follow Pos", v = {"0", "345"}, psych = true})
	assert(state.psychForcedCamera and state.camFollow.x == 0 and state.camFollow.y == 345)
	state:cameraMovement(100, 200)
	assert(state.camFollow.x == 0 and state.camFollow.y == 345)
	state:executeEvent({e = "Camera Follow Pos", v = {"", ""}, psych = true})
	state:cameraMovement(100, 200)
	assert(not state.psychForcedCamera and state.camFollow.x == 100 and state.camFollow.y == 200)
end)

check("Psych note textures and score counters work in both note-hit callbacks", function()
	local asset = "psych-note-regression"
	local folder = "assets/images"
	assert(love.filesystem.createDirectory(folder))
	local image = love.image.newImageData(32, 32)
	image:encode("png", folder .. "/" .. asset .. ".png")
	image:release()
	local xml = {'<TextureAtlas imagePath="' .. asset .. '.png">'}
	for _, color in ipairs({"purple", "blue", "green", "red"}) do
		for _, suffix in ipairs({"0", " hold piece", " hold end"}) do
			xml[#xml + 1] = ('<SubTexture name="%s" x="0" y="0" width="32" height="32"/>'):format(color .. suffix)
		end
	end
	xml[#xml + 1] = "</TextureAtlas>"
	assert(love.filesystem.write(folder .. "/" .. asset .. ".xml", table.concat(xml)))

	local state = Group()
	state.scripts = ScriptsHandler()
	state.playerNotefield = Notefield(0, 0, 4, "default")
	state.enemyNotefield = Notefield(0, 0, 4, "default")
	local script = Script("tests/engine/compat-fixture.lua", false, true, true)
	script._psych = require("funkin.backend.scripts.compat").new(state, script, true)
	state.scripts:add(script)
	local api = script.variables
	local recalculations = 0
	state.recalculateRating = function() recalculations = recalculations + 1 end
	script:set("onSpawnNote", function(id)
		api.setPropertyFromGroup("notes", id, "texture", asset)
	end)
	script:set("goodNoteHit", function() api.addMisses(2) end)
	script:set("opponentNoteHit", function() api.addMisses(3) end)
	api.setPropertyFromClass("PlayState", "SONG.arrowSkin", asset)
	assert(api.getPropertyFromClass("states.PlayState", "SONG.arrowSkin") == asset)
	for _, field in ipairs({state.playerNotefield, state.enemyNotefield}) do
		local note = field:addNote(Note(0, 0, 4, "Glitch", field.skin))
		state.scripts:call("noteSpawn", note)
		assert(note.skin.psychTexture == asset and note.shader == nil)
		assert(note.texture == paths.getAtlas(asset).texture)
		assert(note.sustain.texture == note.texture and note.sustainEnd.texture == note.texture)
		assert(note.sustain:getCurrentFrame().name == "purple hold piece")
		assert(note.sustainEnd:getCurrentFrame().name == "purple hold end")
		api.setPropertyFromGroup("notes", script._psych.psychNoteIndex(note), "texture", "")
		assert(note.skin == field.skin and note.sustain:getCurrentFrame().name ~= "purple hold piece")
		state.scripts:call("postGoodNoteHit", note, 0, true)
	end
	assert(api.getMisses() == 5 and recalculations == 2)
	assert(api.getProperty("songMisses") == 5)
	state.psychSections = {
		{step = 0, mustHitSection = false},
		{step = 12, mustHitSection = true, altAnim = true},
		{step = 32, gfSection = true}
	}
	local sections = {}
	script:set("onSectionHit", function()
		sections[#sections + 1] = {api.curSection, api.mustHitSection, api.altAnim, api.gfSection}
	end)
	for _, step in ipairs({0, 11, 12, 31, 32, 12}) do PlayState.updatePsychSection(state, step) end
	assert(#sections == 4 and sections[1][1] == 0)
	assert(sections[2][1] == 1 and sections[2][2] and sections[2][3])
	assert(sections[3][1] == 2 and sections[3][4] and sections[4][1] == 1)
	assert(not next(script.__failedfunc))
	script:close()
	state.playerNotefield:destroy()
	state.enemyNotefield:destroy()
end)

check('Psych step callbacks catch up after a late frame without replaying a seek', function()
	local conductor = Conductor({Parser.newTimeChange(0, 120)})
	conductor.catchUpSteps = true
	local steps = {}
	conductor.onStep:add(function(step) steps[#steps + 1] = step end)
	local music = game.sound.music
	game.sound.music = {time = 0.51}
	conductor:update(510)
	game.sound.music.time = 20.01
	conductor:update(20010)
	game.sound.music.time = 20.51
	conductor:update(20510, true)
	game.sound.music = music
	conductor:destroy()
	assert(#steps == 161 and steps[161] == 164)
	for index = 1, 160 do assert(steps[index] == index) end
end)

check('Psych mod plays from its original folders with split voices and custom scripts', function()
	local root, current = Mods.root, Mods.currentMod
	local mod = 'tests-gameplay-mods/psych'
	local song = 'compat-playback'
	local data, audio = mod .. '/data/Compat-Playback', mod .. '/songs/Compat-Playback'
	assert(love.filesystem.createDirectory(data))
	assert(love.filesystem.createDirectory(audio))
	assert(love.filesystem.createDirectory(mod .. '/custom_events'))
	assert(love.filesystem.createDirectory(mod .. '/stages'))
	assert(love.filesystem.write(mod .. '/stages/compat-stage.json', [=[
{"stageUI":"custom-pixel","boyfriend":[770,100],"opponent":[100,100],"girlfriend":[400,130],"objects":[
{"type":"square","name":"backdrop","filters":3,"x":15,"y":20,"scale":[20,30],"scroll":[0.5,0.6],"color":"FF0000"},
{"type":"gfGroup"},{"type":"dadGroup"},{"type":"boyfriendGroup"},
{"type":"sprite","name":"imageLayer","image":"menus/title/logoBumpin","filters":3},
{"type":"animatedSprite","name":"animationLayer","image":"menus/title/logoBumpin","firstAnimation":"idle","filters":3,
"animations":[{"anim":"other","name":"logo bumpin","indices":[1],"fps":24},{"anim":"idle","name":"logo bumpin","indices":[0,1],"fps":24}]},
{"type":"square","name":"storyOnly","filters":7,"scale":[10,10]}]}
]=]))
	assert(love.filesystem.write(data .. '/Compat-Playback-VERY-HARD.json', [=[
{"song":"compat-playback","format":"psych_v1","stage":"compat-stage","player1":"bf","player2":"dad",
"gfVersion":"gf","bpm":100,"speed":1,"needsVoices":true,
"notes":[{"mustHitSection":true,"sectionNotes":[[250,0,0,1],[500,2,0,"Pending"],[20000,2,0],[21000,0,0]]}],
"events":[[300,[["Playback Probe","original","layout"]]]]}
]=]))
	assert(love.filesystem.write(data .. '/probe.lua', [[
function onCreate()
	assert(getProperty('backdrop.x') == 15 and getProperty('backdrop.scale.y') == 30)
	setProperty('backdrop.alpha', 0.5)
	assert(getProperty('unspawnNotes.length') == 4)
	assert(getPropertyFromGroup('unspawnNotes', 0, 'noteType') == "Alt Animation")
	assert(getPropertyFromGroup('unspawnNotes', 1, 'noteType') == "Pending")
	setPropertyFromGroup('unspawnNotes', 1, 'mustPress', false)
	setPropertyFromGroup('unspawnNotes', 1, 'noteData', 1)
	setPropertyFromGroup('unspawnNotes', 1, 'ignoreNote', true)
end
function onCreatePost()
	assert(type(getProperty('healthBarBG.y')) == 'number')
	assert(getProperty('eventNotes.length') > 0)
	assert(type(getPropertyFromGroup('eventNotes', 0, 'event')) == 'string')
	assert(getPropertyFromClass('flixel.FlxG', 'sound.music.pitch') > 0)
	assert(getPropertyFromClass('Conductor', 'safeZoneOffset') > 0)
	assert(type(getPropertyFromClass('flixel.FlxG', 'camera.scroll.x')) == "number")
	assert(getProperty('camHUD._fxShakeIntensity') == 0)
	assert(setTextString("borderProbe", "before creation") == false)
	makeLuaText("borderProbe", "probe", 100, 0, 0)
	assert(setTextString("borderProbe", "after creation"))
	assert(getProperty("borderProbe.alignment") == "center")
	assert(setObjectCamera("not-yet-created", "hud") == false)
	setTextAlignment("borderProbe", "CENTER")
	assert(getProperty("borderProbe.alignment") == "center")
	setTextAlignment("borderProbe")
	assert(getProperty("borderProbe.alignment") == "left")
	assert(setTextBorder("borderProbe", "4", "ffbb00"))
	assert(getProperty("borderProbe.borderSize") == 4)
	setVar("fixtureCreated", true)
end
function fixtureDispatch(value)
	if value == 0 then return Function_StopLua end
	return value + 1
end
function goodNoteHit(index, direction, noteType)
	assert(index >= 0)
	assert(type(getPropertyFromGroup('notes', index, 'rating')) == 'string')
	assert(noteType == "Alt Animation")
	assert(getPropertyFromGroup('notes', index, 'animSuffix') == "-alt")
	assert(getPropertyFromGroup('notes', index, 'noteData') == direction)
	setVar("fixtureHit", true)
end
]]))
	assert(love.filesystem.write(mod .. '/custom_events/Playback Probe.lua', [[
function fixtureDispatch(value)
	if value == 0 then return 99 end
end
function onEvent(name, first, second)
	if name ~= "Playback Probe" then return end
	assert(getProperty('unspawnNotes.length') == 2)
	assert(getPropertyFromGroup('unspawnNotes', 0, 'strumTime') == 20000)
	runHaxeCode('var held = game.unspawnNotes.members[0]; function readHeld() { return held.strumTime; }')
	setPropertyFromGroup('unspawnNotes', 0, 'mustPress', false)
	setPropertyFromGroup('unspawnNotes', 0, 'strumTime', 3000)
	assert(runHaxeFunction('readHeld') == 3000)
	setPropertyFromGroup('unspawnNotes', 0, 'sustainLength', 500)
	removeFromGroup('unspawnNotes', 1)
	assert(getProperty('unspawnNotes.length') == 1)
	setVar("fixtureEvent", first .. " " .. second)
end
]]))
	local tracks = {Inst = 'Inst', ['Voices-Player'] = 'Voices-bf', ['Voices-Opponent'] = 'Voices-dad'}
	for destination, original in pairs(tracks) do
		assert(love.filesystem.write(audio .. '/' .. destination .. '.ogg',
			assert(love.filesystem.read('assets/songs/bopeebo/' .. original .. '.ogg'))))
	end

	Mods.root, Mods.currentMod = 'tests-gameplay-mods', 'psych'
	local ok, err = xpcall(function()
		local state = PlayState(false, song, 'Very Hard')
		state:preload()
		paths.async.stop()
		game.switchState(state, true)
		game.update(0)
		assert(state.psychVariables.fixtureCreated)
		assert(PlayState.SONG.skin.isPixel and state.countdown.antialiasing == false)
		assert(state.stage.psychObjectNames.backdrop.alpha == 0.5)
		assert(state.stage.psychObjectNames.storyOnly == nil)
		assert(state.stage.psychObjectNames.imageLayer.texture ~= Sprite.defaultTexture)
		assert(state.stage.psychObjectNames.animationLayer.animation.name == "idle")
		assert(state.stage.members[1] == state.stage.psychObjectNames.backdrop)
		local player = state.playerNotefield
		assert(#player.chartNotes == 3 and player.cameras[1] == state.camHUD)
		local opponent = state.enemyNotefield
		assert(opponent.cameras[1] == state.camHUD)
		assert(#opponent.chartNotes == 1 and opponent.chartNotes[1].d == 1)
		opponent.time = 0.5
		opponent:update(0)
		assert(opponent.activeNotes[1].ignoreNote)
		assert(PlayState.SONG.notes.player[2].d == 2)
		assert(player.vocals and state.enemyNotefield.vocals and player.vocals ~= state.enemyNotefield.vocals)
		player.time = 0.25
		player:update(0)
		local note = assert(player:getNotes(0.25)[1])
		state:playSong(0.25)
		assert(game.sound.music:isPlaying() and player.vocals:isPlaying())
		state:goodNoteHit(note, 0.25)
		assert(state.psychVariables.fixtureHit)
		state:executeEvent(state.events[#state.events])
		assert(state.psychVariables.fixtureEvent == 'original layout')
		assert(#player.chartNotes == 1 and #opponent.chartNotes == 2)
		assert(PlayState.SONG.notes.player[3].t == 20000 and PlayState.SONG.notes.player[3].l == 0)
		opponent.time = 3
		opponent:update(0)
		local hold = assert(opponent.activeNotes[#opponent.activeNotes])
		assert(hold.time == 3 and hold.sustainTime == 0.5 and hold.sustain)
		local probe
		for _, script in ipairs(state.scripts.scripts) do
			if script.path:match('/probe.lua$') then probe = script; break end
		end
		assert(probe.variables.getProperty('unspawnNotes.length') == 0)
		local index = probe._psych.psychNoteIndex(hold)
		probe.variables.setPropertyFromGroup('notes', index, 'sustainLength', 0)
		assert(hold.sustainTime == 0 and not hold.sustain)
		local api = probe.variables
		assert(api.callOnLuas('fixtureDispatch', {41}) == api.Function_Continue)
		assert(api.callOnScripts('fixtureDispatch', {41}, false, false) == 42)
		assert(api.callOnLuas('fixtureDispatch', {0}, false, false) == api.Function_StopLua)
		assert(api.callOnLuas('fixtureDispatch', {0}, true, false) == 99)
		api.setOnLuas('sharedFixtureValue', 7, true)
		assert(api.sharedFixtureValue == nil)
		for _, peer in ipairs(state.scripts.scripts) do
			if peer.path:match('/Playback Probe.lua$') then assert(peer.variables.sharedFixtureValue == 7) end
		end
		assert(api.callOnLuas('fixtureDispatch', {41}, false, false, {probe.path}) == api.Function_Continue)
		assert(api.callOnLuas('fixtureDispatch', {41}, false, false, nil, {42}) == api.Function_Continue)
		assert(type(api.getPropertyFromGroup('strumLineNotes', '0', 'x')) == 'number')
		assert(type(api.getProperty('dad.healthColorArray')[1]) == 'number')
		api.runHaxeCode('openfl.system.System.gc(); game.iconP1.changeIcon("face");')
		assert(state.healthBar.iconP1.char == 'face')
		local splash = assert(player.receptors[1]:spawnSplash())
		local splashCount = api.getProperty('grpNoteSplashes.length')
		assert(splashCount > 0)
		assert(api.getPropertyFromGroup('grpNoteSplashes', splashCount - 1, 'alpha') == splash.alpha)
		assert(api.getProperty('notes.members[' .. index .. '].noteData') == hold.direction)
		local label = probe._psych.objects.borderProbe
		assert(label.cameras[1] == state.camHUD and label.scrollFactor.x == 0 and label.scrollFactor.y == 0)
		assert(api.setObjectCamera('borderProbe', 'other') and label.cameras[1] == state.camOther)
		opponent.downscroll = true
		api.setPropertyFromGroup('notes', index, 'y', 220)
		assert(math.abs(api.getPropertyFromGroup('notes', index, 'y') - 220) < 1e-6)
		api.setPropertyFromGroup('notes', index, 'scaleX', 1.4)
		assert(hold.scale.x == 1.4)
		api.setPropertyFromGroup('notes', index, 'column', 3)
		assert(hold.direction == 3 and hold.data == 3 and hold.scale.x == 1.4)
		hold.psychProperties.fixture = {{alpha = 1, nested = {0, 2}}}
		assert(api.getPropertyFromGroup('notes', index, 'extraParams.fixture[0].alpha') == 1)
		api.setPropertyFromGroup('notes', index, 'extraParams.fixture[0].nested[1]', 7)
		assert(hold.psychProperties.fixture[1].nested[2] == 7)
		local nextNote = opponent:addNote(Note(4, 2, 0, 'After hold', opponent.skin))
		local length = api.getProperty('notes.length')
		api.removeFromGroup('notes', index)
		assert(api.getProperty('notes.length') == length - 1)
		assert(probe._psych.psychNoteIndex(hold) == -1)
		assert(probe._psych.psychNoteIndex(nextNote) == index)
		assert(api.getPropertyFromGroup('notes', index, 'noteType') == 'After hold')
		api.setPropertyFromGroup('notes', index, 'noteType', 'Hurt Note')
		assert(nextNote.type == 'Hurt Note' and nextNote.hitCausesMiss and nextNote.missHealth == 0.1)
		assert(not nextNote.ignoreNote)
		api.removeFromGroup('notes', index)
		assert(api.getProperty('notes.length') == length - 2)
		state:pauseSong()
	end, debug.traceback)
	Mods.root, Mods.currentMod = root, current
	assert(ok, err)
end)
