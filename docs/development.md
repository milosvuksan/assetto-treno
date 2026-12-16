# Development and test notes

[Driving guide](../README.md) · [Feasibility study](feasibility.md) · [Trailer production](../trailer/README.md)

These notes record the project's in-game checks on the original PC version of Assetto Corsa with CSP 0.2.11, build 3465. The [offline tests](#reproduce-the-checks) use simulated road contact, so their measurements can differ from the recorded runs.

## First drive on Drag 2000

![Front view of the train on the drag strip](screenshots/front.jpg)

The first Practice runs checked acceleration, [braking](screenshots/drag-2000.jpg), camera changes, the automatic stop at the end of the line and the return to the parked car. The train became visible once its scene parent moved from `carsRoot:yes` to `trackRoot:yes`.

## Monza 1966 cornering test · v0.1.1

![Four carriages in the first Lesmo bend](screenshots/monza-lesmo.jpg)

Use **Overview** to see the complete train turn and **Wheels** to inspect the first shared bogie. [The north banking](screenshots/monza-banking.jpg) reaches about 31° on the generated line.

The original wheels shared the orientation of the bogie centre. On a bank transition the two axles meet different slopes. Each of the ten wheelsets now follows the rail mesh at its own position, while the four carriages still pivot around five shared supports.

The in-game check sampled the 10,013.8 m Full Course every 0.5 m. For each of 20,028 train positions it compared the 20 nominal tread centres from the scene transforms with the rail tops interpolated between mesh rows. The largest lateral offset fell from 13.74 mm to 0.05 mm. The largest height offset fell from 29.53 mm to 0.03 mm. The maximum difference between a carriage attachment and its bogie was 0.136 mm after the fix.

These numbers measure alignment in the virtual model. There is no simulated loss of wheel contact or derailment. The recorded passes used temporary rolling starts at selected sections. Normal Practice starts at rest.

## Modern Monza chicanes · v0.1.2

![Four sections turning through Prima Variante](screenshots/monza-prima.jpg)

**Prima Variante** makes the adjoining carriages turn through as much as 39.25° relative to each other. The original ends overlapped on the inside of the bend. Each rigid shell now ends 620 mm short of the joint and nine flexible folds fan out between the cars. The Overview camera follows the whole train to soften the direction changes through the S-bends.

An in-game sweep of the 5,755 m racing line at 0.5 m intervals tested all 20 wheel positions at 11,510 train positions. Maximum lateral offset was 0.12 mm, maximum height offset was below 0.01 mm and minimum projected clearance between the rigid carriage ends was 196 mm. These checks measure the rendered geometry. The train follows the rails by construction, even at unrealistic speeds.

**Motion smoothness.** In two 15-second runs coasting into Prima Variante from 90 km/h, the old app repeated the same distance on 8,627 of 10,427 frames. Interpolating distance between 120 Hz steps reduced that to 0 of 10,603 frames. With prebuilt rail sections, the app’s average update time at five section crossings dropped from 2.14 ms to 0.06 ms. With collisions enabled a third run had zero duplicates in 10,105 frames. The longest whole frame was 15.5 ms and the longest measured train update was 0.41 ms. These tests measure train motion separately from display and capture frame pacing.

## One-way collisions · v0.2.0

When the panel reads **Train collisions on**, all four carriages have moving CSP colliders. Each follows its own rigid carriage through curves. Collisions can push a car or an active physics object. An impact cannot change train speed, position or heading. On nose contact, the app gives a slower car enough forward velocity to clear the cab, preserving lateral motion. This can invalidate the car’s current Practice lap.

On modern Monza, the train coasted into a stationary Practice car at about 64 km/h. The car moved roughly 51 m and cleared the line. A separate pass pushed an active 950 kg test box. Train distance matched a second, independent copy of the coasting calculation throughout both seven-second runs. The temporary setup placed test objects ahead of the train. Normal play leaves the car where you parked it.

