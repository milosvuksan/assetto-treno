-- Original low-poly study of the first Serbian 413/417 series. All dimensions
-- in metres, road at y=0. Estimated pivot spacing plus 2 x 4.3 m = 77.10 m.
local Train = {}
Train.__index = Train
local spans = {17.75, 16.50, 16.50, 17.75}
Train.spans = spans
local red, blue, white, light = 'DD2336', '155198', 'E6ECF1', 'FFF5CB'
local glass, dark, steel, roof = '20394E', '101A26', '566674', 'A4B1BA'
local sides = {-1, 1}

-- Compact enamel fleet numbers on the headboard, 413 031 and 413 032.
local function fleetNumber(m, lead)
  local digits = {['0']='abcdef', ['1']='bc', ['2']='abged', ['3']='abgcd', ['4']='fgbc'}
  local number = lead and '413 031' or '413 032'
  for i = 1, #number do
    local x = (i-4)*0.133
    local segments = digits[number:sub(i,i)] or ''
    for k = 1, #segments do
      local id = segments:byte(k)-96
      local dx = ({0,1,1,0,-1,-1,0})[id]
      local dy = ({2,1,-1,-2,-1,1,0})[id]
      m:box(x+dx*0.043, 3.63+dy*0.043, 2.570,
        dx == 0 and 0.098 or 0.022, dx == 0 and 0.022 or 0.09, 0.01, light)
    end
  end
end

-- Streamlined nose. Each row defines height, half-width, depth to front
-- corner and depth to the chamfered face. The open front window looks onto
-- a dark cab back wall, so the driver's view needs no glass shader.
local function nose(m, lead)
  local function row(y, w, corner, z)
    return {vec3(-w,y,0), vec3(-w,y,corner), vec3(-w*0.76,y,z),
      vec3(w*0.76,y,z), vec3(w,y,corner), vec3(w,y,0)}
  end
  local function band(a, b, paint, window)
    for i = 1, 5 do
      if not (window and lead and i == 3) then
        m:quad(a[i], a[i+1], b[i+1], b[i], paint)
      end
    end
  end
  local skirt = row(0.54, 1.18, 3.03, 3.50)
  local lower = row(1.07, 1.38, 3.28, 3.84)
  local bumper = row(1.49, 1.41, 3.41, 3.91)
  local sill = row(2.06, 1.41, 3.16, 3.64)
  local brow = row(3.53, 1.35, 2.16, 2.55)
  local top = row(3.89, 1.25, 1.95, 2.28)
  band(skirt, lower, dark)
  band(lower, bumper, red)
  band(bumper, sill, red)
  band(sill, brow, glass, true)
  band(brow, top, red)
  m:quad(top[1],top[2],top[3],top[4],red)
  m:quad(top[1],top[4],top[5],top[6],red)
  m:quad(skirt[4],skirt[3],skirt[2],skirt[1],steel)
  m:quad(skirt[6],skirt[5],skirt[4],skirt[1],steel)
  -- Keep the angular nose closed at the junction with the wider body.
  for _, side in ipairs(sides) do
    m:box(1.36*side, 2.30, 0.04, 0.10, 2.66, 0.12, red)
    m:box(0.89*side, 1.37, 3.897, 0.79, 0.045, 0.065, white)
  end
  m:box(0, 2.78, 0.08, 2.78, 1.78, 0.16, dark)
  m:box(0, 3.63, 2.42, 1.87, 0.26, 0.28, dark)
  fleetNumber(m, lead)
  m:box(0, 3.82, 2.38, 0.31, 0.085, 0.12, lead and light or red)
  m:box(0, 1.14, 3.83, 0.85, 0.59, 0.22, dark)
  m:box(0, 1.06, 4.07, 0.37, 0.30, 0.46, steel)
  for _, side in ipairs(sides) do
    m:box(side*0.77, 1.64, 3.79, 0.45, 0.26, 0.19, dark)
    m:box(side*0.77, 1.65, 3.89, 0.34, 0.11, 0.03, lead and light or red)
    m:box(side*1.35, 2.77, 0.54, 0.13, 1.55, 0.13, red)
  end
  -- Cab desk, recessed instrument panels and contrasting handle knobs.
  m:box(0, 1.55, 2.86, 2.58, 1.07, 1.33, dark)
  m:box(0, 2.11, 2.84, 2.56, 0.10, 1.30, steel)
  for _, side in ipairs(sides) do
    m:box(side*0.36, 2.19, 2.95, 0.68, 0.31, 0.19, dark)
    m:box(side*0.36, 2.21, 2.84, 0.58, 0.20, 0.04, glass)
    m:box(side*0.75, 2.24, 2.55, 0.04, 0.17, 0.04, dark)
    m:box(side*0.75, 2.34, 2.55, 0.12, 0.07, 0.11, side == 1 and red or dark)
  end
