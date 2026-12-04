# Addon library consumer

Copy this directory into your engine's mod content directory as `addon-consumer-mod`. Install `examples/library-addon` as the `library-addon` addon and enable it before selecting this mod.

The script checks its dependency and imports the scene through
`require('addon:library-addon/scene')`. Native callbacks add the HUD caption,
reveal the camera, animate the caption, display music position and remove the
caption on exit.
