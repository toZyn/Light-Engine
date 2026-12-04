# Changelog

All notable changes to Light Engine will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Enabled addons can identify mod formats in the Mods menu through a detector module.

### Removed

- Removed the legacy external-engine scripting bridge and its gameplay compatibility option.

## [0.8.0] - 2026-11-24

### Fixed

- A Psych callback that answers `nil` no longer reports `-1` as its result.
  `Convert.fromLua(lua, -1)` is how Psych retrieves a return value, and it was
  being handed the index instead of reading the stack, so every nil-returning
  callback looked like it returned a number.
- A failed Psych shim load is no longer remembered for the rest of the process.
  The shim needs engine globals that do not exist before a song starts, so
  latching the first failure made the binding unreachable for the whole session.
  The reload is attempted once, guarded by a flag: asking again on every retry
  recursed until the loader ran out of stack.
- The compiled Psych layer sees the four modules it talks to. `Lua_helper`,
  `Lua`, `LuaL` and `Convert` now exist for it, so its callbacks register against
  the engine instead of nowhere; loading it with a plain `load()` had left it
  looking in the real globals, where `LuaL` is absent and Psych's constructor
  died on its first line.
- Arrow sprites no longer render in the wrong lane and the notefield update no
  longer dies with `attempt to perform arithmetic on field 'direction' (a nil
  value)`. `Note:setSkin` cleared `direction` for the length of a skin reload and
  restored it afterwards, so a note whose direction was already gone, or a reload
  that raised part way, kept nil for good. `Receptor:setSkin` carried the same
  defect, which is why the strum line looked skewed too. Both are engine defects,
  not mod defects.
- Mods that read note fields in a callback no longer hit arithmetic-on-nil.
  `speed`, `angle`, `offsetX/Y`, `column`, `scaleX/Y`, `hits` and `misses` answer
  the Psych default instead of nil.
- Sprites are resolved across the scripts of one state. A tag created by one file
  and updated by another (the usual `callScript` pattern) used to fail with
  `sprite tag is not owned by this context` once per frame, which froze the object
  on screen while the log filled with warnings.
- `bpm` falls back to the conductor value instead of nil, and `scrollSpeed`
  defaults to 1, so `onStepHit` handlers doing arithmetic survive a chart without
  an explicit bpm.
- `game.camHUD`/`game.camOther` no longer answer nil in a state that does not own a
  HUD camera yet; reads fall back to the game camera, on both the HScript proxy and
  the reflection path.
- `getProperty` names an unreadable path in the log once instead of answering nil
  in silence. The value still comes back nil, exactly like Psych; reporting it
  every frame would bury every other message.

- Psych Engine scripts can extend the standard library again. Writes to `math`,
  `table`, `string` and `os` were rejected with "table new indexing not allowed",
  which aborted `onCreate` for any mod that defines a `math.clamp`, `table.new` or
  `os.clock` shim. Writes now reach the real library; primitives the engine itself
  depends on (`math.random`, `table.insert`, `string.format`, …) stay reserved.
- `getfenv` and `setfenv` work from scripts. LÖVE builds LuaJIT with
  `LUAJIT_ENABLE_LUA52COMPAT`, so these 5.1 globals are absent, and they were also
  in the blocklist — `setfenv(1, module)` answered with a denial function. The
  sandbox now provides real implementations; a script cannot escape the sandbox
  because it supplies whatever table it swaps in.
- A callback that throws no longer stays disabled for the rest of the song. The
  first failure is reported and the callback keeps being dispatched, matching
  Psych Engine. Previously one bad frame left the stage with no camera work, no
  events and no cleanup. Repeated failures are rate limited instead of flooding
  the diagnostics store.
- Psych fragment and vertex shaders are translated before validation. Mods ship
  standalone `void main()` programs that write `gl_FragColor`; LÖVE needs
  `effect`/`position`, so every one of them failed on Android with
  `bad argument #2 to 'validateShader' (missing 'position' or 'effect' function?)`.
  Duplicate prelude macros (`#define texture texture2D`) are now dropped, which
  fixes `'#define' : Macro redefined; different substitutions: texture`. The
  moved body receives `Image bitmap`, so shaders sampling the OpenFL name no
  longer fail with `'bitmap' : undeclared identifier`. Both translators — the
  shared one and the copy used by `initLuaShader` — are kept in step.
- A shader that fails to compile no longer aborts the callback that created it.
  `createRuntimeShader` returned `nil`, so the following `setFloat` threw inside
  the HScript interpreter, which swallows interpreter errors: `onCreate` looked
  successful while every later statement was skipped. This is the
  "mod loads but does nothing" failure. Uniform writes and filters now degrade
  to a warning instead.
- `runHaxeCode`/`runHaxeFunction` still raise on a blocked import or an exhausted
  execution budget. They double as the HScript sandbox API — mods detect that
  with `not pcall(...)` — so they are the only compatibility calls that are not
  downgraded to warnings.
- Shaders referenced by full mod path (`external/mods/<mod>/shaders/x.frag`) are
  read as files instead of being compiled as GLSL source.
- `engineCompatibility` is enabled by default, so a mod folder that ships
  `data/<song>/<song>.json` loads instead of reporting "chart file not found".
- Psych note and receptor proxies accept writes they cannot model instead of
  raising. `setPropertyFromGroup(..., "mustPress", …)` killed `onSpawnNote` and
  `onUpdatePost`; unknown fields are remembered on the note and modelled fields
  still write through.
- `setPropertyFromGroup` treats an out-of-range index as a no-op, as Psych does.
- `setObjectOrder` clamps its index instead of failing when the object has not
  been added yet.
- `addHaxeLibrary` warns and returns `false` for a class Light Engine does not
  provide instead of aborting `onCreate`.
- Unknown `game` fields are kept locally instead of raising
  "Unsupported Psych PlayState field".
- A group member without `canDraw` is skipped during drawing instead of aborting
  the whole draw pass with `attempt to call method 'canDraw' (a nil value)`.
- Compatibility entry points downgrade errors to a warning and return a neutral
  value. Previously only errors carrying the `[Lua compatibility]` prefix were
  absorbed, so any raw `assert` inside the Psych layer still killed the callback.

### Added

- Light Engine can run Psych Engine 1.0.4's own Lua layer instead of a port of
  it. Psych's `source/psychlua/*.hx` is compiled to Lua by
  `tools/build_psych_lua.py` and shipped as
  `funkin/backend/scripts/psych/shim.lua`; the job regenerates and commits it, so
  the file cannot drift from the sources it is built from. All 222 callbacks
  Psych registers are carried, and 230 including its local ones.
- `funkin/backend/scripts/psych/bindings.lua` supplies the Lua API that compiled
  layer expects. There is no second Lua state to marshal into — the engine's Haxe
  values are already Lua values — so `Convert` is the identity and a callback
  registry stands in for the C stack. What survives is the part that matters:
  Psych's own argument handling, coercion and callback ordering.
