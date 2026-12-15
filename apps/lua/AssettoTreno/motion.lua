-- Forward-only FLIRT 3 prototype. SI units, provisional values in docs/feasibility.md.
local Motion = {}
Motion.__index = Motion

local hz = 120
local mass, force, power, topSpeed = 128000, 200000, 2600000, 160 / 3.6
local drag, service, emergency = 0.02, 0.85, 1.2
local start, span, reserve = 90, 68.5, 10

-- Averaging the slope across the train avoids reacting to individual bumps.
local function gravity(route, s)
  local frontY = route:sample(s).y
  local rearY = route:sample(s - span).y
  return 9.81 * (frontY - rearY) / span
end

-- Integrate full-service stopping work per kg backwards from the stopping point.
-- A downhill section can consume braking room before the train reaches the crest.
local function brakeProfile(route, finish)
  local count = math.ceil((finish - start) / 5)
  local spacing = (finish - start) / count
  local work = {[0] = 0}
  for i = 1, count do
    local decel = drag + service + gravity(route, finish - (i - 0.5) * spacing)
    work[i] = math.max(0, work[i - 1] + decel * spacing)
  end
  return function(remaining)
    local x = math.min(count, remaining / spacing)
    local i = math.min(count - 1, math.floor(x))
    return work[i] + (work[i + 1] - work[i]) * (x - i)
  end
end

function Motion.new(route)
  local self = setmetatable({
    s = start, previous = start, v = 0, notch = 0, autoBrake = false, stoppingDistance = 0, ticks = 0
  }, Motion)
  if not route.loop then
    self.finish = route.length - reserve
    assert(self.finish > start, 'Open route too short for the train')
    self.remaining = self.finish - start
    self.brakingWork = brakeProfile(route, self.finish)
  end
  return self
end

local function step(self, route)
  local v, notch = self.v, self.notch
  if self.finish then
    -- Leave a small margin for discrete steps. Latch until reset so a power
    -- command cannot relaunch the train after an automatic stop.
    local work = self.brakingWork(self.remaining)
    if v * v / 2 + 1 >= work then self.autoBrake = true end
    if self.autoBrake then
      notch = math.min(notch, v * v / 2 > work and -5 or -4)
    end
  end
  if v == 0 and notch <= 0 then return end

  local traction = math.min(1.2, force / mass, power / (mass * math.max(v, 0.1)))
  local drive = math.max(notch, 0) / 4 * traction
  local brake = notch == -5 and emergency or math.max(-notch, 0) / 4 * service
  local a = drive - brake - drag - gravity(route, self.s)
  self.v = math.max(0, math.min(topSpeed, v + a / hz))
  self.s = self.s + (v + self.v) / (2 * hz)
  if self.finish then
    if self.s >= self.finish then
      self.s, self.v, self.autoBrake = self.finish, 0, true
    end
    self.remaining = self.finish - self.s
  end
end

function Motion:update(dt, route)
  if dt <= 0 then return end
  self.ticks = self.ticks + dt * hz
  local count = math.floor(self.ticks + 1e-9)
  self.ticks = self.ticks - count
  for _ = 1, count do
    self.previous = self.s
    step(self, route)
  end
  -- HUD reference for level track at full service brake.
  self.stoppingDistance = self.v * self.v / (2 * (service + drag))
end

-- Render the last complete interval one physics tick behind. Interpolate
-- distance only, then solve the whole train and camera at the same station.
function Motion:renderStation()
  return self.previous + (self.s - self.previous) * self.ticks
end

return Motion
