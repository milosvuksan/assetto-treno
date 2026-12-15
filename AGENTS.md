# Assetto Treno

Edit apps/lua/AssettoTreno in this checkout. Keep the installed game copy separate. Use the README for the tested game, CSP and session context.

Start in `AssettoTreno.lua` for session state and controls. Within the same directory, `route.lua` samples the line, `motion.lua` advances the simulation in SI units, and `train.lua`, `mesh.lua` and `rails.lua` build and place the scene. Check geometry and disposal together when changing `collision.lua`. Distinguish simulation steps from displayed frame rate when diagnosing stutter.

Run the relevant checks from the repository root.

```sh
luajit tests/motion.lua
luajit tests/collision.lua
luajit tests/route.lua
luajit tests/scene.lua
python3 -B -m unittest discover -s tests -v
```

The default routes are synthetic and the scene uses mock CSP bindings. Real track files add geometry coverage. Only report in-game success after observing the relevant build and session. For input fixes distinguish panel buttons from physical shortcuts on Proton. Check reset and disposal for scene changes.

For a trailer, check stream metadata and duration with ffprobe, then inspect the transitions, text readability and audio sync in the actual video.
