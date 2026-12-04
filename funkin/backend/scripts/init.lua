---@class Script:Classic
local Script = Classic:extend("Script")

local function captureError(message)
	local ok, text = pcall(tostring, message)
	return {message = ok and text or "<unprintable script error>", traceback = debug.traceback("", 2)}
end

local function persistError(message, trace)
 return require("funkin.backend.recoverable-errors").report(message, trace, {source = "native-script"})
end

local closedEnv = setmetatable({}, {
	__index = function() error("closed") end,
	__newindex = function() error("closed") end,
})

-- script sandboxing
-- avoid game crashing / executing malicious code
-- http://lua-users.org/wiki/SandBoxes
-- this looks unclean i know -kaoy
local function errformat(s, thread)
	local i = debug.getinfo(thread or 3, "Sln")
	Logger.log("warn", ("%s:%i: %s not allowed"):format(i and i.short_src or "script", i and i.currentline or 0, s), 4)
end

local n = function() end
local nindex = setmetatable({}, {__call = n, __index = n, __newindex = n})

local function deny(name, toReturn)
	return function()
		errformat(name)
		if toReturn ~= nil then return toReturn end
		return nindex
	end
end
local function noindex(module)
	return setmetatable({}, {
		__index = function(_, k) return deny(module .. "." .. k) end,
	})
end
-- Names a mod may not overwrite: replacing these breaks every other script.
local PROTECTED = {
	math = {random = true, randomseed = true, floor = true, ceil = true, abs = true, max = true, min = true},
	table = {insert = true, remove = true, concat = true, sort = true},
	string = {format = true, gsub = true, sub = true, find = true, rep = true},
}

local function limitindex(name, blocklist)
	local mt = {
		__index = function(_, k)
			if _G[name][k] then
				if blocklist and blocklist[k] then
					return blocklist[k]
				end
			end
			return _G[name][k]
		end,
		__newindex = function(_, k, v)
			if PROTECTED[name] and PROTECTED[name][k] then
				deny(name .. "." .. tostring(k) .. " is reserved")( )
				return
			end
			_G[name][k] = v
		end
	}

	-- uhh workaround
	if name == "Script" then
		mt.__call = function(_, ...) return Script(...) end
	end
	return setmetatable({}, mt)
end

local blockset = {
	loxreq = true, dofile = true, loadfile = true, loadstring = true,
	load = true, module = true, rawset = true, rawget = true,
	rawequal = true, newproxy = true,
}

local modules = {
	debug = noindex("debug"),
	package = noindex("package"),
	io = noindex("io"),
	jit = noindex("jit"),
	ffi = noindex("ffi"),

	math = limitindex("math"),
	table = limitindex("table"),
	coroutine = limitindex("coroutine"),
	love = limitindex("love"),

	os = limitindex("os", {
		execute = deny("os.execute", false),
		remove = deny("os.remove", false),
		rename = deny("os.rename", false),
		tmpname = deny("tmpname", false),
		setenv = deny("os.setenv", false),
		getenv = deny("os.getenv", false),
		setlocale = deny("os.setlocale", false)
	}),
	string = limitindex("string", {
		dump = deny("string.dump", "")
	}),

	Script = limitindex("Script", {
		addToEnv = deny("Script addToEnv")
	})
}

-- 5.1 environment helpers, restored because LÖVE's LuaJIT omits them.
local envRefs = setmetatable({}, {__mode = "k"})

local function sandboxGetfenv(level)
	local native = rawget(_G, "getfenv")
	if type(level) == "function" then
		return envRefs[level] or (native and native(level)) or _G
	end
	level = tonumber(level) or 1
	if level == 0 then return _G end
	if native then
		local ok, value = pcall(native, level + 1)
		if ok and value then return value end
	end
	local info = debug and debug.getinfo and debug.getinfo(level + 1, "f")
	if info and info.func then return envRefs[info.func] or _G end
	return _G
end

local function sandboxSetfenv(target, env)
	if type(env) ~= "table" then
		error("bad argument #2 to 'setfenv' (table expected)", 2)
	end
	local native = rawget(_G, "setfenv")
	if type(target) == "function" then
		envRefs[target] = env
		if native then pcall(native, target, env) end
		return target
	end
	-- Level form. Without the 5.1 builtin a running chunk cannot be re-pointed from
	-- Lua, so the mapping is remembered and the script keeps executing.
	envRefs[tonumber(target) or target] = env
	return target
end

modules.getfenv = sandboxGetfenv
modules.setfenv = sandboxSetfenv

modules.require = function(path)
	path = path:gsub("%.", "/")

	local classDir = paths.getPath("data/classes/" .. path)
	if paths.exists(classDir, "directory") and
		paths.exists(classDir .. "/init.lua", "file") then
		local scr = Script("data/classes/" .. path .. "/init")
		if not scr.chunk then error("Script require failed: " .. path, 2) end
		return scr.chunk()
	end

	local scr = Script("data/classes/" .. path)
	if not scr.chunk then error("Script require failed: " .. path, 2) end
	return scr.chunk()
end

local mtenv = {
	__index = function(_, k)
		if blockset[k] then
			return deny(k)
		end
		return modules[k] or _G[k]
	end
}

function Script.addToEnv(k, v) modules[k] = modules[k] or v end

Script.messages = Signal()
Script.Event_Continue = 1
Script.Event_Cancel = 2

