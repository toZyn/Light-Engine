local Character = Sprite:extend("Character")
local FrameCollection = loxreq "animation.frame.collection"

Character.directions = {"left", "down", "up", "right"}
Character.editorMode = false

function Character:activateScript()
 self._deferredScript=nil
 self.script=Script("data/characters/"..self.char,false)
 self.script:linkObject(self)
 self.script:set("self",self)
 self.script:call("create")
end

function Character:new(x, y, char, isPlayer, deferScript)
 local originX,originY=x or 0,y or 0
	Character.super.new(self, x, y)

 self.char=char or "bf"
 if not Character.editorMode then
  if deferScript then self._deferredScript=true else self:activateScript() end
 end

	self.char = char or "bf"
	self.isPlayer = isPlayer == true
	self.__reverseDraw = false

	local data, type = Parser.getCharacter(self.char)
	self.data = data

	if Character.editorMode then
		self.animationsTable = table.clone(data.animations or {})
		self.animOffsets = {}
		for _, animation in ipairs(self.animationsTable) do
			animation[6] = animation[6] or {0, 0}
			local offset = animation[6]
			self.animOffsets[animation[1]] = {
				x = offset[1] or 0,
				y = offset[2] or 0
			}
		end

		local position = data.position or {0, 0}
		self.positionTable = {
			x = position[1] or 0,
			y = position[2] or 0
		}
		self.imageFile = data.sprite or ""
		self.jsonFlipX = data.flip_x == true
		self.jsonAntialiasing = data.antialiasing ~= false
		self.jsonScale = data.scale or 1
	end

	local spriteName = tostring(data.sprite or "")
	local fullpath = paths.getPath('images/' .. spriteName)
	local hasAnimAtlas = spriteName ~= "" and paths.exists(fullpath, "directory")
		and paths.exists(fullpath .. "/Animation.json", "file")
	local hasSheetAtlas = paths.hasSheetAtlas(spriteName)

	if not hasAnimAtlas and not hasSheetAtlas and not Character.editorMode
		and self.char ~= "bf-dead" and self.char:sub(-5) == "-dead" then
		local fbData = Parser.getCharacter("bf-dead")
		local fbSprite = tostring(fbData and fbData.sprite or "")
		local fbPath = paths.getPath('images/' .. fbSprite)
		local fbAnimAtlas = fbSprite ~= "" and paths.exists(fbPath, "directory")
			and paths.exists(fbPath .. "/Animation.json", "file")
		local fbSheetAtlas = paths.hasSheetAtlas(fbSprite)
		if fbAnimAtlas or fbSheetAtlas then
			Logger.log("warn", "Character \"" .. tostring(char) .. "\" missing sprite \"" .. fullpath
				.. "\", falling back to \"bf-dead\"")
			data = fbData
			self.data = fbData
			self.char = "bf-dead"
			spriteName = fbSprite
			fullpath = fbPath
			hasAnimAtlas = fbAnimAtlas
			hasSheetAtlas = fbSheetAtlas
		end
	end

	if hasAnimAtlas then
		self._animAtlas = AnimateAtlas(0, 0, paths.getAnimateAtlas(spriteName))
	elseif hasSheetAtlas then
		local atlas = paths.getAtlas(spriteName, not data.antialiasing)
		if atlas and data.spriteSheets and #data.spriteSheets > 1 then
			local combined = FrameCollection(atlas.texture)
			combined:addCollection(atlas)
			for index = 2, #data.spriteSheets do
				combined:addCollection(paths.getAtlas(data.spriteSheets[index]))
			end
			atlas = combined
		end
		self:setFrames(atlas)
	else
		Logger.log("error", "Character \"" .. char .. "\" has invalid image path: \"" .. fullpath .. "\"")
		self.exists = false
	end

	self.anim = self._animAtlas and self._animAtlas.animation or self.animation

	if data.scale and data.scale ~= 1 then
		self:setGraphicSize(math.floor(self.width * data.scale))
		self.scale:set(data.scale, data.scale)
		if type == "Psych" then
			self:updateHitbox()
		end
	end

	self.icon = data.icon or char
	self.iconColor = data.color

	self.flipX = data.flip_x == true
	self.antialiasing = ClientPrefs.data.antialiasing and data.antialiasing ~= false
	self.voiceSuffix = data.voice_suffix or char
	self.psychVocalsFile = data.psychVocalsFile

	local atlasAdded = {}
	if data.animations and #data.animations > 0 then
		for _, an in pairs(data.animations) do
			local anim, name, indices, fps, loop, offset, atlas = unpack(an)

			if not self._animAtlas and atlas and atlas ~= "" and not atlasAdded[atlas] and
				paths.hasSheetAtlas(atlas) then
				self.frames:addCollection(paths.getAtlas(atlas))
				atlasAdded[atlas] = true
			end

			if indices ~= nil and #indices > 0 then
				if not self._animAtlas then
					self.anim:addByIndices(anim, name, indices, nil, fps, loop)
				else
					self.anim:addByIndices(anim, name, indices, fps, loop)
				end
			else
				if not self._animAtlas then
					self.anim:addByPrefix(anim, name, fps, loop)
				else
					local success = self.anim:addFromLibrary(anim, name, "", fps, loop)
					if not success then self.anim:add(anim, name, fps, loop) end
				end
			end
			if offset ~= nil then
				local anim = self.anim:get(anim)
				if anim then anim.offset:set(unpack(offset)) end
			end
		end
	end

	if type ~= "Psych" and self.isPlayer ~= self.flipX then
		self.__reverseDraw = true
		self.anim:rename("singLEFT", "singRIGHT")
		self.anim:rename("singLEFTmiss", "singRIGHTmiss")
		self.anim:rename("singLEFT-loop", "singRIGHT-loop")
		self.anim:rename("singLEFT-end", "singRIGHT-end")
		self.anim:rename("danceLeft", "danceRight")
	end

	local position, x, y = Point()
	if data.position then
		x, y = unpack(data.position)
		if self.__reverseDraw then
			x = x + self.width / (self.isPlayer and -4 or 4)
		end
		position:set(x, y)
	end

	self.cameraPosition = Point()
	if data.camera_points then
		x, y = data.camera_points[1], data.camera_points[2]
		self.cameraPosition:set(x, y)
	end

	self.dirAnim, self.danced, self.isDanced, self.waitingFinish = nil, false, false, false
	self.lastHit = math.negative_infinity

	self.holdTime = data.sing_duration or 8

	self.anim.onFinish:add(bind(self, self.__animFinished))

	if self.isPlayer then self.flipX = not self.flipX end

	self.danceSpeed = data.dance_beats
	if self.anim:has('danceLeft') and self.anim:has('danceRight') then
		if not self.danceSpeed then
			self.danceSpeed = 1
		end
		self.idleAnims = {'danceLeft', 'danceRight'}
	else
		if not self.danceSpeed then
			self.danceSpeed = 2
		end
		self.idleAnims = {'idle'}
	end
	self.idleIndex = 1

	self:setPosition(self.x + position.x, self.y + position.y)
	self.type = type
 self._sceneBasePosition={self.x-originX,self.y-originY}
 self._sceneBaseCameraPosition={self.cameraPosition.x,self.cameraPosition.y}

	self:dance()
	self.anim:finish()
