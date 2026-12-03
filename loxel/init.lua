loxreq = setmetatable({path = (...) .. "."}, {
	__call = function(_, f) return require(loxreq.path .. f) end
})

require "love.window"
loxreq "lib.override"

Project = require "project"
Logger = loxreq "system.logger"

local isMobile = love.system.getDevice() == "Mobile"
local Display = loxreq "system.display"

if Project.flags.loxelInitWindow then
	love.window.setTitle(Project.title)
	love.window.setIcon(love.image.newImageData(Project.icon))
	love.window.setMode(Project.width, Project.height, {
		fullscreen = false, resizable = true, usedpiscale = false
	})

	if Project.bgColor then
		love.graphics.setBackgroundColor(Project.bgColor)
	end
	love.window.setVSync(Project.VSync and 1 or 0)
end

local __step__, __quit__ = "step", "quit"
local dt, fps = 0, 0
local sleep = love.timer.sleep

local eventhandlers = {
	keypressed = function(t, b, s, r, customT) return love.keypressed(b, s, r, customT or t) end,
	keyreleased = function(t, b, s, customT) return love.keyreleased(b, s, customT or t) end,
	joystickpressed = function(t, j, b) if love.joystickpressed then return love.joystickpressed(j, b, t) end end,
	joystickreleased = function(t, j, b) if love.joystickreleased then return love.joystickreleased(j, b, t) end end,
	gamepadpressed = function(t, j, b) if love.gamepadpressed then return love.gamepadpressed(j, b, t) end end,
	gamepadreleased = function(t, j, b) if love.gamepadreleased then return love.gamepadreleased(j, b, t) end end,
	touchpressed = function(t, id, x, y, dx, dy, p) return love.touchpressed(id, x, y, dx, dy, p, t) end,
	touchmoved = function(t, id, x, y, dx, dy, p) return love.touchmoved(id, x, y, dx, dy, p, t) end,
	touchreleased = function(t, id, x, y, dx, dy, p) return love.touchreleased(id, x, y, dx, dy, p, t) end,
}

local _restoreMobileFocus

function love.run()
	love.FPScap, love.unfocusedFPScap = Project.FPS, 16
	love.autoPause = not isMobile and Project.flags.loxelInitialAutoPause
	love.vsync = Project.vSync

	if love.math then love.math.setRandomSeed(os.time()) end
	if love.load then love.load(love.arg.parseGameArguments(arg), arg) end

	love.timer.step(); collectgarbage()

	local origin, clear, present = love.graphics.origin, love.graphics.clear, love.graphics.present
	local getBgColor, draw = love.graphics.getBackgroundColor, love.draw
	local pump, poll = love.event.pump, love.event.poll()
	local focused, clock, nextdraw, cap = true, 0, 0, 0
	local prevFpsUpdate, sinceLastFps, frames = love.timer.getTime(), 0, 0

	local function event(name, a, ...)
		if name == __quit__ and not love.quit() then
			return a or 0, ...
		end
		if isMobile and _restoreMobileFocus and (
			name == "touchpressed" or name == "touchmoved" or name == "mousepressed"
			or name == "keypressed" or name == "resize"
			or (name == "visible" and a == true)
		) then
			_restoreMobileFocus()
		end
		if eventhandlers[name] then return eventhandlers[name](clock, a, ...) end
		if love.handlers and love.handlers[name] then return love.handlers[name](a, ...) end
	end

	return function()
		pump()
		for name, a, b, c, d, e, f in poll do
			a, b = event(name, a, b, c, d, e, f)
			if a then return a, b end
		end

		focused = love.window.hasFocus()
		cap = 1 / ((focused or isMobile) and love.FPScap or love.unfocusedFPScap)
		dt, clock = love.timer.step(), love.timer.getTime()
		if focused or not love.autoPause or isMobile then
			love.update(dt);
			if love.graphics.isActive() and clock > nextdraw - dt then
				if love.vsync ~= nil and love.window.setVSync then
					love.window.setVSync(love.vsync and 1 or 0)
				end
				origin(); clear(getBgColor()); love.draw(); present()
				nextdraw, sinceLastFps, frames = cap + clock, clock - prevFpsUpdate, frames + 1
				if sinceLastFps > 0.5 then
					fps, prevFpsUpdate, frames = math.round(frames / sinceLastFps), clock, 0
				end
			end
		end

		if focused then
			sleep(dt < 0.001 and 0.001 or 0)
			collectgarbage(__step__)
		else
			if not isMobile then
				collectgarbage(__step__)
				sleep(cap)
			else
				sleep(dt < 0.001 and 0.001 or 0)
				collectgarbage(__step__)
			end
		end
	end
