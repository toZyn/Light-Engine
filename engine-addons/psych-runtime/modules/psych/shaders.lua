local Shaders = {}
local attachments = setmetatable({}, {__mode = "k"})

-- love's shader prelude already defines the GLSL2/GLSL3 compatibility macros
-- (texture, texture2D, attribute, varying, ...). Psych mods ship their own
-- copies, which makes the driver abort with
--   ERROR: '#define' : Macro redefined; different substitutions: texture
-- Dropping the duplicates and rewriting the call sites to love's `Texel` keeps
-- the shader compiling with identical behaviour.
local PRELUDE_MACROS = {
	texture = true, texture2D = true, textureLod = true, textureProj = true,
	attribute = true, varying = true, gl_FragColor = true, gl_FragData = true,
}

local function stripDuplicateMacros(source)
	local seen, kept = {}, {}
	for line in (source .. "\n"):gmatch("([^\n]*)\n") do
		local macro = line:match("^%s*#%s*define%s+([%w_]+)")
		local duplicate = macro and (seen[macro] or PRELUDE_MACROS[macro])
		if not duplicate then
			if macro then seen[macro] = true end
			kept[#kept + 1] = line
		end
	end
	return table.concat(kept, "\n")
end

local function translate(source, vertex)
	if source:find("vec4%s+effect%s*%(") then return source end
	source = source:gsub("#pragma%s+header[^\n]*", "")
	source = source:gsub("#version[^\n]*", "")
	source = stripDuplicateMacros(source)
	source = source:gsub("%f[%w_]flixel_texture2D%f[^%w_]", "Texel")
	source = source:gsub("%f[%w_]texture2D%f[^%w_]", "Texel")
	-- A bare `texture(...)` call (GLSL3 spelling) must reach love's Texel too.
	source = source:gsub("%f[%w_]texture%s*%(", "Texel(")
	source = source:gsub("%f[%w_]gl_FragColor%f[^%w_]", "psychOutput")
	-- `bitmap` is the sampled image under HaxeFlixel/OpenFL naming. The moved body
	-- must receive it as a parameter: effect() parameters are not visible inside a
	-- separate top-level function, which failed to compile with
	-- "ERROR: 'bitmap' : undeclared identifier".
	local alias = source:match("#%s*define%s+([%a_][%w_]*)%s+main%s*[%c]")
	local entry = alias or "main"
	if alias then source = source:gsub("#%s*define%s+" .. alias .. "[^\n]*", "") end
	source = source:gsub("void%s+" .. entry .. "%s*%(%s*void%s*%)", "void " .. entry .. "()")
	local rewritten, mains = source:gsub("void%s+" .. entry .. "%s*%(%s*%)%s*{", "void psychMain(Image bitmap) {")
	if mains ~= 1 then error("Psych fragment shader must declare one void main()", 2) end
	local declaration = vertex and "varying vec2 psychUV;\n#define openfl_TextureCoordv psychUV\n"
		or "#define openfl_TextureCoordv VaryingTexCoord.xy\n"
	-- `bitmap` is OpenFL's name for the sampled image. LÖVE only exposes it as
	-- effect()'s Image parameter, so it is threaded into the body as an argument
	-- (a top-level `Image bitmap;` global is not assignable in GLSL).
	return declaration .. [[
extern vec2 openfl_TextureSize;
vec4 psychOutput;
]] .. rewritten .. [[

vec4 effect(vec4 color, Image bitmap, vec2 uv, vec2 screen) {
	psychOutput = vec4(0.0);
	psychMain(bitmap);
	return psychOutput * color;
}
]]
end

local function translateVertex(source)
	if source:find("vec4%s+position%s*%(") then return source, false end
	source = source:gsub("#pragma%s+header[^\n]*", "")
	source = source:gsub("#version[^\n]*", "")
	source = source:gsub("#pragma%s+body[^\n]*",
		"psychPosition = openfl_Matrix * openfl_Position; psychUV = VertexTexCoord.xy;")
	source = source:gsub("%f[%w_]gl_Position%f[^%w_]", "psychPosition")
	source = source:gsub("%f[%w_]openfl_TextureCoordv%f[^%w_]", "psychUV")
	local rewritten, mains = source:gsub("void%s+main%s*%(%s*%)%s*{", "void psychVertexMain() {")
	if mains ~= 1 then error("Psych vertex shader must declare one void main()", 2) end
	return [[
varying vec2 psychUV;
vec4 psychPosition;
mat4 openfl_Matrix;
vec4 openfl_Position;
#define openfl_TextureCoord VertexTexCoord.xy
]] .. rewritten .. [[

vec4 position(mat4 transformProjection, vec4 vertexPosition) {
	openfl_Matrix = transformProjection;
	openfl_Position = vertexPosition;
	psychPosition = transformProjection * vertexPosition;
	psychUV = VertexTexCoord.xy;
	psychVertexMain();
	return psychPosition;
}
]], true
end

function Shaders.install(compat, api)
	local sources, targets, loose = {}, {}, {}
	local function remove(tag)
		local entry = targets[tag]
		if not entry then return end
		if entry.object.shader == entry.shader then
			entry.object.shader = entry.previous
			entry.object.psychPrefilters = entry.previousFilters
			if not entry.previousFilters and entry.object.clearPsychFilterBuffers then
				entry.object:clearPsychFilterBuffers()
			end
		end
		local active = attachments[entry.object]
		active[entry] = nil
		for other in pairs(active) do
			if other.previous == entry.shader then
				other.previous, other.previousFilters = entry.previous, entry.previousFilters
			end
		end
		if not next(active) then attachments[entry.object] = nil end
		targets[tag] = nil
		if entry.owned then entry.shader:release() end
	end

	api.initLuaShader = function(name)
		compat:_active()
		if type(name) ~= "string" or not name:match("^[%w_%-]+$") then
			require("engine-addons.psych-runtime.modules.psych.reflection").warn(
				"initLuaShader skipped: invalid shader name " .. tostring(name))
			return false
		end
		if ClientPrefs.data.shader == false then return false end
		local fragment = paths.getMods("shaders/" .. name .. ".frag")
		local vertex = paths.getMods("shaders/" .. name .. ".vert")
		local vertexSource, useVarying
		if love.filesystem.getInfo(vertex, "file") then
			vertexSource, useVarying = translateVertex(assert(love.filesystem.read(vertex)))
		end
		local source, message = love.filesystem.read(fragment)
		if not source and vertexSource then
			source = "void main() { gl_FragColor = flixel_texture2D(bitmap, openfl_TextureCoordv); }"
		end
		if not source then
			require("engine-addons.psych-runtime.modules.psych.reflection").warn(
				"Cannot read Psych shader " .. tostring(name) .. ": " .. tostring(message))
			return false
		end
		sources[name] = {pixel = translate(source, useVarying), vertex = vertexSource}
		return true
	end

	local function compile(name)
		if ClientPrefs.data.shader == false then return end
		if not sources[name] then api.initLuaShader(name) end
		local source = assert(sources[name])
		if source.vertex then return love.graphics.newShader(source.pixel, source.vertex) end
		return love.graphics.newShader(source.pixel)
	end

	local function attach(tag, object, shader, owned, filters)
		if shader:hasUniform("openfl_TextureSize") then
			local texture = object.texture or object.canvas
			local width, height = object.width or game.width, object.height or game.height
			if texture and texture.getDimensions then width, height = texture:getDimensions() end
			shader:send("openfl_TextureSize", {width, height})
		end
		remove(tag)
		local entry = {
			object = object, shader = shader, previous = object.shader, previousFilters = object.psychPrefilters,
			uniforms = {}, owned = owned
		}
		targets[tag] = entry
		local active = attachments[object] or {}
		active[entry], attachments[object] = true, active
		object.shader, object.psychPrefilters = shader, filters
	end

	api.setSpriteShader = function(tag, name)
		compat:_active()
		local object = compat:_object(tag, true)
		if not object then return false end
		-- A shader that fails to compile must not take the whole script with it:
		-- Psych mods attach optional effects and only need the sprite to keep drawing.
		local ok, shader = pcall(compile, name)
		if not ok then
			require("engine-addons.psych-runtime.modules.psych.reflection").warn(
				"shader " .. tostring(name) .. " skipped: " .. tostring(shader))
			return false
		end
		if not shader then return false end
		attach(tag, object, shader, true)
		return true
	end
	compat.psychShaderBindings = {
		create = function(name)
			local ok, shader = pcall(compile, name)
			if not ok then
				-- A shader that fails to compile is a visual loss, not a script
				-- failure. Psych's own shader helpers never abort the calling
				-- callback; returning nil here let `shader.setFloat(...)` throw
				-- inside the HScript interpreter, which swallowed the error and left
				-- onCreate half-executed with no diagnostic.
				require("engine-addons.psych-runtime.modules.psych.reflection").warn(
					"runtime shader " .. tostring(name) .. " unavailable: " .. tostring(shader))
				return nil
			end
			if not shader then return nil end
			loose[shader] = true
			return shader
		end,
		invalidate = function(name)
			local existed = sources[name] ~= nil
			sources[name] = nil
			return existed
		end,
		share = function(tag, object)
			local entry = targets[tag]
			if not entry or entry.object ~= object or entry.shader ~= object.shader then return end
			-- Camera filters can keep using a sprite shader after the sprite detaches.
			entry.owned = false
			loose[entry.shader] = true
			return entry.shader
		end,
		attach = function(tag, object, shader)
			assert(loose[shader], "HScript shader is not owned by this script")
			attach(tag, object, shader, false)
		end,
		filters = function(tag, object, list)
			for _, shader in ipairs(list) do
				assert(loose[shader], "HScript shader is not owned by this script")
			end
			local last = table.remove(list)
			attach(tag, object, last, false, #list > 0 and list or nil)
		end,
		remove = remove
	}
	api.removeSpriteShader = function(tag) compat:_active(); remove(tag) end

	local function send(tag, uniform, ...)
		compat:_active()
		local entry = targets[tag]
		if not entry then return false end
		if type(uniform) ~= "string" then return false end
		if not entry.shader:hasUniform(uniform) then
			if not entry.missingUniforms then entry.missingUniforms = {} end
			if not entry.missingUniforms[uniform] then
				entry.missingUniforms[uniform] = true
				compat:psychWarn("Unknown shader uniform " .. tostring(uniform) .. " on " .. tostring(tag))
			end
			return false
		end
		entry.shader:send(uniform, ...)
		entry.uniforms[uniform] = select(1, ...)
		return true
	end
	api.setShaderFloat = send
	api.setShaderBool = api.setShaderFloat
	api.setShaderInt = api.setShaderFloat
	local function sendArray(tag, uniform, values)
		assert(type(values) == "table", "Expected a shader uniform array")
		if values.length then
			return send(tag, uniform, unpack(values, 0, values.length - 1))
		end
		return send(tag, uniform, unpack(values))
	end
	api.setShaderFloatArray, api.setShaderIntArray, api.setShaderBoolArray = sendArray, sendArray, sendArray
	api.setShaderSampler2D = function(tag, uniform, image)
		local texture = assert(paths.getImage(image), "Missing Psych shader image: " .. tostring(image))
		return send(tag, uniform, texture)
	end
	local function getUniform(tag, uniform)
		local entry = targets[tag]
		if entry then return entry.uniforms[uniform] end
	end
	api.getShaderFloat, api.getShaderInt, api.getShaderBool = getUniform, getUniform, getUniform

	local removeObject = compat._remove
	compat._remove = function(self, tag, destroy)
		if destroy then remove(tag) end
		return removeObject(self, tag, destroy)
	end
	compat.disposePsychShaders = function()
		for tag in pairs(targets) do remove(tag) end
		for shader in pairs(loose) do shader:release() end
		loose = {}
	end
end

return Shaders
