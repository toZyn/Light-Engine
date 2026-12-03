local Bindings = require "engine-addons.psych-runtime.modules.psych.bindings"
local callbacks

local function loadCallbacks()
	local source = assert(love.filesystem.read("engine-addons/psych-runtime/modules/psych/upstream.lua"))
	local shim = assert(Bindings.runShim(nil, source), "Could not load the bundled Psych runtime")
	local host = {lua = shim.state(), callbacks = {}, customFunctions = {}}
	function host:addLocalCallback(name, callback)
		shim.scope.Lua_helper.add_callback(self.lua, name, callback)
	end
	shim.install(host)
	return shim.bridge.registryFor(host.lua).callbacks
end

local Helpers = {}
function Helpers.install(api)
	callbacks = callbacks or loadCallbacks()
	for _, name in ipairs({"stringStartsWith", "stringEndsWith", "stringTrim"}) do
		api[name] = assert(callbacks[name])
	end
	local split = assert(callbacks.stringSplit)
	api.stringSplit = function(value, delimiter)
		local result = {}
		-- The native Psych target splits code points. Haxe's vanilla Lua
		-- standard library splits bytes for an empty delimiter.
		if delimiter == "" then
			for character in value:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
				result[#result + 1] = character
			end
			return result
		end
		local array = split(value, delimiter)
		for i = 0, array.length - 1 do result[i + 1] = array[i] end
		return result
	end
end

return Helpers