- `tools/check_psych_shim.py` runs the compiled shim in CI: it loads through the
  engine's loader, registers the helper surface and checks one callback per
  helper class by name. Compiling proved the source was expressible in Lua;
  this proves the result executes.
- `tests/engine/psych-bindings.lua` covers the bridge itself — return values,
  `nil` answers, an unregistered name, a callback that raises, and two script
  states not seeing each other's functions.
- The remaining Psych 1.0.4 Lua functions: `doTweenX/Y/Angle/Alpha/Zoom`,
  `noteTweenX/Y/Angle/Alpha/Direction`, `pauseSound`, `resumeSound` and
  `precacheImage`/`precacheSound`/`precacheMusic`.
- `tools/check_psych_surface.py` regenerates the expected function list from
  Psych's own `source/psychlua/*.hx`, and `tests/engine/psych-runtime.lua` fails
  when one of those names is undefined. The list ships as
  `tests/engine/psych-api-surface.lua` (223 entries).

## [0.7.0] - 2026-11-22

Full Psych Engine 1.0.4 Lua API surface coverage for detected mods, plus the HUD
objects that Psych scripts read and write directly.

### Added
- Cover all 223 Lua callbacks that Psych Engine 1.0.4 registers, including
  reflection, instance, group, tween, text, shader, substate and cutscene APIs.
- Map `scoreTxt` and `botplayTxt` to the native PlayState text objects, with a
  Psych stand-in built for states that have no score text of their own.
- Implement `updateScoreText` with the Psych score/rating format, including the
  instakill variant.
- Add Psych property aliases for sprites, characters, animation controllers and
  text objects (`curCharacter`, `frameWidth`, `curAnimName`, `text`,
  `borderSize`, `fieldWidth` and related fields).
- Add `Reflection.trace` and `Compat:psychWarn` so deprecated Psych calls report
  through `luaDebugMode` and `luaDeprecatedWarnings` instead of failing.

### Changed
- Psych-only scripts now warn and continue when a call is invalid, matching
  Psych's `luaTrace` behavior, instead of aborting the script.
- `getPropertyFromClass`/`setPropertyFromClass` resolve arbitrary
  `PlayState.SONG` fields and return the written value instead of erroring on
  unknown classes.
- Note skin suffixes from client preferences are applied when notes and strums
  are created.

### Fixed
- Stop calling Lua 5.2+ standard library functions (`table.pack`,
  `table.unpack`) on the LuaJIT runtime. The engine's `table` metatable returns a
  fallback function for any missing key, so these calls silently produced a
  function or a boolean instead of failing; `cameraFlash` and `cameraFade`
  returned `true` instead of their real result and multi-value returns were
  truncated.
- Stop `Reflection.get`/`Reflection.set` from bypassing the alias table, which
  left aliased fields returning `nil`.
- Resolve deprecated Psych sprite helpers and `objectsOverlap`/`getPixelColor`
  against state members as well as script variables.
- Restore `luaSpriteExists`, `getTextFont` and `getTextSize` results for objects
  created through the Psych constructors.
- Guard `startCountdown` when a state does not implement it.
- Reproduce Psych's callback retry behavior so a failed Psych callback is not
  permanently disabled after its first error.

### Compatibility
- Psych Engine 1.0.4 compatibility remains partial; HUD coverage is limited to
  the time bar, score text and botplay text.
- The compiled Psych layer is opt-in (`Psych.setRuntimeEnabled(true)`). The
  engine's interpreter still runs Psych `.lua` mods by default, because routing
  every mod through the newer path before it is proven would regress the ones
  that work today. Callbacks registered from `FunkinLua.new()` need a live song,
  so the song-time half of the binding is reachable but not yet exercised end to
  end — that is the next step for this path.
- Validation used a Lua harness with LÖVE stubs, configured with LuaJIT
  standard library semantics (`table.pack`/`table.unpack` and `math.type`
  removed, matching the runtime), plus the existing native suites. A new
  `luajit-stdlib` suite fails the build if a 5.2+ standard library call is
  reintroduced.
  A full compiled Psych differential run and physical Android/Mali-G57
  validation remain pending.

## [0.6.0] - 2026-11-22

### Added
- Extend Psych Lua input, utility, file, gameplay counter and rating APIs.
- Initialize Psych script globals and stage base coordinates before script execution.
- Support note texture overrides, chart arrow skins and section timing callbacks.
- Add directional navigation and confirmation controls to the Android pause menu.
- Add synthetic regression fixtures and Haxe source-reference tests.

### Changed
- Draw sustain bodies with clipped mesh strips to reduce rendering submissions.
- Apply Psych rating thresholds, full-combo labels, miss penalties and combo resets.
- Publish scoring and rating globals in the corresponding callback sequence.

### Fixed
- Preserve independent touch identifiers and gamepad input edges.
- Resolve mixed-case song directories and accept anonymous and numeric tween tags.
- Recover empty title introductions and missing or incomplete menu-character data.
- Read Psych menu-character image fields alongside native sprite fields.
- Log menu-data recovery that extends Psych behavior with a deduplicated message.
- Handle Psych callback cancellation constants in native event dispatch.

### Compatibility
- Psych Engine 1.0.4 compatibility remains partial; some APIs and behavior differ.
- Reference tests use isolated Haxe source and a C++ allocation probe. A full compiled
  Psych differential run and physical Android/Mali-G57 validation remain pending.

## [0.5.0] - 2026-11-21

### Added
- Added opt-in Psych Engine mod detection under `mods/`, including support for
  selected Lua and HScript APIs, custom events and substates, camera filters,
  dialogue, and OGV cutscenes.
- Added compatibility for legacy Psych stage JSON and alternate idle animations.
  Verified both songs in the original Deathmatch mod with automated gameplay.

### Fixed
- Fixed mobile pause-menu selection and kept menu controls available when
  gameplay hitboxes are disabled.
- Improved dense-note rendering and preserved closely spaced notes during
  gameplay.
- Handled missing file-size metadata during Story Mode difficulty discovery.

### Changed
- Updated Zyn's X handle in the credits to `@itsZyn_lol`.

### Compatibility
- Psych Engine compatibility covers the APIs documented in the
  [modding guide](docs/modding-compatibility.md). MP4 playback, individual
  sustain-segment manipulation, and unimplemented HaxeFlixel or OpenFL APIs
  remain outside the supported surface.

Android version code: 220.

## [0.4.2] - 2026-11-15

### Added
- Fade loading artwork in and reveal the prepared gameplay scene with a short
  exit fade. Keep gameplay timing paused until the final fade frame is presented.
  Queue early song-start requests so audio cannot run behind loading artwork.
- Prepare note and sustain meshes, textures, animation prefixes and RGB shaders
  for each lane during incremental scene loading, without spawning chart notes
  or invoking gameplay callbacks.

