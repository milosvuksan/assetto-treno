-- luajit tests/route.lua [path/to/assettocorsa/content/tracks]
local Route = dofile('apps/lua/AssettoTreno/route.lua')
dofile('tests/vector.lua')

local folder, sampler, rayMiss, data
ac = {
  FolderID = {CurrentTrackLayout = 1027},
  getFolder = function(id) assert(id == 1027); return folder or '' end,
  hasTrackSpline = function() return sampler ~= nil end,
  getSim = function() return {trackLengthM = 128} end,
  trackProgressToWorldCoordinate = function(u, linear) assert(linear); return sampler(u) end
}
function io.load(path)
  if not folder then return data end
  local f = assert(io.open(path, 'rb'))
  local bytes = f:read('*a')
  f:close()
  return bytes
end
-- Mock only the road contact. Real layouts below retain their recorded grades.
physics = {}
function physics.raycastTrack(origin, down, length, _, normal)
  assert(down.y == -1 and length == 3)
  normal.y, normal.z = 0.995, 0.1
  return rayMiss and -1 or 1.3
end
local function near(a, b)
  assert(math.abs(a - b) < 1e-5, ('%.9g ~= %.9g'):format(a, b))
end
local function check(route)
  for start = route.loop and -50 or 75, route.length, 7 do
    local s = start
    for _ = 1, 4 do
      local p, forward, up = route:sample(s)
      near(forward:dot(up), 0)
      near(forward:dot(forward), 1)
      near(up:dot(up), 1)
      local rear = route:behind(s, 16)
      assert(rear < s)
      near(p:distance(route:sample(rear)), 16)
      s = rear
    end
  end
end

assert(not pcall(Route.build))
data = string.char(7, 0, 0, 0, 4) .. string.rep('\0', 11)
assert(not pcall(Route.build))
data = nil
sampler = function(u) return vec3(128 * u, 0.3, 0) end
rayMiss = true
assert(not pcall(Route.build))
rayMiss = false
local line = Route.build()
assert(not line.loop and line.source == 'CSP')
local p, _, up = line:sample(10)
near(p.x, 10)
near(p.y, 0)
assert(up.z > 0.09)
near(line:sample(-1).x, 0)
near(line:sample(130).x, line.length)
assert(not pcall(line.behind, line, 1, 16))
check(line)
sampler = function(u)
  local a = u * 2 * math.pi
  return vec3(20 * math.sin(a), 0.3, 20 * math.cos(a))
end
local circle = Route.build()
assert(circle.loop and circle:behind(0, 16) < -16)
near(circle:sample(-1):distance(circle:sample(circle.length - 1)), 0)
assert(not pcall(circle.behind, circle, 0, 42))
check(circle)
print('Synthetic route checks passed')

if arg[1] then
  sampler = nil
  for _, spec in ipairs({
    {'ks_drag/drag2000', 2468.8, false}, {'monza', 5755.0, true},
    {'ks_monza66/road', 5755.2, true}, {'ks_monza66/full', 10013.8, true}
  }) do
    folder = arg[1] .. '/' .. spec[1]
    local route = Route.build()
    assert(route.source == 'fast_lane.ai' and route.loop == spec[3])
    assert(math.abs(route.length - spec[2]) < 0.051)
    check(route)
    print(('%s %.1f m passed'):format(spec[1], route.length))
  end
end
