-- Run from the repository root with luajit tests/motion.lua.
local Motion = dofile('apps/lua/AssettoTreno/motion.lua')

local function near(actual, expected, tolerance)
  assert(math.abs(actual - expected) <= tolerance,
    ('expected %.9f ± %.9f, got %.9f'):format(expected, tolerance, actual))
end

local function route(length, loop, elevation)
  return {
    length = length, loop = loop,
    sample = function(_, s)
      assert(loop or (s >= 0 and s <= length), 'sample outside open route')
      return {y = elevation and elevation(s) or 0}
    end
  }
end

local flat = route(1000, true)
local train = Motion.new(flat)
assert(train.s == 90 and train.v == 0 and train.notch == 0)
assert(not train.autoBrake and train.remaining == nil and train.stoppingDistance == 0)
train.notch = 4
train:update(0, flat)
train:update(1 / 240, flat)
assert(train.s == 90 and train.v == 0)
train:update(1 / 240, flat)
near(train.v, 1.18 / 120, 1e-10)

-- Every notch should change the speed by the commanded fraction at low speed.
for notch = -5, 4 do
  local m = Motion.new(flat)
  m.notch, m.v = notch, 5
  m:update(1, flat)
  local change = notch == -5 and -1.2 or notch / 4 * (notch < 0 and 0.85 or 1.2)
  near(m.v, 5 + change - 0.02, 1e-9)
end

-- A one-step check above the constant-force range exercises the power limit.
train.v = 30
train:update(1 / 120, flat)
near(train.v, 30 + (2600000 / (128000 * 30) - 0.02) / 120, 1e-9)

-- Same calibration as tools/flirt_probe.lua, including its measured brake run.
train = Motion.new(flat)
train.v, train.notch = 49.65 / 3.6, -4
local elapsed = 0
while train.v > 0 and elapsed < 20 do
  train:update(1 / 120, flat)
  elapsed = elapsed + 1 / 120
end
near(elapsed, 15.88, 0.1)
near(train.s - 90, 109.8, 1)
assert(train.stoppingDistance == 0)

local function drive(fps)
  local m = Motion.new(flat)
  m.notch = 4
  for _ = 1, 120 * fps do m:update(1 / fps, flat) end
  near(m.v, 160 / 3.6, 1e-9)
  assert(m.s > 3 * flat.length and not m.autoBrake)
  near(m.stoppingDistance, m.v ^ 2 / (2 * 0.87), 1e-8)
  m.notch = -5
  local start = m.s
  for _ = 1, 60 * fps do m:update(1 / fps, flat) end
  assert(m.v == 0)
  near(m.s - start, (160 / 3.6) ^ 2 / (2 * 1.22), 0.001)
  return m.s
end
local baseline = drive(120)
for _, fps in ipairs({24, 30, 59, 60, 144, 240}) do
  near(drive(fps), baseline, 1e-8)
end

for _, slope in ipairs({-0.03, 0.03}) do
  local hill = route(4000, false, function(s) return slope * s end)
  local m = Motion.new(hill)
  m:update(10, hill)
  assert(m.v == 0 and m.s == 90, 'hold at rest')
  m.notch = 4
  m:update(1, hill)
  near(m.v, 1.18 - 9.81 * slope, 1e-9)
  m.notch = 0
  m:update(1, hill)
  near(m.v, 1.16 - 2 * 9.81 * slope, 1e-9)
  m.notch = -5
  m:update(5, hill)
  m.notch = 0
  m:update(5, hill)
  assert(m.v == 0, 'stationary hold after braking')
end

local function endStop(line)
  local m = Motion.new(line)
  m.notch = 4
  near(m.remaining, line.length - 100, 1e-8)
  for _ = 1, 150 * 60 do
    m:update(1 / 60, line)
    if m.autoBrake then break end
  end
  assert(m.autoBrake and m.v > 0)
  local trigger = m.s
  m:update(100, line)
  assert(m.v == 0 and m.remaining > 0 and m.remaining < 3)
  near(m.s + m.remaining, line.length - 10, 1e-8)
  local stopped = m.s
  m:update(10, line)
  assert(m.s == stopped and m.autoBrake, 'auto brake must hold despite power')
  return trigger
end
local drag = endStop(route(2468.8, false))
local downhill = endStop(route(2468.8, false, function(s)
  return -0.05 * math.max(0, s - 1600)
end))
assert(downhill < drag - 200, 'anticipate downhill beyond the braking point')

-- Even a physically impossible initial state must not send the nose off the line.
local short = route(110, false)
train = Motion.new(short)
train.v, train.notch = 40, 4
train:update(1, short)
assert(train.s == 100 and train.v == 0 and train.remaining == 0 and train.autoBrake)
assert(not pcall(Motion.new, route(100, false)))
-- Between fixed steps, motion must still progress at render rate.
local fast = Motion.new(flat)
fast.v = 25
fast:update(1/120, flat)
local last = fast:renderStation()
for _ = 1, 2100 do
  fast:update(1/700, flat)
  local position = fast:renderStation()
  near(position-last, fast.v/700, 0.000001)
  last = position
end
fast:update(0, flat)
assert(fast:renderStation() == last)
print('Motion tests passed')