### Fixed
- Compact departing rendered notes and lane members in stable linear passes
  instead of shifting lane arrays once per departing note. Preserve receptors,
  chart records, note identities and remaining member order.
- Reuse prepared RGB palette conversions across note instances while observing
  live color edits and shader cache resets.

No note-count/render quota or automatic effect reduction is introduced.

Android version code: 219.

## [0.4.1] - 2026-11-15

### Fixed
- Place Story Mode's difficulty selector below the week backdrop so automatic
  and declared difficulties remain visible.
- Space pause-menu difficulty rows using their actual text height, scroll long
  mobile lists and restore navigation after opening a submenu.
- Show the loading screen before reading charts from Freeplay, Story Mode,
  campaign progression or pause-menu difficulty changes.
- Yield large JSON decoding, chart normalization, sorting and note-script scans
  to loading frames. Release the decoder's completed document references and
  consume parser-owned raw notes without cloning the entire source chart.
- Derive gameplay note spawning from visible lane bounds and the hit window
  instead of increasing the spawn horizon with scroll speed. Preserve slow,
  reverse and stationary notes without imposing a note cap.
- Remove hit notes with constant-time tombstones and compact surviving notes in
  stable batches instead of repeatedly shifting large active-note arrays.
- Read difficulty metadata without allocating every chart note during menu scans.

### Removed
- Per-song automatic benchmark capture, its display option and gameplay hooks.
  Explicit developer benchmark commands remain available.

### Added
- Native regression tests for loading before ingestion, decoder ownership,
  cooperative parsing/sorting, menu layout and dense rendered gameplay.
- Updated performance measurements and remaining limits in `docs/performance.md`.

Android version code: 218.

## [0.4.0] - 2026-11-15

### Changed
- Indexed chart-editor viewport queries by time and sustain end, skipping offscreen
  blocks without dropping long holds that begin before the visible range.
- Binary searches now locate gameplay seek positions, editor note/event selection
  and playback hitsounds instead of walking the entire chart.
- Already sorted gameplay charts avoid a redundant full sort. Unsorted charts
  retain the existing sorting fallback.
- Consumed gameplay notes are compacted in one stable pass, preserving note order
  and lane cleanup without repeatedly shifting the active-note array.
- Chart, character and stage/cutscene editors share readable UI fonts, neutral
  panels and consistent input, button, tab and navigation colors. The editor menu
  uses aligned text rows and an explicit selection background.
- Gameplay artwork, audio, shaders, note appearance and user preferences are unchanged.

### Added
- Native regression/benchmark fixture with two million chart records, crossing
  sustains, duplicate times, seek positions and editor undo/redo invalidation.
- Reproduction instructions and performance limits in `docs/performance.md`.

Android version code: 217.

## [0.3.4] - 2026-11-15

### Fixed
- Keep cached images, fonts and atlas frames alive while a current/incoming state
  or a global render group still uses them. The cache no longer releases a
  drawable's texture during state entry or scene pruning.
- Release those resources after the last render owner is removed. Sprite bounds
  and rendering behavior are unchanged, including Freeplay atlas text.
- Added regressions reproducing the exact released-object error before the fix.

## [0.3.3] - 2026-11-15

### Fixed
- Reverted the 0.3.2 Sprite/ActorSprite texture guards. Textureless atlas text
  once again uses its actual bounds instead of zero-sized fallback dimensions,
  restoring Freeplay title bounds and visibility.
- Namespaced addon images, fonts and audio now register scene usage on cache
  hits and new loads, preventing premature resource release during song retries.
- Addon activation and priority changes are saved immediately instead of relying
  on a quit callback that Android may never deliver.
- Leaving the addon menu applies changed global addon scripts even when the
  selected mod has not changed.

Android version code: 215.

## [0.3.2] - 2026-11-14

### Fixed
- Prevented `Cannot use object after it has been released` in sprite bounds and
  nested group rendering. Released textures now return zero fallback dimensions
  and are skipped before drawing, including animation frame textures and sprites
  whose textures are released after entering the camera queue.
- Applied the same texture lifetime check to ActorSprite rendering.

Android version code: 214.

## [0.3.1] - 2026-11-14

### Fixed
- Removed forced preference reapplication after mod `postCreate`. User settings
  remain the default, and explicit mod layout requirements retain their effect
  without changing saved user preferences.
- Restored middlescroll-only receptor spacing. Saved mobile split widths no longer
  push player receptors outside the viewport when middlescroll is disabled.
- Retained the loading view until the actual state switch, including pause and
  Game Over retries, and removed the second transition over scene preparation.
- Isolated loading in its own topmost camera; preparation advances after a drawn
  frame and readiness is presented before revealing gameplay. Loading handoffs
  use incremental garbage collection instead of forced full collections.

### Changed
- Updated Zyn's credits description and YouTube handle to `@Chatger`.

Android version code: 213.

## [0.3.0] - 2026-11-14

### Added
- Cooperative scene preparation across frames, including stage props, characters,
  note fields, interface and resource retirement. Progress covers construction as
  well as worker decoding; completion is no longer inferred from the file queue alone.
- Native optional `songs/<song>/scene.json` manifests for assets, shaders and
  replacement characters; chart character-change events are discovered automatically.
- Prepared replacement visuals with activation-time scripts and reusable instances;
  repeated swaps restore their base position and camera offsets.
- Shader validation/compilation before scene construction, independent prepared
  instances, per-scene failure caching and device/compiler diagnostics.
- Supplied FunkinLoading artwork, runner animations and fonts adapted to the
  native loading view. No fixed-time or user-skippable fake completion.
- Scene manifest editor, resource validator, minimal native example, performance
  capture option and reproducible benchmark/comparison tools. See
  [scene preparation documentation](docs/preparacion-de-escenas.md).

### Fixed
- Restart/retry/F5 loading waits for actual preparation rather than a temporarily
  empty async queue. Direct editor entry remains supported.
- Old unused cache entries retire after scene teardown; retained atlas texture and
  shared-frame dependencies are protected.
- Player preferences are reapplied after mod creation; spacing also works outside
  middle scroll. New notefields inherit downscroll, Shader respects the effects
  preference, and direct camera flashes respect the flashing-lights preference.
- Partial entry ignores gameplay input and guards resize/focus handling.
- Terminal shutdown joins cancelled/retired asset workers before native modules
  close; ordinary scene cancellation stays nonblocking.

### Verification
- Native regression suites and tools cover incremental entry, cancellation/error
  handling, shader isolation, preferences, character reuse and shared atlas frames.
- Benchmark smoke checks use Linux/offscreen; no physical Android performance
  improvement is claimed. Arbitrary scripts and individual driver calls remain
  indivisible and can still produce a long frame.

Android version code: 212.

## [0.2.9] - 2026-11-13

### Fixed
- Changing pause music now schedules instance timers through `Timer.wait`, avoiding
  the numeric-self crash in `Timer:start`. Repeated changes cancel the previous
  timer; delayed callbacks still respect a closed pause menu.

