# Assetto Treno

Drive a 77-metre **Srbijavoz Stadler FLIRT 3** on the racing line in Assetto Corsa. You control power and braking. The four carriages follow the rails through chicanes, over banking and across the finish line.

[![The four-car FLIRT 3 rounding a chicane at Monza](docs/screenshots/monza-flirt.jpg)](trailer/Assetto-Treno.mp4?raw=true)

**[Download ZIP with trailer](https://github.com/milosvuksan/assetto-treno/archive/refs/heads/main.zip)** · [Trailer (MP4, 1:20)](trailer/Assetto-Treno.mp4?raw=true) · [Controls](#controls) · [Chase the grid](#chase-the-grid-at-monza) · [Development notes](docs/development.md)

## Install

**v0.3.0** runs offline in the original PC version of **Assetto Corsa** with **Custom Shaders Patch**. The recorded tests used CSP 0.2.11, build 3465. The Lua app builds the train, rails and sleepers at runtime. No extra train or track downloads are needed.

1. Extract the project ZIP and open [`apps/lua`](apps/lua).
2. Copy the entire `AssettoTreno` folder into the game's `assettocorsa/apps/lua/` directory.
3. Open the folder you copied. You should see [`manifest.ini`](apps/lua/AssettoTreno/manifest.ini) and seven Lua files directly inside it.

## First drive on Drag 2000

1. In Content Manager, choose **Single → Practice → Drag 2000m**. Pick any car and start in the pits.
2. Click **Go**, then **Drive**. Leave the car parked in neutral.
3. Move the mouse to the right edge of the screen. Open **All apps → Assetto Treno** and click **Start train**.
4. Click **U +** four times for full power. At **80 km/h**, click **O Coast**, then **K −** four times for full service braking. Allow about **285 m** to stop on level track.

Read the train speed in **Assetto Treno**. The regular dashboard still shows the car's speed, even when the car is parked and the train is moving.

| Cab view | Chase view |
| --- | --- |
| ![The straight ahead from the driver's cab](docs/screenshots/cab.jpg) | ![The train passing the grandstand on Drag 2000](docs/screenshots/chase.jpg) |

## Controls

The handle stays where you set it. Use **Coast** to go straight back to neutral from any power or brake setting.

| Panel | Key | Action |
| --- | :---: | --- |
| **+** | `U` | Raise the handle one step, up to Power 4 |
| **−** | `K` | Lower it one step, through Brake 4 to Emergency |
| **Coast** | `O` | Release power and brakes |
| **Emergency brake** | `B` | Apply the strongest brake immediately |
| **Camera name** | `V` | Cycle Front, Cab, Chase, Overview, Wheels and Pursuit |
| **Reset train** | — | Start again from rest in Practice |
| **Return to car** | — | Remove the train and rails and restore the car camera |

On an open line, the train brakes automatically near the end. Click **Reset train** to release the end brake. On a circuit, the train keeps running across the lap boundary.

**Proton users** can use the panel buttons, which worked in the recorded tests. Automated keystrokes did not register under Proton. Physical shortcuts still need verification.

## Chase the grid at Monza

![The train reaches the field at Prima Variante in a Monza race](docs/screenshots/monza-grid.jpg)

1. Choose **Single → Quick → Race** at **modern Monza** with AI opponents. To match the test grid, use the Mazda 787B, **Same car**, 25 opponents, two laps and **Last** starting position.
2. Enable CSP physics access. Click **Drive** and select **Chase grid** during the countdown. AI takes over your car.
3. Wait for the field to clear the launch area. The train joins the straight at the 655 m mark, coasting at **160 km/h** in Pursuit view.
4. Click **Return to car** to take over at the car's current speed. If AI was already driving before the run, it stays active.

Restart the race for another pass. If the grid stalls after repeated restarts, relaunch the race from Content Manager. The [trailer](trailer/README.md) used a staged formation. Traffic and impacts vary in a normal race.

## What to expect

- **One-way collisions.** The train can push cars and active physics objects without losing speed. Scenery stays fixed. If the panel says **Collisions off**, you can still drive in Practice.
- **Track support.** Drag 2000, modern Monza and Monza 1966 Full Course have recorded in-game tests. Other layouts need a usable racing line and enough room for the train. Walls, kerbs and gantries can clip through it.
- **Simulation limits.** The model, livery and handling are approximations. There is no derailment, animated wheel rotation, custom train audio, train lap timing, replay support or multiplayer.

## How it works

![Overview of all four sections following the S-bend at Prima Variante](docs/screenshots/monza-prima.jpg)

At Prima Variante, adjacent carriages turn nearly **40°** relative to each other. Switch to **Overview** to see the joints open through the bend, or **Wheels** to follow a shared bogie. Each of the ten axles tracks the rail surface independently.

The [route sampler](apps/lua/AssettoTreno/route.lua) reads the layout's AI line and aligns it to the road. The [motion model](apps/lua/AssettoTreno/motion.lua) advances at 120 Hz and interpolates position between steps for rendering.

[Research and sources](docs/feasibility.md) · [Development timeline](docs/development.md) · [Run the offline tests](docs/development.md#reproduce-the-checks) · [Lua source](apps/lua/AssettoTreno)
