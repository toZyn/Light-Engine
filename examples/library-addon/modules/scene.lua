local Scene = {timing = requireAddon('library-addon', 'timing')}

function Scene.caption(title, x, y)
 local label = Text(x, y, title, paths.getFont('vcr.ttf', 24), Color.fromString('E8793E'))
 label.scrollFactor:set(0, 0)
 if state.camHUD then label.cameras = {state.camHUD} end
 state:add(label)
 return label
end

function Scene.reveal(seconds)
 if state.camHUD then state.camHUD:fade(Color.BLACK, seconds or .3, true, nil, true) end
end

return Scene
