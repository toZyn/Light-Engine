local ready = checkAddonDependencies({{id = 'library-addon', module = 'scene'}})
if not ready then return end
local Scene = require('addon:library-addon/scene')
local label, slide

function postCreate()
 label = Scene.caption('Reusable addon modules', 40, 90)
 Scene.reveal(.3)
 slide = state.tween:tween(label, {x = 80}, .4)
end

function update()
 local music = game.sound.music
 if label and music then
  label.content = ('Song %.1fs'):format(Scene.timing.seconds(music.time * 1000))
 end
end

function beat(value)
 if label then label.alpha = value % 2 == 0 and 1 or .6 end
end

function leave()
 if not label then return end
 if slide then slide:cancel(); slide = nil end
 state:remove(label)
 label:destroy()
 label = nil
end