### Optimized
- Freeplay reuses decoded atlas-font descriptors and sorted animation-prefix
  indexes. Individual font settings and animation frame lists remain independent;
  cache reloads and atlas additions invalidate the corresponding indexes.
- Freeplay resets parser caches without forcing an extra full garbage collection,
  and no longer repeats its initial difficulty-selection work.
- Script dispatch avoids an unnecessary protected `type` call and skips failed
  callback lookups when that callback is absent. Every script still runs with its
  original order, dynamic callbacks, cancellation and protected error handling.
- Asset queues advance a cursor instead of shifting the remaining queue for each
  dispatch. Repeated entries in preload batches schedule once; concurrent atlas
  requests reuse the first parsed result. No resource quality or source bytes change.
- Loading switches to the prepared state immediately after existing completion
  checks, removing the additional fixed 56 ms delay.

Android version code: 211.

## [0.2.8] - 2026-11-13

### Optimized
- Story Mode resolves difficulties only for the selected week instead of decoding
  every week's charts on entry. Compact file-index summaries avoid repeat JSON
  decoding and retain no note arrays. Content reload and file metadata changes
  invalidate the cache.
- Cached difficulty image/font resolution and removed redundant initial selection
  calls. FNFont, automatic colors, custom names and mod overrides are preserved.
- Turn timelines merge sorted chart notes directly, allocating only the merged
  intervals. Unsorted charts remain supported without modifying the source notes.
- Rolling IPS/NPS use queue cursors with bounded occasional compaction instead of
  copying queues and creating temporary tables every frame.
- Full details refresh at 10 Hz even during dense patterns. Score, misses and
  accuracy remain immediate; unchanged content skips repeat layout measurements.

### Fixed
- Full information now uses a compact background panel beside the health bar:
  above it for upscroll, below it for downscroll. The existing overlay camera
  prevents notes/receptors from covering the information without adding a camera.
  Gameplay-only recording continues to exclude the panel.

Android version code: 210.

## [0.2.7] - 2026-11-13

### Added
- **Automatic Story Mode difficulties**: discover split charts and difficulty keys
  in multi-difficulty charts, including custom names. Only difficulties playable
  across the entire week are offered; weeks with no shared chart show Unavailable.
- **Generated difficulty labels** using the supplied FNFont (`difficulty.ttf`)
  when no difficulty image exists. Labels fit the selector, receive stable colors,
  and support per-week font/color overrides and `autoDifficultyColor: false`.
  Existing difficulty images keep their own appearance.
- **Gameplay information** in Options -> Gameplay: **Simple** shows only score;
  **Informative** shows score, misses and judgement-weighted accuracy; **Full** also
  shows hits, judgement counts, combo/max combo, inputs and notes per second with
  peaks, health, playback speed, botplay usage and timing-error statistics.
- **Full HUD turn countdowns** derived from note times and sustain durations:
  Player turn, Opponent turn, Both playing, breaks and no remaining notes.
  Countdown seconds account for playback speed and queries support seeking.

### Fixed
- Native HTTPS loading now calls the library initializer and validates the
  returned request API. Optional credit avatars use a static placeholder without
  queuing failed downloads when HTTPS is unavailable, preventing repeated module
  errors and endless loading indicators on unsupported devices.
- Failed avatar callbacks now retain the original URL so the selected credit card
  finishes loading immediately instead of waiting for its timeout.

Android version code: 209.

## [0.2.6] - 2026-11-13

### Cambiado
- Los botones virtuales usan las nuevas texturas de `androidcontrols.7z`, con su
  atlas actualizado y variantes de reposo y presionado.

### Corregido
- Las hitboxes de las cuatro columnas de juego ya no muestran la textura de los
  botones: conservan las zonas táctiles completas y su respuesta visual original.

Android version code: 208.

## [0.2.5] - 2026-11-07

### Corregido
- **Caídas de FPS en canciones con muchas flechas** (`funkin/gameplay/notefield.lua`):
  las notas ya consumidas o perdidas (`tooLate`, sostenidos completados) se mantenían
  para siempre en `activeNotes`, por lo que los escaneos por fotograma de
  `getNotes`/`__prepareLane` crecían sin límite. Ahora se recortan en `Notefield:update`
  cuando ya salieron del área de dibujo, manteniendo la lista activa pequeña durante
  toda la canción.
- **Botón para salir de Créditos** (`funkin/states/credits.lua`): el estado solo tenía
  flechas arriba/abajo en móvil y ninguna entrada táctil para volver. Ahora usa
  `util.createButtons("udb")`, que añade el botón "escape"/back junto a las flechas.
- **Bug de las fotos (iconos de créditos)** (`funkin/ui/credits/usercard.lua`,
  `funkin/ui/credits/userlist.lua`):
  - El sufijo `?size=100` rompía URLs que ya traían query string (`?v=4`); ahora se
    usa `&` cuando corresponde.
  - Una descarga fallida o cancelada dejaba el spinner girando indefinidamente; los
    iconos ahora dejan de girar tras un tiempo de espera y `__reloadIcon` tolera
    imágenes nulas.
- **Addons automáticos eliminados del release**: ya no se generan ni adjuntan
  `Light-Engine-screen-overlay-addon.zip` ni `Light-Engine-screen-overlay-android.apk`
  (`.github/workflows/release.yml`, `.github/workflows/engine-checks.yml`).

### Añadido
- **Textura para los botones virtuales** (`assets/images/ui/virtual-input.png` y `.txt`,
  `loxel/virtualpad.lua`): los botones táctiles (flechas, A/B/C) usan ahora el sprite
  sheet `virtual-input`, con variante de reposo y presionado, escalado suave y un
  fallback al rectángulo original si la textura no está disponible.

## [0.2.4] - 2026-10-30

