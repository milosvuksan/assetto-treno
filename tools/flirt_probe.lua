-- Offline FLIRT 3 feasibility experiment. Units are metres, seconds, kg, N, W.
-- Run with luajit tools/flirt_probe.lua. See docs/feasibility.md for assumptions.
local mass, maxSpeed = 128000, 160 / 3.6
local dt = 1 / 120
local original = {force = 200000, power = 2600000}
local alternative = {force = 160000, power = 1540000}

-- Forward only. Power and brake are independent inputs in [0, 1].
local function step(train, spec, power, brake, slopeSin)
  local v = train.v
  local traction = math.min(spec.force, spec.power / math.max(v, 0.1))
  local drive = brake > 0 and 0 or power * math.min(1.2, traction / mass)
  local a = drive - 0.02 - 0.85 * brake - 9.81 * slopeSin
  local nextV = math.max(0, math.min(maxSpeed, v + a * dt))
  train.s = train.s + dt * (v + nextV) / 2
  train.v = nextV
end

local function run(train, spec, power, brake, target)
  for tick = 1, 600 / dt do
    step(train, spec, power, brake, 0)
    if (power > 0 and train.v >= target) or (brake > 0 and train.v <= target) then
      return tick * dt
    end
  end
  error('Target speed not reached in 600 s')
end

-- Compare a constant net brake calibration to one measured run (CINS, p. 59).
local test = {v = 49.65 / 3.6, s = 0}
local elapsed = run(test, original, 0, 1, 0)
print(('Brake check: %.2f s, %.1f m (measured 15.88 s, 109.8 m)'):format(elapsed, test.s))
assert(math.abs(elapsed - 15.88) < 0.1 and math.abs(test.s - 109.8) < 1)
step(test, original, 1, 1, 0)
assert(test.v == 0, 'brake must override traction at rest')
test.v = 10
step(test, original, 0, 0, 0)
assert(test.v > 0 and test.v < 10, 'coasting should lose speed on level track')

for _, spec in ipairs({original, alternative}) do
  for _, speed in ipairs({80, 120, 160}) do
    local train = {v = 0, s = 0}
    local t = run(train, spec, 1, 0, speed / 3.6)
    local startBraking = train.s
    run(train, spec, 0, 1, 0)
    print(('%4d kW | 0–%3d km/h in %5.1f s, %4.0f m | brake %4.0f m | total %4.0f m')
      :format(spec.power / 1000, speed, t, startBraking, train.s - startBraking, train.s))
  end
end