function Script:new(path, notFoundMsg, noLink, fullPath, configure, loader)
	self.path = path
	self.variables = {}
	self.notFoundMsg = notFoundMsg ~= false
	self.closed = false
	self.chunk = nil
	self.__failedfunc = {}
	self.__failcount = {}

	self.errorCallback = Signal()
	self.closeCallback = Signal()

	local s, err = xpcall(function()
		local p, vars = path, self.variables

		local chunk, loadError
		if fullPath then
			if love.filesystem.getInfo(p, "file") then
				if loader then chunk, loadError = loader(p, self)
				else chunk, loadError = love.filesystem.load(p) end
			end
		else
			chunk, loadError = paths.getLua(p)
		end
		if not chunk and loadError then error(loadError, 0) end
		if chunk then
			if not p:endsWith("/") then p = p .. "/" end
			self:set("close", function() self:close() end)
			self:set("Event_Continue", Script.Event_Continue)
			self:set("Event_Cancel", Script.Event_Cancel)
			self:set("SCRIPT_PATH", p)
			self:set("state", game.getState())
			self:set("script", self)
			self._addonModules = require("funkin.backend.modding.moduleloader").new(self, modules.require)
			self._addonModules:bind()
			require("funkin.backend.modding.addonassets").bind(self)
			require("funkin.backend.recoverable-errors").bind(self)

			self:set("send", function(...)
				if self.closed then return end
				Script.messages:dispatch(self.path, ...)
			end)

			self.receiveFunc = function(...)
				self:call("receive", ...)
				self.__failedfunc["receive"] = nil
			end
			Script.messages:add(self.receiveFunc)

			setfenv(chunk, setmetatable(vars, mtenv))
			if not noLink then
				self:linkObject(game.getState())
			end
			if configure then configure(self) end
			chunk()
		else
			if not self.notFoundMsg then return end
			local message = "Script not found for " .. paths.getPath(p)
			persistError(message, debug.traceback("", 2))
			self:close()
			return
		end

		if not self.closed then self.chunk = chunk end
	end, captureError)

	if not s then
		local message = string.format('Failed to load %s: %s', path, err.message)
		persistError(message, err.traceback)
		self:close()
		self.errorCallback:dispatch("chunk")
	end
end

function Script:set(var, value)
	if self.closed then return end
	rawset(self.variables, var, value)

end

function Script:linkObject(link)
	local cur = getmetatable(self.variables)
	local s = self.variables
	if not s or not link then return end
	local boundMethods = {}
	local prevUnlink = self._unlink
	local new = {
		__index = function(_, k)
			if not link then return closedEnv.__index() end
			local val = link[k]
			if val ~= nil then
				if type(val) == "function" then
					local bm = boundMethods[k]
					if not bm or bm._fn ~= val then
						local fn = function(...)
							if not link then return closedEnv.__index() end
							return val(link, ...)
						end
						bm = {_fn = val, _call = fn}
						boundMethods[k] = bm
					end
					return bm._call
				end
				return val
			end
			if not cur then return nil end
			return type(cur.__index) == "table" and
				cur.__index[k] or cur.__index(s, k)
		end,
		__newindex = function(_, k, v)
			if not link then return closedEnv.__newindex() end
			-- avoid overriding functions
			-- was other method but it kinda fucked up callbacks
			if k ~= nil and link[k] ~= nil and type(link[k]) ~= "function" then
				link[k] = v; return
			end
			if not cur then return rawset(s, k, v) end
			return cur.__newindex and
				cur.__newindex(s, k, v) or rawset(s, k, v)
		end
	}
	self._unlink = function()
		if prevUnlink then prevUnlink(); prevUnlink = nil end
		link = nil
		cur = nil
		s = nil
		if boundMethods then table.clear(boundMethods); boundMethods = nil end
	end
	setmetatable(self.variables, new)
end

function Script:hasCallback(name)
	return not self.closed and type(rawget(self.variables, name)) == "function"
end

function Script:callResult(func, ...)
	if self.closed then return end

	local f = rawget(self.variables, func)

	if f and type(f) == "function" then
		local s, err = xpcall(f, captureError, ...)
		if s then
			-- A callback that recovers stops being marked as failed.
			if self.__failedfunc[func] then self.__failedfunc[func] = nil end
			return err, true
		else
			-- Retry on the next frame so a transient error does not disable cleanup.
			local failures = (self.__failcount[func] or 0) + 1
			self.__failcount[func] = failures
			self.__failedfunc[func] = true
			-- Report the first failure and then a heartbeat, so a callback that
			-- throws every frame cannot fill the diagnostics store.
			if failures == 1 or failures % 300 == 0 then
				local message = string.format('%s failed at %s (%d time%s): %s',
					self.path, func, failures, failures == 1 and "" or "s", err.message)
				persistError(message, err.traceback)
			end
			self.errorCallback:dispatch(func)
		end
	end
	return
end

function Script:call(func, ...)
	if self.closed then return true end
	local result, called = self:callResult(func, ...)
	if result ~= nil then return result end
	if called then return true end
end

function Script:close()
	local vars = self.variables
	if self._unlink then self._unlink(); self._unlink = nil end
	if vars then
		table.clear(vars)
		setmetatable(vars, closedEnv)
	end
	if self.chunk then setfenv(self.chunk, closedEnv) end
	self.variables = nil
	self.chunk = nil
	self.__failedfunc = {}

	if not self.closed then
		self.closed = true
		self.closeCallback:dispatch()
		Script.messages:remove(self.receiveFunc)
	end
	self.receiveFunc = nil
	if self._addonModules then self._addonModules:close(); self._addonModules = nil end
end

return Script