end

-- Five-column lettering on both lower side panels. Draw horizontal runs
-- as faces so the prototype has no external font or texture dependencies.
local letters = {
  S={15,16,16,14,1,1,30}, R={30,17,17,30,20,18,17},
  B={30,17,17,30,17,17,30}, I={14,4,4,4,4,4,14},
  J={7,2,2,2,2,18,12}, A={14,17,17,31,17,17,17},
  V={17,17,17,17,17,10,4}, O={14,17,17,17,17,17,14},
  Z={31,1,2,4,8,16,31}
}
local function wordmark(m, side, z)
  local label = 'SRBIJAVOZ'
  local function point(u, v) return vec3(side*1.411, 1.38-v*0.047, z-side*(u-26.5)*0.047) end
  for i = 1, #label do
    for y, row in ipairs(letters[label:sub(i,i)]) do
      local start
      for j = 0, 5 do
        local x = (i-1)*6+j
        if j < 5 and math.floor(row / 2^(4-j)) % 2 == 1 then
          start = start or x
        elseif start then
          m:quad(point(start,y-1),point(start,y),point(x,y),point(x,y-1),white)
          start = nil
        end
      end
    end
  end
end

-- At Monza the adjacent bodies yaw by up to 39.3 degrees. Leave more
-- than half-width * tan(yaw / 2) clear on each side of a shared pivot.
local setback = 0.62
Train.setback = setback
local function body(m, index)
  local cab = index == 1 or index == 4
  local back, front = -spans[index]+setback, cab and 0 or -setback
  local z, length = (back+front)/2, front-back
  m:box(0, 0.67, z, 2.46, 0.34, length, dark)
  m:box(0, 1.19, z, 2.80, 0.70, length, red)
  m:box(0, 1.59, z, 2.80, 0.10, length, white)
  m:box(0, 2.48, z, 2.80, 1.68, length, blue)
  m:box(0, 3.49, z, 2.80, 0.34, length, red)
  m:box(0, 3.77, z, 2.50, 0.22, length, roof)
  for _, side in ipairs(sides) do
    wordmark(m, side, z+4.1)
    local x = side*1.40
    local a, b = vec3(x,3.66,back), vec3(x,3.66,front)
    local c, d = vec3(side*1.25,3.88,front), vec3(side*1.25,3.88,back)
    if side == 1 then m:quad(d,c,b,a,red) else m:quad(a,b,c,d,red) end
    -- One pair of sliding doors per side, four pairs over the full set.
    m:box(x, 2.01, z, 0.02, 2.52, 1.53, dark)
    m:box(side*1.32, 0.72, z, 0.31, 0.06, 1.52, roof)
    for _, dir in ipairs(sides) do
      local door = z + dir*0.37
      m:box(x, 2.01, door, 0.03, 2.44, 0.70, blue)
      m:box(x, 2.29, door, 0.04, 1.34, 0.50, glass)
      for j = 1, 4 do
        local p = z + dir*(1.13 + (j-0.5)*(length/2-1.42)/4)
        local width = (length/2-1.42)/4-0.14
        m:box(x, 2.47, p, 0.012, 1.23, width, dark)
        m:box(x, 2.47, p, 0.02, 1.11, width-0.105, glass)
        m:box(x, 2.84, p, 0.025, 0.045, width-0.10, dark)
      end
    end
  end
  -- Roof-mounted equipment and ventilation louvres.
  for _, dir in ipairs(sides) do
    local p = z + dir*4.72
    m:box(0, 4.03, p, 1.98, 0.30, 4.68, steel)
    m:box(0, 4.20, p, 1.96, 0.05, 4.64, roof)
    for j = -4, 4 do
      m:box(0, 4.23, p+j*0.20, 1.61, 0.02, 0.10, steel)
    end
  end
  if index == 2 then
    for _, side in ipairs(sides) do
      m:box(0.47*side, 4.09, z, 0.08, 0.08, 3.46, dark)
      m:box(0.31*side, 4.26, z, 0.08, 0.08, 3.46, dark)
    end
    m:box(0, 4.18, z-1.73, 1.02, 0.24, 0.11, dark)
    m:box(0, 4.38, z+1.73, 1.90, 0.17, 0.12, steel)
  end
  if cab then nose(m, index == 1) end
end