**Limits.** In Practice, park in the pits. Static scenery stays fixed and the train can pass through it. CSP can ignore sleeping or disabled objects and other scripted traffic. A disabled test box stayed still. Small objects can briefly overlap the train during contact. If CSP denies physics access or collision setup fails, the panel shows **Collisions off** and the train remains drivable.

## Full grid at modern Monza · v0.3.0

![The FLIRT reaching the field at Prima Variante](screenshots/monza-grid.jpg)

The recorded two-lap race used 25 opponents, the Mazda 787B, **Same car**, **Last** starting position and ideal conditions. The app waits for at least 70% of the field to pass the launch point and for the full train length plus a margin to clear. This allows for stalled starters. Race mode disables the Practice reset to avoid dropping a stationary train into traffic.

In the regular race tests, the pursuit recording logged contacts with 15 distinct cars. The overhead recording logged 13. CSP can report only one car per collider per rendered frame, so those counts are lower bounds. Race contact now deflects cars toward the nearest side and limits extreme velocity spikes for 0.35 seconds after contact. Multi-car pileups can still cause spins, airborne cars, clipping and automatic returns to the pits.

## How it works

- [route.lua](../apps/lua/AssettoTreno/route.lua) reads the active layout’s v7 `ai/fast_lane.ai`, falling back to CSP spline samples when the file is unavailable. Short raycasts align the route to the road. A continuous route needs both a short endpoint gap and matching headings.
- [rails.lua](../apps/lua/AssettoTreno/rails.lua) shows up to eleven sections of track around the train. Routes up to 12 km are built at startup. Longer routes stream sections as needed. [mesh.lua](../apps/lua/AssettoTreno/mesh.lua) groups faces by colour and builds CSP meshes.
- [train.lua](../apps/lua/AssettoTreno/train.lua) places five bogies along the line, preserving straight-line pivot spacing through bends. Four bodies share the three intermediate bogies.
- [motion.lua](../apps/lua/AssettoTreno/motion.lua) advances at 120 Hz with a 160 km/h cap, grade averaged over the train, and a slope-aware automatic stop. The panel’s stopping-distance estimate assumes level ground.
- [collision.lua](../apps/lua/AssettoTreno/collision.lua) attaches one semi-dynamic rigid body per carriage. Each frame updates collider velocity from the distance moved. Pause and reset clear velocity.
- [AssettoTreno.lua](../apps/lua/AssettoTreno/AssettoTreno.lua) owns controls, cameras, session checks and cleanup. Both generated roots attach to the track scene. In Practice the original car is parked programmatically when CSP permits it. In visual-only mode, moving the car exits train mode.

Racing lines can bring the train too close to walls, kerbs and gantries. Camera views may clip through scenery. Missing road contact or an impossible bend can stop the app with a diagnostic. Drag 2000, modern Monza and Monza 1966 Full Course were tested in the game. Monza 1966 Road was tested offline with simulated surface contact.

## Reproduce the checks

Run from the repository root with LuaJIT and Python 3.9+. Adjust the Steam path to suit your installation.

```sh
tracks="$HOME/.local/share/Steam/steamapps/common/assettocorsa/content/tracks"
luajit tests/motion.lua
luajit tests/collision.lua
luajit tests/route.lua "$tracks"
luajit tests/scene.lua "$tracks"
python3 -B -m unittest discover -s tests -v
```

For synthetic lines only, omit `"$tracks"` from the route and scene commands. The scene test uses mock CSP bindings to check mesh indices, rigid spacing, rail streaming, lap wrap, braking, grid occupancy, AI handover and cleanup. It also runs [contact checks](../tests/contact.lua) on a synthetic banked loop. Supplying the tracks folder adds modern Monza and both Monza 1966 layouts with a simulated surface. The route test also reads Drag 2000.

For the original research, run `python3 tools/route_audit.py "$tracks"` to compare local layouts and `luajit tools/flirt_probe.lua` to compare provisional traction envelopes.
