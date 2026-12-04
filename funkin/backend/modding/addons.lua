-- mods the sequel
local ModdingUtil = require "funkin.backend.modding.util"
local lfs = love.filesystem
local ModuleLoader = require "funkin.backend.modding.moduleloader"
local modFormats = {}

local Addons = {all = {}, root = Storage.getContentRoot("addons")}

local function persistSelection()
 -- Android may terminate the process without calling love.quit.
 return game.save.bind("funkin")
end

if Storage.mounted then
	-- Android/media is already mounted by the storage backend.
elseif love.system.getDevice() == "Desktop" and lfs.isFused() and
	lfs.mount(lfs.getSourceBaseDirectory(), "root") then
	Addons.root = "root/" .. Addons.root
end

function Addons.getBanner(addon) return ModdingUtil.getBanner(Addons.root, addon.path) end
function Addons.getIcon(addon) return ModdingUtil.getIcon(Addons.root, addon.path) end
function Addons.getMetadata(addon)
	if type(addon) == "string" then
		local id = addon; addon = nil
		for _, item in ipairs(Addons.all) do if item.path == id then addon = item; break end end
		if not addon then error("[Addons] addon is not installed: " .. id, 2) end
	end
	return ModdingUtil.getMeta(Addons.root, addon.path)
end

function Addons.has(id, activeOnly)
	for _, addon in ipairs(Addons.all) do
		if addon.path == id then return not activeOnly or addon.active == true end
	end
	return false
end

function Addons.list(activeOnly)
	local snapshot = {}
	for _, addon in ipairs(Addons.all) do
		if not activeOnly or addon.active then
			snapshot[#snapshot + 1] = {path = addon.path, active = addon.active == true}
		end
	end
	return snapshot
end

function Addons.hasModule(id, name)
	local ok, path = pcall(function() return require("funkin.backend.modding.moduleloader").resolve(Addons, id, name) end)
	return ok, ok and path or nil
end

function Addons.invalidateModFormats()
	table.clear(modFormats)
end

-- Addon priority matches asset lookup. The first detector to return a label wins.
function Addons.describeMod(root)
	if modFormats[root] == nil then
		modFormats[root] = false
		for _, addon in ipairs(Addons.all) do
			if addon.active and type(addon.modDetector) == "string" then
				local resolved, path = pcall(ModuleLoader.resolve, Addons, addon.path, addon.modDetector)
				if resolved then
					local detector = Script(path, false, true, true)
					local result = detector:call("detectModFormat", root)
					detector:close()
					if type(result) == "string" and result:match("%S") and not result:find("%c") then
						modFormats[root] = result
						break
					end
				end
			end
		end
	end
	return modFormats[root] or nil
end

function Addons.sortAddons()
	Addons.invalidateModFormats()
	local order = game.save.data.addons.order
	table.sort(Addons.all, function(a, b)
		return (table.find(order, a.path) or math.huge) < (table.find(order, b.path) or math.huge)
	end)
end

function Addons.move(addon, n)
	local name = addon.path

	local order = game.save.data.addons.order
	local idx, new = table.find(order, name), nil

	if idx then
		new = ((idx - 1 + n) % #order) + 1
		table.shift(order, idx, new)
		Addons.sortAddons()
		return persistSelection()
	end
end

function Addons.setState(addon, enabled)
	Addons.invalidateModFormats()
	addon.active = enabled
	game.save.data.addons.active[addon.path] = addon.active
	return persistSelection()
end

function Addons.reload()
	Addons.invalidateModFormats()
	table.clear(Addons.all)
	if not paths.exists(Addons.root, "directory") then return end

	if not game.save.data.addons then
		game.save.data.addons = {
			order = {},
			active = {}
		}
	end

	local existent = {}

	for _, dir in ipairs(lfs.getDirectoryItems(Addons.root)) do
		if lfs.getInfo(Addons.root .. "/" .. dir, "directory") then
			local addon = {
				path = dir,
				modDetector = ModdingUtil.getMeta(Addons.root, dir).modDetector,
				active = game.save.data.addons.active[dir] or false
			}
			if not table.find(game.save.data.addons.order, dir) then
				table.insert(game.save.data.addons.order, dir)
			end
			table.insert(Addons.all, addon)
			existent[dir] = true
		end
	end

	if game.save.data.addons.order then
		for i = #game.save.data.addons.order, 1, -1 do
			if not existent[game.save.data.addons.order[i]] then
				table.remove(game.save.data.addons.order, i)
			end
		end
	end

	if game.save.data.addons.active then
		for name in pairs(game.save.data.addons.active) do
			if not existent[name] then
				game.save.data.addons.active[name] = nil
			end
		end
	end

	Addons.sortAddons()
end

return Addons