end

function love.handlers.fullscreen(f, t)
	if love.fullscreen then love.fullscreen(f, t) end
end

local _ogGetFPS = love.timer.getFPS

---@return number -- Returns the current ticks per second.
love.timer.getTPS = _ogGetFPS

---@return number -- Returns the current frames per second.
function love.timer.getFPS() return fps end

-- fix a bug where love.window.hasFocus doesnt return the actual focus in Mobiles
if isMobile then
	local _f = true
	_restoreMobileFocus = function()
		if not _f then
			_f = true
			if love.focus then pcall(love.focus, true) end
		end
	end

	function love.window.hasFocus()
		return _f
	end

	function love.handlers.focus(f)
		_f = f ~= false
		if love.focus then return love.focus(_f) end
	end

end
love.window.setFullscreen = Display.setFullscreen

function love.errorhandler_quit()
	if channel_event_active then channel_event_active:push(0) end
	pcall(love.quit, true)
end

local Gamestate = loxreq "lib.gamestate"
Classic = loxreq "lib.classic"

Point = loxreq "util.point"

Basic = loxreq "basic"
Object = loxreq "object"
Sound = loxreq "sound"
Graphic = loxreq "graphic"
Sprite = loxreq "sprite"
Camera = loxreq "camera"
Text = loxreq "text"
TypeText = loxreq "typetext"

Bar = loxreq "ui.bar"
Group = loxreq "group.group"
SpriteGroup = loxreq "group.spritegroup"
TransitionData = loxreq "transition.transitiondata"
Transition = loxreq "transition.transition"
State = loxreq "state"
Substate = loxreq "substate"
Flicker = loxreq "effects.flicker"
BackDrop = loxreq "effects.backdrop"
Trail = loxreq "effects.trail"
Actor = loxreq "3d.actor"
ActorSprite = loxreq "3d.actorsprite"
ActorGroup = loxreq "group.actorgroup"

AnimateAtlas = loxreq "animateatlas"

VirtualPad = loxreq "virtualpad"
VirtualPadGroup = loxreq "group.virtualpadgroup"

Color = loxreq "util.color"
Timer = loxreq "util.timer"
Tween = loxreq "util.tween"
Signal = loxreq "util.signal"

Toast = loxreq "system.toast"
ui = loxreq "ui"
UINavbar = ui.UINavbar
UIWindow = ui.UIWindow
UIButton = ui.UIButton
UICheckbox = ui.UICheckbox
UIDropDown = ui.UIDropDown
UIGrid = ui.UIGrid
UIInputTextBox = ui.UIInputTextBox
UINumericStepper = ui.UINumericStepper
UISlider = ui.UISlider
UITabMenu = ui.UITabMenu

local function getram()
	local os, handle, result = jit.os

	if os == "Windows" then
		handle = io.popen('wmic computersystem get TotalPhysicalMemory /value | findstr "="')
		if handle then
			result = handle:read("*all")
			handle:close()
			local bytes = result:match("TotalPhysicalMemory=(%d+)")
			return tonumber(bytes)
		end
	elseif os == "Linux" then
		handle = io.popen("free -b | awk '/^Mem:/ {print $2}'")
		if handle then
			result = handle:read("*all")
			handle:close()
			return tonumber(result:match("%d+"))
		end
	elseif os == "OSX" or jit.os == "BSD" then
		handle = io.popen("sysctl -n hw.memsize 2>/dev/null || sysctl -n hw.physmem")
		if handle then
			result = handle:read("*all")
			handle:close()
			return tonumber(result:match("%d+"))
		end
	end
	return 0
