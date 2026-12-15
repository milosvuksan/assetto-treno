local Mesh = require('mesh')
local Rails = {}
Rails.__index = Rails

-- Rail head width 70 mm, clear gauge 1435 mm. Adjacent chunks share end positions.
local offset = (1.435 + 0.07) / 2
local function railTop(route, s)
  local p, f, u = route:sample(s)
  local side = u:cross(f, vec3()):normalize()
  return p + u*0.15, side, u
end

-- The rail mesh is piecewise linear even where the road changes banking.
-- Align each wheelset to that mesh, independently of its bogie pivot.
function Rails:axleFrame(s)
  local step = self.step
  local a = math.floor(s/step)*step
  local t = (s-a)/step
  local p0, x0 = railTop(self.route, a)
  local p1, x1 = railTop(self.route, a+step)
  local side = (x0 + (x1-x0)*t):normalize()
  local up = (p1-p0):cross(side):normalize()
  local forward = side:cross(up):normalize()
  return p0 + (p1-p0)*t - up*0.15, forward, up
end

local function section(route, s)
  local p, side, u = railTop(route, s)
  local row = {}
  for i = 1, 2 do
    local base = p + side * (i == 1 and -offset or offset)
    local edge = side * 0.035
    row[i] = {base-edge-u*0.09, base+edge-u*0.09, base+edge, base-edge}
  end
  return row
end

local function chunk(self, index)
  local parent, route, size = self.parent, self.route, self.size
  local name = 'Rail' .. index
  local node = Mesh.node(parent, name)
  local builder = Mesh.new()
  local count, step = self.rows, self.step
  local first = index * size
  local prev = section(route, first)
  for i = 1, count do
    local p, f, u = route:sample(first + (i-0.5)*step)
    builder:beam(p + u*0.033, u:cross(f, vec3()):normalize()*1.24,
      u*0.033, f*0.115, '73685E')
    local curr = section(route, first + i*step)
    for j = 1, 2 do
      local a, b = prev[j], curr[j]
      builder:quad(a[4], b[4], b[3], a[3], 'C4C8CE')
      builder:quad(a[1], b[1], b[4], a[4], '57453A')
      builder:quad(a[2], a[3], b[3], b[2], '57453A')
    end
    prev = curr
  end
  builder:build(node, name)
  return node
end

function Rails.new(parent, route)
  local count = math.ceil(route.length / 80)
  local size = route.length / count
  local rows = math.ceil(size / 0.68)
  local self = setmetatable({parent = parent, route = route, count = count,
    size = size, rows = rows, step = size/rows, nodes = {}}, Rails)
  -- Build normal circuits once. Avoid creating thousands of vertices at
  -- 80 m boundaries during driving. Keep bounded streaming for long routes.
  if count <= 150 then
    self.cache = {}
    for i = 0, count - 1 do
      local node = chunk(self, i)
      node:setVisible(false)
      self.cache[i] = node
    end
  end
  return self
end

-- Cover the entire train immediately after a reset, then stream distant sections.
local order = {0, -1, 1, -2, 2, 3, 4, 5, 6, 7, 8}
function Rails:update(s)
  local center = math.floor(s / self.size)
  if self.loaded == center then return end
  local wanted, missing = {}, nil
  for _, delta in ipairs(order) do
    local i = center + delta
    if self.route.loop then i = i % self.count end
    if i >= 0 and i < self.count then
      wanted[i] = true
      if not self.nodes[i] then
        if self.cache then
          self.nodes[i] = self.cache[i]
          self.nodes[i]:setVisible(true)
        elseif delta >= -1 and delta <= 1 then
          self.nodes[i] = chunk(self, i)
        elseif not missing then
          missing = i
        end
      end
    end
  end
  for i, node in pairs(self.nodes) do
    if not wanted[i] then
      if self.cache then node:setVisible(false) else node:dispose() end
      self.nodes[i] = nil
    end
  end
  if missing then
    self.nodes[missing] = chunk(self, missing)
  else
    self.loaded = center
  end
end

return Rails
