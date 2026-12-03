local psych = {name = "Psych"}

function psych.parse(data)
	local char = Parser.getDummyChar()

	Parser.pset(char, "sprite", data.image)
	if type(data.image) == "string" and data.image:find(",", 1, true) then
		char.spriteSheets = {}
		for key in data.image:gmatch("[^,]+") do
			key = key:match("^%s*(.-)%s*$")
			if key ~= "" then char.spriteSheets[#char.spriteSheets + 1] = key end
		end
		char.sprite = char.spriteSheets[1]
	end
	Parser.pset(char, "icon", data.healthicon)
	Parser.pset(char, "antialiasing", not data.no_antialiasing)

	Parser.pset(char, "position", data.position)
	Parser.pset(char, "camera_points", data.camera_position)
	Parser.pset(char, "flip_x", data.flip_x)
	Parser.pset(char, "scale", data.scale)
	Parser.pset(char, "sing_duration", data.sing_duration)
	if type(data.vocals_file) == "string" and data.vocals_file ~= "" then
		char.psychVocalsFile = data.vocals_file
	end

	char.animations = {}
	for _, anim in pairs(data.animations) do
		local animation = {
			anim.anim,
			anim.name,
			anim.indices,
			anim.fps,
			anim.loop,
			anim.offsets
		}
		table.insert(char.animations, animation)
	end

	if data.healthbar_colors ~= nil then
		char.color = string.format("#%02x%02x%02x", unpack(data.healthbar_colors))
	end

	return char
end

return psych