end

function Character:__animFinished(name)
	if self.script then
		self.script:call("onAnimFinish", name)
	end

	if self.anim:has(name .. '-loop') then self.anim:play(name .. '-loop') end
	self.waitingFinish = false
	if self.script then
		self.script:call("postAnimFinish", name)
	end
end

function Character:update(dt)
	local animName = self.anim.curAnim and self.anim.curAnim.name or ""

	local cond, last, hold = PlayState.conductor, self.lastHit, self.holdTime
	local stepCrochet = cond and cond.stepCrotchet or 150
	local curTime = cond and cond.time or ((self._localTime or 0) * 1000)
	self._localTime = (self._localTime or 0) + dt

	local canDance = self.waitingFinish or (last ~= math.negative_infinity and last + stepCrochet * hold < curTime)
	if canDance and (self.dirAnim ~= nil and self.waitReleaseAfterSing) and controls then
		canDance = controls:down(PlayState.keysControls[self.dirAnim]) ~= true
	end
	if canDance and self.anim:has(animName .. "-end") and not animName:endsWith("-end") then
		self:playAnim(animName .. '-end', true, nil, true)
	end

	if canDance and not self.waitingFinish then
		self:dance()
		self.lastHit = math.negative_infinity
	end

	if self._animAtlas then
		self._animAtlas:update(dt)
	end
	Character.super.update(self, dt)