end

local function temp() return true end
local metatemp = setmetatable(table, {__index = function() return temp end})
game = {
	resized = Signal(),
	bound = {members = {}, scroll = {x = 0, y = 0}, super = metatemp},
	members = {},
	scroll = {x = 0, y = 0},
	super = metatemp,

	width = -1,
	height = -1,
	isSwitchingState = false,
	dt = 0,

	keys = loxreq "input.keyboard",
	gamepads = loxreq "input.gamepad",
	mouse = loxreq "input.mouse",
	touch = loxreq "input.touch",
	display = Display,
	cameras = loxreq "managers.cameramanager",
	sound = loxreq "managers.soundmanager",
	save = loxreq "util.save",

	system = {
		arch = jit.arch,
		os = love.system.getOS(),
		device = love.system.getDevice(),
		ram = getram()
	}
}
Mouse = game.mouse

Classic.implement(game, Group)
Classic.implement(game.bound, Group)

TextInput = Signal()

local function triggerCallback(callback, ...) if callback then callback(...) end end

function game.getState(front) return front and Gamestate.current() or Gamestate.stack[1] end

function game.resetState(force, ...) game.switchState(getmetatable(game.getState())(...), force) end

function game.discardTransition() (game.getState() or metatemp):discardTransition() end

local requestedState = nil
function game.switchState(state, force)
	local stateOnCall = game.getState()
	if force or not stateOnCall then
		requestedState = state
		state.skipTransIn = true
		return
	end

	stateOnCall:startOutro(function()
		if game.getState() == stateOnCall then
			requestedState = state
		else
			print("startOutro callback was called after the state was switched. This will be ignored.")
		end
	end)
end

function game.openSubstate(substate) return Gamestate.push(substate) end

function game.closeSubstate(substate)
	Gamestate.pop(table.find(Gamestate.stack, substate))
	for _, o in pairs(substate.members) do
		if type(o) == "table" and o.destroy then o:destroy() end
	end
end

function game.init(app, state, ...)
	local width, height = app.width, app.height
	if app.adaptableWidth then
		local sw, sh = love.graphics.getDimensions()
		if sw > 0 and sh > 0 and sw >= sh then width = math.max(1, math.floor(height * sw / sh)) end
	end
	game.width, game.height = width, height
	Display.refresh()

	Toast.init(love.graphics.getDimensions())
	game:add(Toast)

	local path = loxreq.path:gsub("%.", "/")
	Sprite.defaultTexture = love.graphics.newImage(path .. "/assets/default.png")

	Camera.__init()
	game.cameras.reset()
	game.bound:add(game.cameras)

	Transition.__init(width, height, game.bound)

	love.mouse.setVisible(false)

	triggerCallback(game.onPreStateEnter, state)
	Gamestate.switch(state(...))
end

function game.keypressed(...) game.keys.onPressed(...) end

function game.keyreleased(...) game.keys.onReleased(...) end

function game.touchpressed(id, x, y, dx, dy, p, time)
	VirtualPad.press(id, x, y, p, time)
	game.touch.onPressed(id, x, y, dx, dy, p)
end

function game.touchreleased(id, x, y, dx, dy, p, time)
	VirtualPad.release(id, x, y, p, time)
	game.touch.onReleased(id, x, y, dx, dy, p)
end

function game.touchmoved(id, x, y, dx, dy, p, time)
	game.touch.onMoved(id, x, y, dx, dy, p)
end

function game.wheelmoved(x, y) game.mouse.wheel = y end

function game.mousemoved(x, y) game.mouse.onMoved(x, y) end

function game.mousepressed(x, y, button)
	if type(x) == "number" and type(y) == "number" then
		game.mouse.onMoved(x, y)
	end
	game.mouse.onPressed(button)
end

function game.mousereleased(x, y, button)
	if type(x) == "number" and type(y) == "number" then
		game.mouse.onMoved(x, y)
	end
	game.mouse.onReleased(button)
end

function game.textinput(t) TextInput:dispatch(t) end