### Corregido
- **Sincronización A/V exacta, retención de frames caídos, audio de videos `.ogv` y limitador `< 0 dBFS` en el grabador `.mp4`**
  (`funkin/backend/recorder.lua`, `funkin/backend/recorder_thread.lua`,
  `funkin/backend/recorder_encoder_thread.lua`, `funkin/backend/mp4_muxer.lua`,
  `funkin/backend/video.lua`, `android/jni/lightrecorder.c`, `loxel/sound.lua`):
  - Unificado el reloj maestro de captura (`sessionClock` con deltas acumulados de
    `love.update(dt)`) para video y audio tanto en Desktop (`mp4v` + `alac`) como en
    Android (`AMediaCodec` H.264/AAC + `AMediaMuxer`), eliminando el desfase inicial de
    `-46 ms` a `-63 ms` y la deriva de voces de hasta `+315 ms` al fallar notas (≤ `1 ms`
    de offset en inicio, mitad y final incluso en canciones >3 min).
  - Mantenidos en el snapshot de audio los stems temporalmente silenciados (`volume == 0`
    tras fallar notas en `PlayState`) para que sus cursores de decodificación avancen en
    bloqueo de fase sin requerir re-seeks bruscos al recuperar volumen.
  - Corregido el manejo de caídas de FPS (`frame drops`): al omitirse `N` intervalos de
    captura, el muxer ahora duplica el **frame anterior** durante los intervalos omitidos
    (y en Android presenta el `last_frame_rgba` con sus `pts_us` explícitos) en lugar de
    adelantar el frame siguiente `N` ticks antes que el audio.
  - Capturado el audio Vorbis embebido en cutscenes `.ogv` (`Video._active` + decodificación
    streaming), preservada la frecuencia nativa de `44.1 kHz` o `48 kHz` sin remuestreo
    innecesario, y añadido limitador suave de headroom (`-1.0 dBFS` techo, rodilla suave
    desde `-3.0 dBFS`) eliminando el recorte digital (`0.00 dBFS` hard clip) al sumar
    instrumental + voces + SFX.
  - Corregida la velocidad/pitch de audio grabado (`playback`), eliminados los pantallas
    negras en `pixelPerfect` (`6x` composite) y forzada escala nativa `1.0x` por defecto
    con exclusión total de UI en modo `Gameplay only (No UI)`.