end

function Character:beat(b)
	if not self.waitingFinish and self.lastHit == math.negative_infinity and b % self.danceSpeed == 0 then
		self:dance()
	end
end

function Character:playAnim(anim, force, frame, waitFinish)
	if type(frame) == "boolean" and waitFinish == nil then
		waitFinish = frame
		frame = nil
	end
	local result = Script.Event_Continue
	if self.script then
		result = self.script:call("onPlayAnim", anim, force, frame, waitFinish) or result
	end
	if result == Script.Event_Cancel then return end

	self.anim:play(anim, force, frame)
	self.dirAnim = nil
	self.waitingFinish = waitFinish == true

	if self.script then
		self.script:call("postPlayAnim", anim, force, frame, waitFinish)
	end
end

function Character:getDropAnim(number)
	local drop, value = nil, -1
	for name, anim in pairs(self.anim:getList()) do
		local dnum = name:match("^drop(%d+)$")
		if dnum then
			local num = tonumber(dnum)
			if num and num <= number and num > value then
				drop, value = anim.name, num
			end
		end
	end
	return drop
end

function Character:sing(dir, type, force)
	local anim = "sing" .. Character.directions[dir + 1]:upper()
	if type then
		local altAnim = anim .. (type == "miss" and type or "-" .. type)
		if self.anim:has(altAnim) then anim = altAnim end
	end
	self:playAnim(anim, force ~= false)

	self.dirAnim = type == "miss" and nil or dir
	self.lastHit = PlayState.conductor and PlayState.conductor.time or ((self._localTime or 0) * 1000)
	if #self.idleAnims == 2 then
		self.idleIndex = (anim:startsWith("singLEFT") or anim == "singUP") and 2 or 1
	end
end

function Character:dance(force)
	local result = self.script and self.script:call("dance") or true
	if result == nil then result = true end
	if not result then return end

	local animToPlay = self.idleAnims[self.idleIndex]
	if animToPlay and self.psychIdleSuffix then
		animToPlay = animToPlay .. self.psychIdleSuffix
	end
	if animToPlay and self.anim:has(animToPlay) then
		self:playAnim(animToPlay, force)
		self.idleIndex = (self.idleIndex % #self.idleAnims) + 1
	end
end

function Character:hasAnim(name)
	return self.anim:has(name)
end

function Character:getMidpoint(...)
	if self._animAtlas then
		return self._animAtlas:getMidpoint(...)
	end
	return Character.super.getMidpoint(self, ...)
end

function Character:updateHitbox()
	if self._animAtlas then
		local at = self._animAtlas
		at:updateHitbox()
		self.offset:set(at.offset.x, at.offset.y)
		self.origin:set(at.origin.x, at.origin.y)

		local ox, oy = self._animAtlas:getBoundTopLeft()
		self.offset:set(self.offset.x + ox * (self.flipX and -1 or 1),
			self.offset.y + oy * (self.flipY and -1 or 1))
	else
		Character.super.updateHitbox(self)
	end
end

function Character:__preRender(willRender)
	if self._animAtlas and self:canDraw() then
		self._animAtlas:__preRender(willRender)
	end
end

function Character:getLocalBounds()
	if self._animAtlas then return self._animAtlas:getLocalBounds() end
	return Character.super.getLocalBounds(self)
end

function Character:canDraw()
	if self._animAtlas then return self.alpha > 0 and self.visible and self.exists end
	return Character.super.canDraw(self)
end

function Character:_canDraw()
	if self._animAtlas then return Object._canDraw(self) end
	return Character.super._canDraw(self)
end

function Character:__render(camera)
	if self._animAtlas then
		love.graphics.push("all")
		local x, y, rad, sx, sy, ox, oy, kx, ky = self:setupDrawLogic(camera)
		self._animAtlas:__draw(x, y, rad, sx, sy, ox, oy, kx, ky)
		love.graphics.pop()
	else
		Character.super.__render(self, camera)
	end
end

function Character:destroy()
	if self._animAtlas then
		self._animAtlas:destroy()
	end
	Character.super.destroy(self)
end

return Character