local function switch(state)
	local retained = state.retainOnSwitch or {}
	game.cameras.reset()
	game.sound.destroy()

	game.keys.onPress:destroy()
	game.keys.onRelease:destroy()

	VirtualPad.reset()

	Timer.globalManager:clear()
	Tween.clear()

	triggerCallback(game.onPreStateSwitch, state)

	for _, s in ipairs(Gamestate.stack) do
		for _, o in pairs(s.members) do
			if type(o) == "table" and o.destroy and not retained[o] then o:destroy() end
		end
		if s.substate then
			Gamestate.pop(table.find(Gamestate.stack, s.substate))
			for _, o in pairs(s.substate.members) do
				if type(o) == "table" and o.destroy and not retained[o] then o:destroy() end
			end
			s.substate = nil
		end
		if state.deferCollection or next(retained) then collectgarbage("step",64) else collectgarbage() end
	end

	triggerCallback(game.onPreStateEnter, state)

	Gamestate.switch(state)
	game.isSwitchingState = false

	triggerCallback(game.onPostStateSwitch, state)

	if state.deferCollection or next(retained) then collectgarbage("step",64) else collectgarbage() end
end

function game.update(real_dt)
	local dt = game.dt
	local low = math.min(math.log(1.101 + dt), 0.1)
	dt = real_dt - dt > low and dt + low or real_dt

	game.dt = dt

	for _, o in ipairs(Flicker.instances) do o:update(dt) end
	game.sound.update(dt)
	game.gamepads.update()

	if requestedState ~= nil then
		dt, game.isSwitchingState = 0, true
		requestedState = switch(requestedState)
	end

	if dt ~= 0 then
		if Timer.globalManager then
			Timer.globalManager:update(dt)
		end
		Tween.update(dt)
	end

	if not game.isSwitchingState then Gamestate.update(dt) end
	for _, o in ipairs(game.bound.members) do triggerCallback(o.update, o, dt) end
	for _, o in ipairs(game.members) do triggerCallback(o.update, o, dt) end

	if dt ~= 0 then VirtualPad.updatePress() end

	game.keys.reset()
	game.gamepads.reset()
	game.mouse.reset()
	game.touch.reset()
end

function game.resize(w, h)
	if type(w) ~= "number" or type(h) ~= "number" or not (w > 0 and h > 0 and w < math.huge and h < math.huge) then return end
	Display.refresh()
	if Project.adaptableWidth then
		local oldWidth, oldHeight = game.width, game.height
		if oldHeight > 0 then
			game.width = w < h and Project.width or math.max(1, math.floor(oldHeight * w / h))
			if Transition then
				Transition.width, Transition.height = game.width, oldHeight
			end
			for _, camera in ipairs(game.cameras.list) do
				if camera.x == 0 and camera.y == 0 and camera.width == oldWidth and camera.height == oldHeight then
					camera:resize(game.width, oldHeight, camera.resolutionX, camera.resolutionY)
				end
			end
		end
	end
	Gamestate.resize(w, h)
	for _, o in ipairs(game.bound.members) do triggerCallback(o.resize, o, w, h) end
	for _, o in ipairs(game.members) do triggerCallback(o.resize, o, w, h) end
	game.resized:dispatch(w, h)
end

function game.focus(f)
	game.sound.onFocus(f)
	Gamestate.focus(f)
	for _, o in ipairs(game.bound.members) do triggerCallback(o.focus, o, f) end
	for _, o in ipairs(game.members) do triggerCallback(o.focus, o, f) end
end

function game.fullscreen(f)
	Gamestate.fullscreen(f)
	for _, o in ipairs(game.bound.members) do triggerCallback(o.fullscreen, o, f) end
	for _, o in ipairs(game.members) do triggerCallback(o.fullscreen, o, f) end
end

function game.quit()
	Gamestate.quit()
	for _, o in ipairs(game.bound.members) do triggerCallback(o.quit, o) end
	for _, o in ipairs(game.members) do triggerCallback(o.quit, o) end
end

