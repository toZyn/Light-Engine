# Psych Engine 1.0.4 compatibility

Light Engine 0.7.0 includes compatibility improvements for Psych Engine 1.0.4 mods. Compatibility remains partial; this version does not claim to execute every Psych mod unchanged.

Install an extracted mod as a folder under `mods/` and select it in Light Engine.
Keep the original Psych folders, such as `data/`, `songs/`, `scripts/`, and
`custom_events/`. Compatibility activates automatically when the mod layout is detected.

## Included behavior

- Chart and song folders resolve with their original letter case. Custom
  difficulties can use Psych's display names, such as `Very Hard` for
  `song-very-hard.json`. Legacy negative-lane event rows are imported as
  events, and legacy numeric note types are decoded.
- Split vocals use the `vocals_file` suffix from each character or the Psych
  defaults `Voices-Player` and `Voices-Opponent`. A combined `Voices` track
  is the player fallback. Instrumental-only charts skip vocals.

- Lua keyboard/controller queries, strings, random helpers, file helpers and script enumeration.
- Constructor globals, PlayState score/miss/hit counters and stage base character coordinates.
- Rating thresholds, full-combo labels, rating overrides and scoring callback synchronization.
- Deprecated calls report through `luaDebugMode`/`luaDeprecatedWarnings`, and
  invalid calls warn and continue instead of aborting the script.
- Selected note/strum properties, texture changes, arrow skins, section callbacks, sprites, cameras, tweens and HScript bindings.
- The full 223-callback Lua surface registered by Psych 1.0.4, with alias-aware
  property reads and writes for sprites, characters, animation controllers and text.
  The expected list is not hand-written: `tools/check_psych_surface.py` extracts
  every `Lua_helper.add_callback` name from Psych's own `source/psychlua/*.hx`
  and `tests/engine/psych-runtime.lua` fails if one of them is undefined here.
- Note and camera tween families (`doTweenX/Y/Angle/Alpha/Zoom`,
  `noteTweenX/Y/Angle/Alpha/Direction`), `pauseSound`/`resumeSound` and
  `precacheImage`/`precacheSound`/`precacheMusic`.
- Note fields mods do arithmetic with (`speed`, `angle`, `offsetX/Y`, `column`,
  `scaleX/Y`, hits/misses) always answer a number, and never nil.
- A `sprite tag is not owned by this context` read resolves through the context
  that registered the tag, including other scripts of the same state, so a HUD
  object created by one file and updated by another keeps updating instead of
  freezing on screen.
- A camera the state does not own yet resolves to the game camera on both the
  HScript proxy and the reflection path, so `game.camHUD.height` stays numeric
  instead of nil.
- An unreadable `getProperty` path is named in the log once. The value is still
  nil, exactly like Psych; only the silence is gone. Reporting it every frame
  would bury every other message, since these reads usually live in `onUpdate`.
- Psych HUD contract: `timeBar`/`timeTxt`/`timeBarBG` map to a native time bar, and `scoreTxt`/`botplayTxt` map to native PlayState text (or a Psych stand-in when a state has none) so `updateScoreText` and `setProperty("scoreTxt.text", …)` work.
- Missing menu asset recovery. Recovery beyond Psych behavior is identified by `[Light extension]` in the log.

API availability depends on the detected layout and script initialization. The
223-name inventory measures availability. Behavioral parity is checked
separately for each tested operation.

## Validation

The implementation was checked with 36 native LÖVE 11.5 suites, 106 constructor-global comparisons, 48 rating cases, 67 utility cases, 58 input cases, 13 file cases and nine native-field checks, plus a Bool assertion. Synthetic fixtures are stored under tests/; third-party reference excerpts retain their licenses and attribution.

The 0.7.0 API surface was additionally exercised through a Lua harness that boots the engine with LÖVE stubs using LuaJIT standard library semantics: every registered callback was checked for presence, and scripted scenarios covered reflection, instances, groups, tweens, timers, text, HUD, save data and note-skin selection.

These checks execute isolated Psych Haxe source and a C++ zeroed-allocation probe. They do not run a complete compiled Psych executable. The native LÖVE suite also plays a synthetic mod with separate audio tracks and verifies note and custom event callbacks. Third-party mods, physical Android touch, external storage behavior and Mali-G57 rendering remain unverified.

## GameBanana playback checks

- [Chaos Nightmare](https://gamebanana.com/mods/359046), archive 751350.
  “Phantasm” on Normal started from the “Inner Demons” week in both the official
  Psych 1.0.4 Linux build and Light Engine. The stage script hid the opponent’s
  receptors in both engines. Sampled camera coordinates agreed at several song
  timestamps and differed at others. The runs used botplay and different
  playback rates, so they do not establish frame-by-frame camera parity.
- [Final Trouble](https://gamebanana.com/mods/443363), archive 981692.
  Encore is a Freeplay track. The mod explicitly hides its week from Story Mode.
  The five original fragment shaders compiled and rendered in a LÖVE probe.
  Running the original VCR script at steps 547 and 799 applied and cleared both
  camera filters. The original VCR, lights, uh and Bloom callbacks were also
  checked directly at the steps that install their effects, with a resize and
  script cleanup. The song’s final timer callback was checked separately against
  the native health bar and icons. The full Encore chart also returned to Freeplay
  with zero callback errors in a 6× botplay run. The stock mod archive remained
  unchanged.

  Scripts can inspect the remaining pending notes during playback, move notes
  between sides, retime them, change their duration, or remove them. Queue
  edits belong to the current play session and preserve the cached chart.
  Active hold durations can also be changed. Individual Psych sustain segments
  still lack separate objects in Light Engine. Some assets referenced by this
  third-party release are absent from the downloaded archive.

During Psych playback, a late frame dispatches up to 16 crossed step callbacks.
Explicit seeks and larger jumps dispatch only the destination. This keeps short
frame stalls from skipping exact-step triggers without replaying a song section
after a seek.

The engine suite checks shader attachment and removal, script globals that
collide with engine fields, script-local standard libraries, and week unlock
prerequisites. For a third-party run, check the script failure log and compare
observable state around the feature under test. A song that keeps playing can
still have a missing effect or a repeatedly failing callback.

## Structural notes

Several defects fixed in this release were engine bugs rather than mod bugs, and
are recorded here so they are not reintroduced:

- `Note:setSkin` cleared `direction` for the duration of a reload and restored it
  afterwards. A note whose direction was already nil, or a reload that raised,
  kept nil forever: the arrow was rebuilt in the wrong lane (the visually skewed
  arrows) and the notefield update then died on `note.direction + 1`.
- The camera proxy answered nil for a HUD camera that a state did not own yet, so
  mods sizing sprites from `game.camHUD.height` failed with arithmetic-on-nil.
- `bpm` was read straight from the chart even though a conductor fallback had
  already been computed one line above.

## Remaining differences

- Complete HaxeFlixel/OpenFL class and reflection coverage, group layering and script lifecycle parity are not established. The Psych HUD is limited to the time bar, score text and botplay text; other Psych HUD objects are not recreated.
- Some argument coercion, custom difficulty metadata, translations and callback-stop variants remain unverified.
- Video playback on this runtime requires supported native video assets; MP4 compatibility is not complete.
- Random stream ownership, controller mapping, path resolution and spatial queries can differ from Psych.
- loadScript, resizeWindow and ending are not standard Psych 1.0.4 functions and have not been added as compatibility APIs.

Use diagnostics to identify unsupported APIs and retain the engine version when reporting behavior differences.
