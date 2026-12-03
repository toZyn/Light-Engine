local Convert = {}
local jobs = {}

-- LÖVE 11.5 can play Theora directly. Decode other containers on desktop
-- away from the render thread and reuse the result by content.
local worker = [[
	require("love.filesystem")
	local executable, base, key, bytes = ...
	local function quote(value)
		return "'" .. value:gsub("'", "'\\''") .. "'"
	end
	local input, partial, result = key .. ".mp4", key .. ".tmp.ogv", key .. ".ogv"
	if not love.filesystem.write(input, bytes) then return end
	local command = quote(executable) .. " -nostdin -v error -y -protocol_whitelist file -f mov -enable_drefs 0 -i " .. quote(base .. "/" .. input)
		.. " -map 0:v:0 -map '0:a:0?' -c:v libtheora -q:v 8 -pix_fmt yuv420p -c:a libvorbis "
		.. quote(base .. "/" .. partial)
	local status = os.execute(command)
	love.filesystem.remove(input)
	local ok = (status == true or status == 0)
		and os.rename(base .. "/" .. partial, base .. "/" .. result)
	if not ok then
		love.filesystem.remove(partial)
	end
]]

function Convert.prepare(path)
	local osName = love.system.getOS()
	if osName ~= "Linux" and osName ~= "OS X" then return nil, "MP4 decoder unavailable on " .. osName end
	local executable
	for _, candidate in ipairs({"/usr/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/opt/homebrew/bin/ffmpeg"}) do
		local file = io.open(candidate, "rb")
		if file then file:close(); executable = candidate; break end
	end
	if not executable then return nil, "FFmpeg is unavailable" end
	local info = love.filesystem.getInfo(path, "file")
	if not info or info.size > 256 * 1024 * 1024 then return nil, "MP4 missing or exceeds the conversion size limit" end
	local bytes, message = love.filesystem.read(path)
	if not bytes then return nil, message end
	if #bytes < 8 then return nil, "Invalid MP4 header" end
	local digest = love.data.encode("string", "hex", love.data.hash("sha256", bytes))
	local key = "video-cache/theora-v1-" .. digest
	local output = key .. ".ogv"
	if love.filesystem.getInfo(output, "file") then
		jobs[key] = nil
		return output
	end
	local job = jobs[key]
	if not job or not job:isRunning() then
		assert(love.filesystem.createDirectory("video-cache"))
		job = love.thread.newThread(worker)
		jobs[key] = job
		job:start(executable, love.filesystem.getSaveDirectory(), key, bytes)
	end
	return output, nil, job
end

return Convert