local _ogGetScissor, _ogSetScissor, _ogIntersectScissor
local _scX, _scY, _scW, _scH, _scSX, _scSY, _scvX, _scvY, _scvW, _scvH
local function getScissor() return _scvX, _scvY, _scvW, _scvH end
local function getRealScissor()
	return _scvX * _scSX + _scX, _scvY * _scSY + _scY, _scvW * _scSX, _scvH * _scSY
end

local function setScissor(x, y, w, h)
	_scvX, _scvY, _scvW, _scvH = x, y, w, h
	if not x then return _ogSetScissor() end
	_ogSetScissor(getRealScissor())
end

local function intersectScissor(x, y, w, h)
	if not _scvX then
		_scvX, _scvY, _scvW, _scvH = x, y, w, h
		return _ogSetScissor(getRealScissor())
	end
	_scvX, _scvY = math.max(_scvX, x), math.max(_scvY, y)
	_scvW, _scvH = math.max(math.min(_scvX + _scvW, x + w) - _scvX, 0), math.max(math.min(_scvY + _scvH, y + h) - _scvY, 0)
	_ogSetScissor(getRealScissor())
end

-- need a rework
local _scissors, _scissorn = {}, 0
function game.__pushBoundScissor(w, h, sx, sy)
	local idx = _scissorn * 6; _scissorn = _scissorn + 1
	_scissors[idx + 6], _scissors[idx + 5] = _scH, _scW
	_scissors[idx + 4], _scissors[idx + 3] = _scSY, _scSX
	_scissors[idx + 2], _scissors[idx + 1] = _scY, _scX
	_scSX, _scSY = math.abs(_scSX * sx), math.abs(_scSY * sy)
	_scX, _scW = (_scW - _scSX * math.abs(w)) / 2, math.abs(w)
	_scY, _scH = (_scH - _scSY * math.abs(h)) / 2, math.abs(h)
end

function game.__literalBoundScissor(w, h, sx, sy)
	local idx = _scissorn * 6; _scissorn = _scissorn + 1
	_scissors[idx + 6], _scissors[idx + 5] = _scH, _scW
	_scissors[idx + 4], _scissors[idx + 3] = _scSY, _scSX
	_scissors[idx + 2], _scissors[idx + 1] = _scY, _scX
	_scSX, _scSY = math.abs(sx), math.abs(sy)
	_scX, _scW = 0, math.abs(w)
	_scY, _scH = 0, math.abs(h)
end

function game.__popBoundScissor()
	_scissorn = _scissorn - 1; local idx = _scissorn * 6
	_scX, _scY = _scissors[idx + 1], _scissors[idx + 2]
	_scSX, _scSY = _scissors[idx + 3], _scissors[idx + 4]
	_scW, _scH = _scissors[idx + 5], _scissors[idx + 6]
end

function game.draw()
	local grap, w, h = love.graphics, game.width, game.height
	Gamestate.draw()

	local winW, winH = grap.getDimensions()
	local scale, xc, yc, wc, hc = math.min(winW / w, winH / h), grap.getScissor()

	_scW, _scH, _scSX, _scSY = winW, winH, scale, scale
	_scX, _scY = math.floor((winW - _scSX * w) / 2), math.floor((winH - _scSY * h) / 2)
	_scvX, _scvY, _scvW, _scvH = nil, nil, nil, nil

	_ogIntersectScissor, grap.intersectScissor = grap.intersectScissor, intersectScissor
	_ogGetScissor, grap.getScissor = grap.getScissor, getScissor
	_ogSetScissor, grap.setScissor = grap.setScissor, setScissor

	grap.push("all")
	grap.translate(_scX, _scY)
	grap.scale(scale)

	for _, o in ipairs(game.bound.members) do
		if o.__render and (not o._canDraw or o:_canDraw()) then
			o:__render(game)
		end
	end

	grap.pop()

	_ogSetScissor(xc, yc, wc, hc)
	grap.getScissor, grap.setScissor = _ogGetScissor, _ogSetScissor
	grap.intersectScissor = _ogIntersectScissor

	for _, o in ipairs(game.members) do
		if o.__render and (not o._canDraw or o:_canDraw()) then
			o:__render(game)
		end
	end
end