- **Restauración de niveles base, Week 6 (`thorns`), hitboxes táctiles, audio y editores (PR #12 / PR #13)**:
  - Restaurados los niveles y personajes base (`REG-LEVELS`) exactamente a la referencia
    estable `v0.2.2`, eliminado el bloqueo en `thorns` (`CRIT-THORNS`), corregida la
    proyección mundo/pantalla de `DialogueBox` y controles táctiles/mouse (`B4`), aislado el
    guardado de editores en `saves/ > mods/ > assets/` (`B5`), unificada la pausa en teclado,
    gamepad y botón táctil (`B6`), y endurecida la salida limpia en Android (`GameActivity`
    re-entry) y el manejo de errores visibles en `TimerManager`.
- **Crashes de audio, calibración, Game Over, Pausa, Notefield y Story Mode (Fase 2)**:
  - `SoundManager.load/play/loadMusic/playMusic` ahora maneja activos `nil` de forma segura
    sin lanzar `attempt to index a nil value`, y `CalibrationState` carga la pista real
    `chartEditorLoop` con volumen normalizado (`musicVolume / 100`).
  - Añadido alias `music/gameOverend-pixel.ogg -> music/gameOverEnd-pixel.ogg` para evitar
    el crash al reintentar en Week 6 (`senpai`, `roses`, `thorns`) en sistemas sensibles a
    mayúsculas (Linux y Android), precargado `AnimateAtlas` en `PlayState:tryGameOver()` sin
    falsos avisos `image not found`, evitado el softlock si falta el JSON de muerte, y añadido
    fallback automático a `bf-dead` en `Character` cuando el sprite de un personaje `-dead`
    no existe en disco (como `bf-holding-gf-dead`).
  - Protegido `PauseSubstate` cuando `pauseMusic` es `"none"` o apunta a una pista ausente
    (con fallback a `railways`), protegido el acceso a `PlayState.SONG` y cancelados los
    temporizadores de transición de música al cerrar el menú de pausa.
  - Protegidos `Notefield:getNotes/seekTo/update/__render` tras `Notefield:destroy()` y
    `ScriptsHandler` tras `ScriptsHandler:close()`.
  - Reiniciado `PlayState.storyScore = 0` al iniciar o completar una semana en `Story Mode`
    para evitar que la puntuación de semanas previas se acumule en semanas posteriores.
  - Generado icono de carga procedural `54x54` de respaldo en `CreditsState` (`UserList`),
    eliminando los 13 avisos `image not found: menus/credits/icons/loading` y corrigiendo el
    colapso de altura de tarjetas cuando no hay conexión HTTPS.
  - Migradas las llamadas obsoletas de Loxel (`setScrollFactor`, `addAnim*`, `play`, `finish`)
    en menús, opciones, cutscenes y clases auxiliares (`backgroundgirls`, `tankmengroup`), y
    corregido el orden de argumentos de `animation:addByIndices` en `Stage`.

### Cambiado
- **Perfil de grabación por defecto (`recordingProfileVersion = 4`)**: resolución nativa
  `1.0x`, `60 FPS`, calidad `high` y captura de audio activada por defecto; la pestaña de
  opciones de grabación permanece íntegramente en inglés y solo aparece cuando
  `Screen Recording` está habilitado.

### Añadido
- **Nuevas suites y casos de regresión en `tests/engine/recorder-and-fixes.lua`**:
  cobertura automatizada para ALAC estéreo nativo a `48 kHz`, retención del frame previo ante
  caídas de FPS, avance de cursores en stems silenciados, limitador `< 0 dBFS`, seguimiento de
  `Video._active`, `SoundManager` ante activos `nil`, `CalibrationState`, alias de Game Over
  pixel, fallback de `bf-holding-gf-dead`, `PauseSubstate`, `Notefield:destroy()`,
  `ScriptsHandler:close()`, `PlayState.storyScore` y `CreditsState`.

### Conocido
- Los scripts base de escenarios en `assets/data/stages/*.lua` mantienen llamadas heredadas a
  helpers deprecados de Loxel (`setScrollFactor`, `addAnimByPrefix`, `play`, `finish`) que
  emiten avisos `[WARN]` en consola sin afectar la jugabilidad; se conservan intactos por
  política de inmutabilidad de niveles base respecto a `v0.2.2`.
- `assets/data/characters/bf-holding-gf-dead.json` referencia el atlas ausente
  `characters/bfHoldingGF-DEAD`; el motor mitiga esto automáticamente en tiempo de ejecución
  recurriendo a `bf-dead` con animación y música de Game Over completas.

## [0.2.3] - 2026-10-30

### Fixed
- **Fluid `.mp4` Screen Recorder with stereo audio & guaranteed match/manual saving**
  (`android/jni/lightrecorder.c`, `funkin/backend/mp4_muxer.lua`,
  `funkin/backend/recorder.lua`, `funkin/backend/recorder_thread.lua`,
  `funkin/backend/storage.lua`, `.github/workflows/release.yml`):
  - Switched all screen recordings to ISO-BMFF **`.mp4`** video with synchronized
    44.1 kHz Stereo audio (`liblightrecorder.so` on Android using OpenGL ES 3.0
    triple-buffered `GL_PIXEL_PACK_BUFFER` zero-stall async DMA readback +
    hardware `AMediaCodec` H.264/AAC + `AMediaMuxer`; pure-LuaJIT ISO-BMFF
    `mp4v` + lossless stereo `alac` muxer on Desktop and universal fallback).
  - Fixed recordings failing to save or appearing missing: `Storage.getRecordingsDir()`
    now writes to gallery-visible `Movies/LightEngine` on Android (and
    `Videos/LightEngine` / `recordings` on Desktop), `Recorder.onSongEnd()` and
    `Recorder.toggle()` flush synchronously (`Recorder.stop(true)`) even when
    armed manually before entering a song, and `waitForSessionFlush` waits for
    terminal session completion instead of returning early on `"started"`.
- **Editors crashes & full mobile/keyboard usability**
  (`loxel/sound.lua`, `loxel/init.lua`, `loxel/ui/{inputtextbox,numericstepper,dropdown}.lua`,
  `funkin/ui/editor/editormenu.lua`, `funkin/states/editors/{charting,character,cutscene}.lua`,
  `funkin/states/play.lua`):
  - Fixed `charting.lua:1209: attempt to call method 'seek' (a nil value)` by
    adding LÖVE `Source`-compatible `:seek`, `:tell`, `:getDuration`,
    `:setVolume`, `:setPitch`, and `:setLooping` methods to Loxel `Sound`.
  - Fixed `play.lua:471: bad argument #1 to 'ipairs' (table expected, got nil)`
    when switching directly from editors into `PlayState` by auto-running
    `PlayState:preload()` in `enter()` and supporting numeric `startPos` in
    `PlayState:new(false, startMs)`.
  - Synced `game.mouse.onMoved(x, y)` inside `mousepressed`/`mousereleased` so
    first-tap mobile touches hit buttons/tabs accurately, wired Android soft
    keyboard + `TextInput` into `UIInputTextBox` and `UINumericStepper`, added
    touch drag-scrolling to `UIDropDown`, fixed `CutsceneState:applyPositionsToActors`
    `_baseOffset` math, and added touch transport/zoom/exit buttons across
    `EditorMenu`, `ChartingState`, `CharacterEditor`, and `CutsceneState`.
- **Animation & character script crashes**
  (`loxel/animation/instance.lua`, `funkin/gameplay/character.lua`,
  `assets/data/events/{playanimation,hey}.lua`, `funkin/backend/scripts/compat.lua`,
  `assets/data/characters/{nene,darnell-blazin,pico-blazin}.lua`):
  - Fixed `loxel/animation/instance.lua:20` boolean comparison crash, coerced
    legacy 3-arg `:playAnim` calls safely, guarded nil `curAnim` in character
    scripts, and added safe `bf-dead`/`bf` fallbacks for missing `-dead`
    character sprites.
- **External USB/Bluetooth keyboard, startup black screen & error-screen fixes**
  (`android/AndroidManifest.xml`, `android/StoragePermissionActivity.java`,
  `loxel/init.lua`, `loxel/input/keyboard.lua`, `loxel/virtualpad.lua`,
  `lib/baton.lua`, `funkin/init.lua`, `funkin/backend/{clientprefs,error-screen,diagnostics}.lua`):
  - Removed `USB_DEVICE_ATTACHED` activity hijacking and expanded `configChanges`
    so connecting a physical/Bluetooth keyboard never recreates `GameActivity`;
    hardened `Keyboard`, `VirtualPad`, `baton`, and `PlayState` for unknown
    keys, `acback`/`kpenter`, key-repeat suppression, vararg `isDown`, and
    simultaneous touch + keyboard input.
  - Eliminated mobile portrait/black-screen startup deadlocks by disabling
    mobile `autoPause` spin-waiting, waiting for landscape display metrics in
    `StoragePermissionActivity`, and removing mid-frame `love.window.updateMode`
    GL context destruction on Android.
  - Flushed queued gameplay touches (`love.event.clear`) on error screen entry
    and guarded audio/focus redraws so errors stay visible instead of
    backgrounding or prompting quit immediately.
- **Stage & character positioning across all weeks**
  (`funkin/gameplay/{stage,character}.lua`, `funkin/backend/parser/**`,
  `assets/data/stages/*.lua`):
  - Fixed `AnimateAtlas` world-space `getMidpoint` and `VSlice` anchoring,
    preserved `Point` instances across all stage scripts (`stage`, `spooky`,
    `philly`, `limo`, `mall-evil`, `tank`, `test`), fixed Week 6 widescreen
    pixel camera sizing & `gf-pixel` scaling, and resolved V-Slice `erect` /
    `nightmare` metadata, `STAGE_MAP`, and `"pico" -> "pico-playable"`.

## [0.2.2] - 2026-10-30

### Fixed
- **FFT / ABot `Cannot use object after it has been released` crash**
  (`funkin/backend/fft.lua`, `assets/data/classes/abot.lua`, `main.lua`,
  `funkin/init.lua`): `ABot` now binds `FFT` to the persistent Loxel `Sound`
  wrapper (`game.sound.music`) rather than raw `game.sound.music._source`
  userdata (which is released when `PlayState:startSong()` loads `Inst.ogg`),
  guards `isPlaying`/`tell` and mono/stereo `SoundData` reads with `pcall`,
  fixes `normalizedDb` scaling, and shuts down `fftThread` cleanly via
  `FFT.stop()`.
- **Android re-entry immediate exit / kick-out**
  (`android/StoragePermissionActivity.java`, `android/AndroidManifest.xml`,
  `funkin/backend/error-screen.lua`): Added `Application` lifecycle tracking for
  `GameActivity` so cached Linux processes with torn-down `liblove.so` /
  `libopenal.so` / `PhysFS` static singletons exit cleanly once `onDestroy()`
  finishes, while alive backgrounded sessions resume smoothly via
  `FLAG_ACTIVITY_REORDER_TO_FRONT`. Locked `resizeableActivity="false"` for
  strict `sensorLandscape` enforcement and guarded `setFullscreen(false)` in the
  error screen on mobile.
- **Screen Recorder audio sync, fluidity, visual quality & container integrity**
  (`funkin/backend/recorder.lua`, `funkin/backend/recorder_encoder_thread.lua`,
  `funkin/backend/recorder_thread.lua`, `funkin/ui/options/recording.lua`,
  `loxel/sound.lua`, `funkin/backend/paths/init.lua`,
  `funkin/backend/paths/async.lua`):
  - Added real-time 44.1 kHz 16-bit Stereo PCM game audio capture & mixing
    (`01wb` / `WAVE_FORMAT_PCM`) across streamed `Inst`/`Voices`/music and
    in-memory `SoundData` SFX with automatic drift resynchronization, vocal-miss
    muting, and playback-pitch resampling.
  - Replaced same-frame synchronous GPU readback and per-frame camera FBO
    toggling with 2-canvas ping-pong delayed readback, steady camera FBO mode,
    16-pixel aligned dimensions, and monotonic wall-clock frame pacing.
  - Added a multi-core fixed-point integer AAN DCT MJPEG worker pool (`5.4x`
    faster per core, `2-4` parallel workers) with high-quality defaults (`75%`
    HD `960x544`, `60 FPS`, `High` JPEG 88) and English **Record game audio** /
    **Video quality** controls.
  - Eliminated corrupt recordings by fixing `idx1` `movi`-relative chunk offsets
    (`4 + moviDataBytes`), replacing 0-byte drop chunks with valid JPEG frame
    duplication, and periodically checkpointing RIFF/AVI headers on disk.

## [0.2.1] - 2026-10-30

### Added
- **Low-resource Screen Recording** (`funkin/backend/recorder.lua`,
  `funkin/backend/recorder_thread.lua`, `funkin/ui/options/recording.lua`):
  English **Screen recording** toggle in **Options -> Display** that dynamically
  unlocks a dedicated **Recording** tab when enabled and hides it when disabled.
  Supports **Gameplay only (No UI)** (captures only the stage/match and arrows
  with `camHUD` and `camOther` excluded) and **Entire game**, configurable
  resolution scale (`50%`/`75%`/`100%`), frame rate (`24`/`30`/`60 FPS`),
  auto-record gameplay, `F9` hotkey, and off-thread RIFF AVI (`MJPG`/`MPNG`)
  encoding with bounded queue drop-frames to prevent lag or memory spikes.

### Fixed
- **Android / Mobile horizontal orientation & automatic landscape adaptation**:
  Enforced `sensorLandscape` on `StoragePermissionActivity` and `GameActivity`
  (`AndroidManifest.xml`, `StoragePermissionActivity.java`,
  `gradle.properties.example`), prevented LÖVE/SDL2 `resizable=true` from
  unlocking portrait orientation on mobile in `funkin.load()`, and added
  automatic surface-dimension resize detection plus `Transition` bounds updates
  so delayed Android surface rotations adapt `game.width` immediately.
- **OpenGL ES 3.0 shader & Weekend 1 / Week 6 fixes**: Fixed `S0023` precision
  qualifier conflicts in `rain.frag` and `wiggle.frag`, added GLSL ES source
  sanitization and safe compilation fallback in `Shader`, fixed `PlayState`
  `93%` `LoadScreen` stall by detecting `images/<sprite>/Animation.json` for
  `AnimateAtlas` characters and preloading `ABot`, silenced optional vocal/icon
  preload probes, added `icons/icon-*` fallback in `HealthIcon`, and fixed
  `phillyStreets.lua`, `puddlething.lua`, `abot.lua`, `darnell-blazin.lua`,
  `pico-blazin.lua`, `tankmengroup.lua`, `dialoguebox.lua`, and `guns.lua`.

## [0.2.0] - 2026-10-30

### Added
- Rebuilt **Chart Editor** (`ChartingState`) around the native `PlayState.SONG`
  schema with viewport-culled timeline rendering, 9 interactive tracks (events +
  enemy + player), `1/4`–`1/64` quantization, note types, mouse/keyboard sustain
  resizing, undo/redo (`Ctrl+Z`/`Ctrl+Y`), section copy/paste/swap/mirror,
  hitsounds, metronome, `0.25x`–`2.0x` playback speed, instant playtesting, and
  lossless cross-platform JSON export (`Ctrl+S`).
- Completed **Character Editor** **Animations** tab (create/update/delete
  animations, XML prefixes, frame indices, FPS, loop, live offsets), ghost /
  onion-skin reference (`G`), and cross-platform JSON export.
- Rebuilt **Stage & Cutscene Editor** (`CutsceneState`) with stage inspection,
  camera keyframe capture, live preview (`P`), and JSON export.
- Rebuilt **Editor Menu** (`EditorMenu`) with shortcuts from Main Menu (`7`/`8`),
  Freeplay (`7`), and Gameplay (`7`/`8`).
- Global **`Mod` Lua API** (`funkin/backend/modding/api.lua`) for sprites,
  graphics, text, tweens, timers, sounds, camera flash/shake/zoom, character
  swaps, chart events, persistent mod data, and mod template generation.
- Mod template scaffolder both in-game (`N` in `ModsState`, `Create New Mod` in
  `EditorMenu`) and via CLI (`tools/create_mod.py`), plus Spanish modding and
  editor documentation (`docs/crear-mods.md`).
- Automatic Freeplay discovery of standalone `songs/<song>/` folders without
  requiring a `week.json`, `pack.json` / `pack.png` metadata fallback, simple
  native JSON stages, `.ogg`/`.wav`/`.mp3` audio fallback, auto-loaded
  `data/notetypes/<type>.lua` scripts, and 5 additional built-in chart events
  (`Add Camera Zoom`, `Change Character`, `Camera Flash`, `Screen Shake`, `Hey!`).
- Release workflow now publishes the standalone `.love` archive, a modding kit
  (`Light-Engine-<version>-modding-kit.zip`), bundled docs/tools/examples inside
  portable desktop archives, and automatic version revision tags when merging to
  `main` over an already-published version.

### Fixed
- Overhauled all 10 `loxel/ui` widgets (`UIGrid`, `UIButton`, `UICheckbox`,
  `UISlider`, `UIInputTextBox`, `UINumericStepper`, `UIDropDown`, `UITabMenu`,
  `UINavbar`, `UIWindow`) for batched rendering, container/camera coordinate
  propagation, clipboard shortcuts, float rounding, and dropdown input priority.
- Eliminated redundant per-frame `texture:setFilter` calls in `Sprite`, `Note`,
  and `Text`, per-frame table allocations in `Camera:shake` and `Text:__render`,
  `Color.fromHSL` saturation-zero bug, and shared multi-atlas `Quad`
  double-release in `Frame:destroy()`.
- Fixed `Notefield:update` early return that throttled active note/modifier
  updates to 10 FPS, added `Notefield:seekTo`, fixed 3D sustain shader reference,
  fixed `PlayState` `startPos` units, $O(1)$ event cursor, `nfTime` hit accuracy,
  `JSONBuilder` RFC 8259 string escaping, `vanilla.lua` `timeChanges` sorting,
  and menu `Throttle` cleanup.

Android version code: 200.

## [0.1.16-advanced.8] - 2026-10-04

### Fixed
- Destroyed menu-repeat controls are removed and safely recycled.
- Desktop overlay HTTP timeouts end the request without a second retry.
- Menu navigation consumes a quick direction tap once, including presses that
  end before an update. Held keys retain the existing repeat delay.
- Portrait windows retain the full logical game viewport and letterbox it,
  keeping menus and gameplay visible when Android rotates the device.

Android version code: 124.

## [0.1.16-advanced.7] - 2026-10-04

### Fixed
- Quick keyboard taps now retain both press and release events until the next
  update, so menu and pause actions are not lost between frames.
- Release archives exclude downloaded build icons and nested editor settings.

Android version code: 123.

## [0.1.16-advanced.6] - 2026-10-04

### Added
- Shared window resizing, input transforms, desktop monitor controls and
  Android split-screen support where the operating system permits it.
- Scoped addon imports, reusable modules and assets, dependency checks and
  recoverable notices for missing addons without closing the engine.
- Recoverable script-error notices, clipboard reports and guarded diagnostic
  writes, while retaining the original fatal error screen.
- Zyn / toZyn credits with the locally bundled GitHub avatar.
- A separate optional screen-overlay addon with Android permission/consent
  handling and Windows/Linux X11 companions. It is not integrated into the game.
- Native regression gates and portable Windows/Linux/Android release packaging.

### Fixed
- Audio source lifetimes, playback ownership and menu music cleanup.
- Timer/tween callback mutation, cancelled camera movement, destroyed render
  entries, false property values and slow-frame gameplay timing.
- Bounded async asset loading, cancellation, worker errors and video completion.
- Denied/corrupt save handling that preserves live progress and reports failures.
- Android APK assets load directly without copying the entire game archive into
  app-private cache; original resource bytes are preserved.
- Android storage creation now attempts `.nomedia` immediately after the app
  folder, before `mods`, `addons` and `saves`, in both Java and Lua. Existing
  marker contents are preserved and failure does not block gameplay.

Comparison with official 0.1.16: [release comparison](docs/release-comparison.md).
All original `assets/` and `art/` files retain their bytes; only the new credit
avatar is added. Native OS/driver crashes remain outside Lua recovery. Physical
Redmi, Windows and multi-monitor validation is not claimed. The overlay desktop
companion does not support macOS or Wayland. Full native Android builds use
version code 122; previously distributed repacked APKs are not this release.

## [0.1.16-advanced.1] - 2026-10-02

### Added
- Scoped opt-in Lua mod helpers for properties, sprites/animations, layering,
  timers/tweens, tagged audio, text, camera effects and asset preparation.
- Persistent engine, worker and script errors with full Lua traces and a
  built-in-font error screen independent of mod assets.
- Native regression suites and release gates for Linux and Windows; mobile
  loader policy checked on Linux. Android version code supports explicit overrides.

### Fixed
- Cached audio Source lifetime, independent playback, menu music identity,
  focus-resume behavior, video completion and destruction.
- Callback mutation crashes in native timers and tweens, inherited false
  property values, cancelled camera movement and destroyed render queue entries.
- Rotated ActorSprite atlas frames and per-frame texture selection.
- Slow gameplay frames no longer rewind music or starve gameplay updates.
- Bounded/cancellable async decoding and uploads, structured failures,
  streamed URL Sources, channel buffer ownership and AnimateLibrary async loading.

Runtime assets retain their original bytes and quality. Physical Android,
Windows and macOS validation is still required; native OS/driver crashes are
outside the Lua recovery boundary. See docs/engine-stability.md.

## [0.1.16] - 2026-09-28

### Fixed
- Restored the FNF title logo and the animated `logoBumpin` atlas, which had been
  replaced by a 1x1 placeholder frame
- Week 6 (`Senpai`, `Roses`, `Thorns`) had no dialogue files, so the cutscenes
  opened an empty text box
- `DialogueBox` applied the wrong variable to animation offsets, overwrote
  `animation.onFinish` instead of registering a listener, tried to play an
  `enter` animation on the static hand sprite, and inserted empty lines as
  dialogue entries
- Cutscene scripts `ugh` and `guns` assigned `tankman` as a global, so the
  sprite was `nil` inside their timed callbacks and the cutscene crashed
- The character editor crashed on startup because `ui.UITabMenu` was never
  implemented or exported; it is now available in `loxel/ui/tabmenu.lua`
- The character editor now exposes the animation offsets, position, sprite and
  JSON flags, applies offset edits to the live animation, and keeps them when
  saving the character JSON
- `PlayState` only called `postCreate` on the final cutscene, so every earlier
  cutscene never finished setting itself up
- `Skin:get` tried to load `default-pixel/healthBar`, which does not exist, and
  logged a null-value warning before falling back to the `default` skin

## [0.1.15] - 2026-09-28

### Fixed
- `project.lua` was missing a comma, so the game could not be loaded at all
- Release workflow uploads every binary (Windows, Linux, Android) together with
  `CHANGELOG.md` to the GitHub release
- Release notes come from this file instead of a generated `release_body.md`
- `game.love` again contains the Lua sources, assets and `lib/`; the previous
  archives shipped no code, which made every binary fail to start
- Linux builds use the official LÖVE 11.5 AppImage as the runtime, since 11.5
  does not publish a `linux-x86_64.tar.gz`
- Android APKs are signed with a stable keystore instead of a throwaway debug
  key, so updates install over older versions
- Binaries use `art/logo.png` as their icon instead of the 16x16
  `art/icon.png` (Windows executable, Android launcher, AppImage and desktop entry)

### Added
- Windows builds for x64 and x86
- Linux portable tarball and AppImage builds
- One Android APK per ABI (`arm64-v8a`, `armeabi-v7a`) plus a universal APK
- `SHA256SUMS.txt` attached to every release
- `tools/make_game_love.py`, which builds the game archive for every platform

## [0.1.6] - 2024-XX-XX

### Changed
- Fixed GitHub Actions workflow for all platforms
- Windows: Fixed love.exe path detection
- Linux: Updated to use LÖVE 12.0 AppImage
- Android: Fixed Gradle caching

## [0.1.4] - 2024-XX-XX

### Changed
- Removed external changelog-reader-action dependency
- Changelog now generated from git log automatically

## [0.1.3] - 2024-XX-XX

### Added
- GitHub Actions release workflow with fixed YAML syntax
- Automated builds for Android, Windows, and Linux
- Release artifacts attached to GitHub Releases

## [0.1.2] - 2024-XX-XX

### Added
- GitHub Actions release workflow
- Automated builds for Android, Windows, and Linux
- Release artifacts attached to GitHub Releases

## [0.1.1] - 2024-XX-XX

### Changed
- Version bump to 0.1.1

## [0.1.0] - 2024-01-XX

### Added
- Initial release of Light Engine
- Rebranded from FNF LOVE to Light Engine
- New package name: `com.zyn.lightengine`
- Custom app icon from art/icon.png
- New Light Engine logo on splash screen and title screen
- Updated credits:
  - Zyn as Owner Actual
  - FNF Love Team as Base Engine Team
- Cross-platform storage support (Windows, Linux, macOS, Android)
  - Automatic creation of mods/addons/saves folders
  - Uses `%APPDATA%` on Windows, `$HOME` on Linux/macOS
- Fixed Week 6 dialogue issue (Senpai, Roses, Thorns)
  - Graceful handling of missing dialogue.txt files
- Android build system updated with new branding
- Windows and Linux build support via GitHub Actions

### Changed
- App title: "Friday Night Funkin' Light Engine" → "Light Engine"
- Window title and package name updated
- Error screen logo updated to new Light Engine logo
- Title screen logo (logoBumpin) updated to new logo
- Android application ID changed from `fr.stilic.fnflove` to `com.zyn.lightengine`
- Updated Android manifest and gradle properties
- Updated build scripts for new naming convention

### Fixed
- Storage initialization on desktop platforms
- DialogueBox crash when dialogue.txt is missing
- Directory creation with proper permissions on Windows/Linux
