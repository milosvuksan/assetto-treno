# Driving a Srbijavoz train in Assetto Corsa

Research snapshot, 14 December 2026 · Original PC game · Custom Shaders Patch (CSP) 0.2.11, build 3465

**First experiment — drive a block model of a Stadler FLIRT 3 from rest to 80 km/h and back on the drag strip.** Generate two visible rails from the active layout’s AI racing line. Keep the usual AC car stationary and move a separate train and cab camera along the line. This lets the driver manage power and braking while the route handles steering.

**Prototype update.** The [first playable version](../README.md) now runs in Drag 2000 Practice. The live test confirmed visible rails, four connected bodies, camera switching, acceleration, braking, the automatic endpoint stop and restoration of the car. The train became visible after moving its scene parent from `carsRoot:yes` to `trackRoot:yes`. The measurements below are offline research. The following design proposals include future work, such as KN5 assets and pedals.

## Why this approach

CSP ships a train example in `extension/lua/tools/csp-railworks-tool`. Its [scheduler](https://github.com/ac-custom-shaders-patch/acc-lua-internal/blob/main/included-tools/railworks/src/RailroadSchedule.lua) supplies positions from a timetable. Its [train renderer](https://github.com/ac-custom-shaders-patch/acc-lua-internal/blob/main/included-tools/railworks/src/RailroadTrainObject.lua) loads KN5 models, samples the route at two points per vehicle, then positions and orients the model. Colliders are handled separately. Replace the timetable with distance integrated from driver inputs. Generate the route from the current circuit so the user can try several layouts without authoring a railway for each.

Start with an [in-game Lua app](https://github.com/ac-custom-shaders-patch/acc-lua-sdk/wiki/Lua-apps) under `apps/lua/AssettoTreno/` in solo Practice. The train needs its own speed display, sound, camera and distance counter. AC timing, replays, AI, online synchronization and collisions would still refer to the parked car. Keep the first version offline and disable it in replays.

If native car interactions become essential, investigate [extended car physics](https://github.com/ac-custom-shaders-patch/acc-extension-config/wiki/Cars-%E2%80%93-Physics-scripts) separately. A force-guided chassis would need stability tests against tyre and suspension forces. I found no documented rigid rail constraint for the player car. The installed SDK documents `physics.setCarPosition()` as a surface-aligned repositioning operation that invalidates the lap. Repeating it every frame risks jitter and inconsistent physics.

## Which routes to try

[The audit](../tools/route_audit.py) read 45 local layout files. 44 contained v7 racing lines, including 38 likely loops and six open lines. Five drag layouts shared the same measured length. Drift contained a v3 header with zero points. No game assets are included here.

| Layout | AI line | Worst bend offset | Peak absolute grade | Narrow samples |
|---|---:|---:|---:|---:|
| `ks_drag/drag2000` | 2,468.8 m | 0.02 m | 0.0% | 0 / 1,539¹ |
| `ks_monza66/road` | 5,755.2 m | 0.39 m | 2.5% | 162 / 3,728 |
| `ks_silverstone1967` | 4,744.4 m | 0.47 m | 2.3% | 68 / 3,066 |
| `monza` | 5,755.0 m | 1.47 m | 2.6% | 145 / 3,750 |
| `spa` | 6,943.5 m | 1.52 m | 15.9% | 869 / 4,470 |
| `trento-bondone` | 17,116.4 m | 4.73 m | 17.1% | 918 / 11,082¹ |

¹ One sample has an unknown side margin.

**How to read the table.** At one-metre intervals, join the points 8 m behind and 8 m ahead and measure how far the racing line at the middle lies from that straight line in plan view. A rigid body cuts inside a bend by roughly this amount. The 16 m arc is a comparison window, pending actual bogie centres. Grade uses the same endpoints. Narrow samples have less than half the 2.82 m body width on at least one side according to the AI metadata. These counts flag places to inspect, not wall collisions. They omit nose swing, trackside structures and overhead clearance. Length is measured along the 3D polyline. A gap of at most twice the median point spacing suggests a loop.

**Monza 1966 Road** gives nearly the same distance as modern Monza with about one quarter of the peak bend offset. Use it for articulation and seam testing. Try Silverstone 1967 if the margins at Monza cause clipping. Check modern Monza as a stress test. Reducing speed can soften a turn but cannot cure a geometric overlap.

## Generating the railway

1. **Pick the active line.** Interpret “optimal line” as the main AI `fast_lane.ai`. Check `ac.hasTrackSpline()`, identify the layout with `ac.getTrackFullID()`, and sample `ac.trackProgressToWorldCoordinate(u)` at roughly one-metre spacing using `ac.getSim().trackLengthM`. Compare a few samples against the [ideal-line mesh](https://github.com/ac-custom-shaders-patch/acc-lua-sdk/blob/main/common/ac_render.lua) (`ac.SimpleMesh.trackLine(0, 0.1, 0)`) and the file. If they disagree, use the [CSP spline editor’s v7 layout](https://github.com/ac-custom-shaders-patch/app-csp-defaults/blob/main/AISplineEditor/AISpline.lua) for that layout. Reject missing or broken lines. Avoid connecting the endpoints of a point-to-point course.
2. **Find the road.** Raycast a short distance down from just above each sample with `physics.raycastTrack()`. Save the hit point and normal. The editor can place AI points 30 cm above the surface. Reject misses, abrupt jumps and deck changes at bridges. Check left and right margins with `ac.getTrackAISplineSides(u)`. On tight apexes, offer an inward shift toward the road centre limited by those margins, then resample and recheck. Keep exact-line mode for comparison.
3. **Build one route for everything.** Smooth noisy normals, project the tangent onto the road plane, compute a normalized lateral axis and maintain its sign. Accumulate actual 3D distances after any adjustments. Use that lookup table for rails, wheelsets and cab. Validate both endpoint proximity and heading before wrapping. On open routes start far enough forward to fit the tail, reserve space for the nose and stop before the last valid point.
4. **Draw the rails.** Check the offsets with [TrackPaint](https://github.com/ac-custom-shaders-patch/acc-lua-sdk/blob/main/lib_tracklines.lua) first. Standard gauge is [1,435 mm between inner railhead faces](https://www.era.europa.eu/era-railway-terminology-collection/railtrackgauge/term/eu_policy). With a rectangular head of width `w` metres, the two centre offsets are `±(1.435 + w) / 2`. Extrude profiles along those offsets, seat the sleepers above the road and use the rail tops as the wheel contact reference. Build static [scene meshes](https://github.com/ac-custom-shaders-patch/acc-lua-sdk/blob/main/lib_scene.lua) once in short chunks under `trackRoot:yes`, keeping each below 65,536 vertices for 16-bit indices. Share end rings geometrically to avoid cracks. The route constrains motion independently of the visible meshes.
5. **Articulate the train.** Place the leading bogie at distance `s`. Search backward along the route for the nearest trailing bogie position whose straight-line distance equals the rigid body’s pivot spacing. Bracket locally and refine by bisection to avoid jumping across a hairpin. Repeat through five bogies, sharing the middle three between adjacent FLIRT bodies. Each body follows the chord between its pivots and each bogie follows the local tangent. Flag unsolvable spans, body overlap and excessive joint angles. Keep distance unwrapped across the finish line and apply modulo only when sampling a verified loop.

## Driver controls and motion

Use a combined handle with discrete power and brake positions, a coast detent and a dedicated stop command. Bind increase, decrease, coast and emergency brake with [ac.ControlButton](https://github.com/ac-custom-shaders-patch/acc-lua-sdk/blob/main/common/ac_extras_binaryinput.lua). Start with keys independent of the parked car. For pedals, first verify `physics.allowed()`, then test `physics.setCarNoInput(true)` and `physics.getCarInputControls()` together. Restore input on exit. If access is denied, keep independent bindings. The installed SDK only guarantees raycasting in that case.

Advance speed and distance in fixed steps using accumulated `ac.getGameDeltaT()` so pausing stops motion. Brake overrides traction. Hold at zero, cap forward speed and add a stopping-distance indicator. The [LuaJIT probe](../tools/flirt_probe.lua) uses 120 steps/s and the following deliberately simple model.

- Tractive effort falls with speed according to `min(starting force, peak power / speed)`. Divide by mass and limit launch acceleration to 1.2 m/s² before losses.
- Subtract a provisional 0.02 m/s² coasting loss, up to 0.85 m/s² braking and the component of gravity along the route. The reported runs are level, with instantaneous commands and no reaction delay. For hills, average slope over the train and add a stationary brake hold. Long steep climbs may stall the train.
- The [Serbian CINS test, p. 59](https://cins.gov.rs/wp-content/uploads/2024/10/03-18KonacanIzvestaj.pdf#page=59) recorded 49.65 km/h to rest over 109.8 m in 15.88 s from electric brake application. Calibrating net deceleration to 0.87 m/s² yields 109.3 m in 15.86 s. This is a fit to one run. High-speed braking, resistance, brake buildup and jerk remain unvalidated.

| Level start → target → stop | 200 kN / 2.60 MW | 160 kN / 1.54 MW |
|---|---:|---:|
| 80 km/h | 508 m | 611 m |
| 120 km/h | 1,303 m | 1,724 m |
| 160 km/h | 2,666 m | 3,725 m |

Even the optimistic 160 km/h run exceeds the drag strip’s recorded line. Begin at 80 km/h, verify the actually usable stretch and leave room at both ends before trying 120 km/h.

## Serbian rolling stock

| Candidate | Evidence | Mod implications |
|---|---|---|
| **Stadler FLIRT 3, 413/417** | [Original Stadler sheet, mirrored](https://ru.scribd.com/document/500318332/f3zs0613en) and [CINS, p. 13](https://cins.gov.rs/wp-content/uploads/2024/10/03-18KonacanIzvestaj.pdf#page=13). Four bodies, 77.10 × 2.82 m, 4.315 m high with pantograph down, 160 km/h. | Shortest option. Start with the original 001–042 fleet, 128 t equipped per CINS. Use the brochure’s 200 kN and 2.6 MW peak provisionally. A [2024 study, table 1](https://scindeks-clanci.ceon.rs/data/pdf/2812-9474/2024/2812-94742402007G.pdf#page=2) gives the lower figures above. Keep the two profiles separate until variant-specific data is confirmed. |
| **Stadler KISS, 410/418 Soko** | [Railvolution](https://www.railvolution.net/news/kiss-emus-for-serbia) describes four double-deck cars, 200 km/h, a 100 ± 5 m tender requirement and eight bogies. | Check gantries and bridges. Use independent bogie pairs and coupler spacing. Obtain final dimensions before modelling. |
| **CRRC Tiger, 411/419 Soko** | [Srbijavoz](https://srbijavoz.rs/ukljucivanje-u-saobracaj-novih-soko-vozova-crrc-tiger-serije-411-419-emv-411-419-na-relaciji-beograd-centar-subotica-beograd-centar/) confirms the class and 200 km/h. [Beobuild](https://beobuild.rs/vesti/predstavljamo-novi-voz-za-brzu-prugu-beograd-budimpesta/) shows the four-car formation and interior. | Obtain a dimensioned side elevation, cab position and traction data before building the separate body and bogie rig. |

**Livery and assets.** Use [413-031 at Novi Beograd](https://commons.wikimedia.org/wiki/File:SV_413-031_Novi_Beograd.jpg) as the first unit reference, with [additional views](https://commons.wikimedia.org/wiki/Category:%C5%BDS_413/417) and [Serbian fleet photographs](https://www.nic.funet.fi/index/railways/Serbia/index.html) for comparison. Keep the same era and unit across the nose, lettering, doors and fleet numbers. No redistributable Serbian KN5 or source mesh was verified. Build original modular bodies and bogies in Blender, export FBX through the installed `sdk/editor/ksEditor.exe` to KN5, then use `:loadKN5Async()` and `:applySkin({['body.dds'] = path})` for separate Srbijavoz textures. Check permissions for any third-party assets and branding before release. Verify pivot distances from drawings before replacing the block model.

## First in-game checks

1. In Practice, acquire [ac.grabCamera()](https://github.com/ac-custom-shaders-patch/acc-lua-sdk/blob/main/common/ac_gameplay.lua) and move a marker and camera down the route while the player car stays in the pits. Check scenery and track detail several kilometres away. If the camera is busy, show the conflict and exit cleanly. Restore camera, controls and scene nodes on close, reset or reload.
2. Verify the two rail guides, surface heights and stopping room on Drag 2000. Test power, coast, brake, pause and restart at different frame rates. Confirm the player car stays put and the last point never wraps.
3. On Monza 1966 Road, drive four simple bodies and five bogies across the lap seam with the rear still on the preceding lap. Inspect the tightest bend and kerbs from a chase camera. Check for clipping before adding detailed assets.
4. Compare frame times with and without rail meshes. Test the empty Drift line and an open course. Keep per-layout overrides for endpoints and clearance if the default racing line fails.

For version-specific API definitions, check `extension/internal/lua-sdk/ac_apps/lib.lua` in the installed game. The online SDK can be ahead of that build.