local function axle(m, powered)
  local r = powered and 0.46 or 0.38
  m:box(0, 0.15+r, 0, 1.95, 0.19, 0.19, steel)
  for _, side in ipairs(sides) do
    local function wheel(x, angle, radius)
      return vec3(x*side, 0.15+r-radius*math.cos(angle), radius*math.sin(angle))
    end
    -- Centre the 150 mm tread on the rail and keep a bottom vertex exactly
    -- at contact height. The recessed faces are visible from the wheel camera.
    local outer, inner = 0.8275, 0.6775
    local angle = math.pi/16*side
    for i = 0, 31 do
      local a, b = i*angle, (i+1)*angle
      m:quad(wheel(outer,a,r), wheel(outer,b,r), wheel(inner,b,r), wheel(inner,a,r), steel)
      m:quad(wheel(outer,a,r), wheel(outer,a,r-0.045),
        wheel(outer,b,r-0.045), wheel(outer,b,r), steel)
      m:quad(wheel(outer,a,r-0.045), wheel(outer-0.03,a,0.11),
        wheel(outer-0.03,b,0.11), wheel(outer,b,r-0.045), dark)
      m:quad(wheel(outer-0.03,a,0.11), wheel(0.91,a,0.10),
        wheel(0.91,b,0.10), wheel(outer-0.03,b,0.11), steel)
      if i%2 == 1 and i < 30 then
        m:quad(wheel(inner,0,r), wheel(inner,a,r), wheel(inner,b,r), wheel(inner,b+angle,r), dark)
      end
    end
  end
end

local function bogie(m)
  m:box(0, 0.66, 0, 1.27, 0.42, 3.12, dark)
end

-- Overlapping folds follow the two body ends, independent of bogie yaw.
-- Each fold fans around the shared pivot as the outside of a bend opens.
local folds = 9
local function fold(m)
  m:box(0, 2.21, 0, 2.23, 2.87, 0.32, dark)
  m:box(0, 2.21, 0, 2.36, 2.95, 0.055, steel)
end

function Train.new(parent, Mesh, rails)
  local self = setmetatable({bodies = {}, bogies = {}, axles = {}, joints = {}, rails = rails}, Train)
  local function build(name, create, arg)
    local node, m = Mesh.node(parent, name), Mesh.new()
    create(m, arg)
    m:build(node, name)
    return node
  end
  for i = 1, 4 do self.bodies[i] = build('Body'..i, body, i) end
  for i = 1, 5 do
    local powered = i == 1 or i == 5
    self.bogies[i] = build('Bogie'..i, bogie)
    if not powered then
      local joint = {}
      self.joints[i] = joint
      for k = 1, folds do joint[k] = build('Joint'..i..'_'..k, fold) end
    end
    for j = 2*i-1, 2*i do self.axles[j] = build('Axle'..j, axle, powered) end
  end
  return self
end

function Train:update(route, s)
  local previous, previousUp, lastForward, lastNormal
  for i = 1, 5 do
    if i > 1 then s = route:behind(s, spans[i-1]) end
    local p, look, up = route:sample(s)
    self.bogies[i]:setPosition(p)
    self.bogies[i]:setOrientation(look, up)
    -- Each bogie carries two axles. Let the wheelsets follow the grade and
    -- bank at their own stations while the car bodies retain rigid spans.
    local halfBase = (i == 1 or i == 5) and 1.25 or 1.35
    for j = 2*i-1, 2*i do
      local pos, f, u = self.rails:axleFrame(s + (j == 2*i and halfBase or -halfBase))
      self.axles[j]:setPosition(pos)
      self.axles[j]:setOrientation(f, u)
    end
    if previous then
      -- Reverse the last car so it can reuse the front cab geometry.
      local origin = i == 5 and p or previous
      local forward = (i == 5 and p-previous or previous-p):normalize()
      local normal = previousUp + up
      normal = (normal-forward*normal:dot(forward)):normalize()
      self.bodies[i-1]:setPosition(origin)
      self.bodies[i-1]:setOrientation(forward, normal)
      local heading = i == 5 and forward * -1 or forward
      if lastForward then
        local start = previous + lastForward*setback
        local delta = (previous - heading*setback) - start
        for k, node in ipairs(self.joints[i-1]) do
          local t = (k-0.5)/folds
          local f = (lastForward + (heading-lastForward)*t):normalize()
          local u = lastNormal + (normal-lastNormal)*t
          node:setPosition(start + delta*t)
          node:setOrientation(f, (u-f*u:dot(f)):normalize())
        end
      end
      lastForward, lastNormal = heading, normal
      if i == 2 then
        self.eye = origin + forward*1.70 + normal*2.90
        self.look = (forward-normal*0.105):normalize()
        self.up = (normal+forward*0.105):normalize()
      end
    end
    previous, previousUp = p, up
  end
end

function Train:cab()
  return self.eye, self.look, self.up
end

return Train
