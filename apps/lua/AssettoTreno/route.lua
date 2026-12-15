-- One metre-based polyline for the track mesh, bogies and cab.
local Route = {}
Route.__index = Route

-- Little-endian AC v7. LuaJIT does not have string.unpack and CSP restricts FFI.
local function word(data, i)
  local a, b, c, d = data:byte(i, i + 3)
  return a + 256 * (b + 256 * (c + 256 * d))
end

local function float(data, i)
  local bits = word(data, i)
  local exponent = math.floor(bits / 8388608) % 256
  assert(exponent < 255, 'Invalid AI coordinate')
  local mantissa = bits % 8388608
  if exponent > 0 then mantissa = mantissa + 8388608 end
  local value = mantissa * 2 ^ (math.max(1, exponent) - 150)
  return bits >= 2147483648 and -value or value
end

local function readLine()
  local points = {}
  local path = ac.getFolder(ac.FolderID.CurrentTrackLayout) .. '/ai/fast_lane.ai'
  local ok, data = pcall(io.load, path)
  if ok and data then
    assert(#data >= 16 and word(data, 1) == 7, 'Expected a v7 fast_lane.ai')
    local count = word(data, 5)
    assert(count >= 3 and count <= 200000 and #data >= 16 + 20 * count,
      'Invalid fast_lane.ai point list')
    -- Each record ends with cumulative length and a driving-hints index. Recompute
    -- distances after projecting onto the road, and ignore the car driving hints.
    for i = 1, count do
      local k = 17 + 20 * (i - 1)
      points[i] = vec3(float(data, k), float(data, k + 4), float(data, k + 8))
    end
    return points, 'fast_lane.ai'
  end

  assert(ac.hasTrackSpline(), 'No racing line for this layout')
  local n = math.ceil(ac.getSim().trackLengthM)
  assert(n >= 3 and n <= 200000, 'Invalid CSP spline length')
  -- Avoid u=1 wrapping to u=0 on a point-to-point course.
  for i = 0, n do
    points[i + 1] = ac.trackProgressToWorldCoordinate(math.min(i / n, 0.9999999), true)
  end
  return points, 'CSP'
end

local function direction(a, b)
  return (b - a):normalize()
end

function Route.build()
  local p, source = readLine()
  local normals, down = {}, vec3(0, -1, 0)
  for i, point in ipairs(p) do
    local origin = vec3(point.x, point.y + 1, point.z)
    local up = vec3()
    local hit = physics.raycastTrack(origin, down, 3, nil, up)
    if not (hit >= 0 and hit <= 3 and up.y > 0.5) then
      error('Road surface missing at AI point ' .. i)
    end
    point.y, normals[i] = origin.y - hit, up
  end

  -- The file usually omits the closing segment. Require matching headings
  -- as well as proximity, so a nearby return lane is not joined to the start.
  local n = #p
  if p[n]:distance(p[1]) < 0.01 then n = n - 1 end
  assert(n >= 3, 'AI line is too short')
  local first, last = direction(p[1], p[2]), direction(p[n - 1], p[n])
  local gap = p[n]:distance(p[1])
  local seam = direction(p[n], p[1])
  local loop = gap <= math.min(8, p[1]:distance(p[2]) + p[n]:distance(p[n - 1]))
    and first:dot(last) > 0.9 and first:dot(seam) > 0.8 and last:dot(seam) > 0.8
  p[n + 1] = loop and p[1] or nil

  local distances, forwards, ups = {0}, {}, {}
  for i = 2, #p do
    local ds = p[i]:distance(p[i - 1])
    if not (ds > 0.001 and ds < 12 and math.abs(p[i].y - p[i - 1].y) < 0.5 * ds) then
      error('Broken racing line at AI point ' .. i)
    end
    distances[i] = distances[i - 1] + ds
  end
  for i = 1, n do
    local prev = i > 1 and i - 1 or (loop and n or 1)
    local next = i < n and i + 1 or (loop and 1 or n)
    if p[prev]:distance(p[next]) < 0.001 then
      error('AI line doubles back at point ' .. i)
    end
    forwards[i] = direction(p[prev], p[next])
    ups[i] = (normals[prev] + normals[i] * 2 + normals[next]):normalize()
  end
  if loop then forwards[n + 1], ups[n + 1] = forwards[1], ups[1] end
  return setmetatable({points = p, distances = distances, forwards = forwards,
    ups = ups, length = distances[#p], loop = loop, source = source}, Route)
end

local function locate(route, s)
  local d = route.distances
  s = route.loop and s % route.length or math.max(0, math.min(route.length, s))
  local i, j = 1, #d
  while j > i + 1 do
    local m = math.floor((i + j) / 2)
    if d[m] <= s then i = m else j = m end
  end
  return i, (s - d[i]) / (d[j] - d[i])
end

local function interpolate(values, i, t)
  return values[i] + (values[i + 1] - values[i]) * t
end

function Route:sample(s)
  local i, t = locate(self, s)
  local forward = interpolate(self.forwards, i, t):normalize()
  local up = interpolate(self.ups, i, t)
  up = (up - forward * up:dot(forward)):normalize()
  return interpolate(self.points, i, t), forward, up
end

-- Walk backwards to the first segment leaving the front pivot's sphere.
-- Solve that segment analytically so rigid bodies keep their pivot spacing.
function Route:behind(s, span)
  assert(span > 0 and span <= self.length
    and (self.loop or (s >= 0 and s <= self.length)), 'Invalid pivot')
  local i, t = locate(self, s)
  local front = interpolate(self.points, i, t)
  local current, walked = front, 0
  while i > 0 and walked <= span * 2 do
    local back = self.points[i]
    if back:distance(front) >= span then
      local delta = current - front
      local b = delta:dot(direction(current, back))
      local offset = math.sqrt(math.max(0, b*b + span*span - delta:dot(delta))) - b
      if walked + offset > 2 * span then break end  -- do not skip across a hairpin
      return s - walked - offset
    end
    walked = walked + current:distance(back)
    current, i = back, i - 1
    if i == 0 and self.loop then i = #self.points - 1 end
  end
  error('Cannot fit bogie spacing near ' .. math.floor(s) .. ' m')
end

return Route
