-- One-way contacts. CSP moves the object that was hit. The train's pose
-- and speed come exclusively from its own motion and articulation solvers.
local Collision = {}
Collision.__index = Collision

local function shapes(train, i)
  local span, setback = train.spans[i], train.setback
  -- Both end cars have their local +Z pointing out towards their cab.
  local cab = i == 1 or i == 4
  local boxes = {}
  local function box(width, low, high, back, front)
    boxes[#boxes+1] = physics.Collider.Box(vec3(width, high-low, front-back),
      vec3(0, (high+low)/2, (front+back)/2))
  end
  box(2.8, 0.20, 3.88, -span+setback, cab and 0 or -setback)
  -- The narrower gangway halves overlap through the shared pivot. At
  -- 39.25 degrees the outer edge needs 1.16 * tan(39.25/2) = 0.41 m.
  box(2.32, 0.20, 3.68, -span-0.5, -span+setback)
  if cab then
    -- A single flat contact face prevents the coupler catching a car
    -- under its roof and forcing it down through the road.
    box(2.7, 0.05, 3.68, 0, 4.30)
  else
    box(2.32, 0.20, 3.68, -setback, 0.5)
  end
  return boxes
end

-- A parked AC car applies brakes continuously. At a sustained frontal
-- contact the solver can wedge it beneath the train. Give the car enough
-- outward velocity to clear the nose while preserving lateral motion.
local function push(self, node, index)
  if not self.active or not index or index < 0 or not self.velocity then return end
  local car = ac.getCar(index)
  local forward, up = node:getLook(), node:getUp()
  if not car or (car.position-node:getPosition()):dot(forward) < 3 then return end
  local speed = self.velocity:dot(forward)
  if speed <= 0.1 then return end
  local v = car.velocity
  local extra = speed*1.15 - v:dot(forward)
  if extra > 0 then
    physics.setCarVelocity(index, v + forward*extra - up*math.min(0,v:dot(up)))
  end
end

-- A tightly queued field can pinch a car between the moving nose and
-- the next row. Deflect it toward the nearer side on actual contact.
-- Limit extreme solver impulses briefly, only on cars the train touched.
local function gridContact(self, node, i, index)
  if not self.active or not index or index < 0 or not self.velocity then return end
  local car = ac.getCar(index)
  if not car or car.isInPitlane then return end
  local f, u = node:getLook(), node:getUp()
  local side = u:cross(f,vec3()):normalize()
  local delta = car.position-node:getPosition()
  local lateral = delta:dot(side)
  local outward = lateral < 0 and side*(-1) or side
  local speed, v = self.velocity:dot(f), car.velocity
  self.contacts[index] = 0.35
  if i == 1 and delta:dot(f) > 3 and speed > 0.1 then
    v = v + f*math.max(0, speed*1.03-v:dot(f))
    v = v + outward*math.max(0, speed*0.26-v:dot(outward))
  else
    v = v + outward*math.max(0, 3-v:dot(outward))
  end
  physics.setCarVelocity(index, v-u*v:dot(u))
end

local function settle(self, dt)
  for index, left in pairs(self.contacts) do
    local car = ac.getCar(index)
    if not car or car.isInPitlane or left <= dt then
      self.contacts[index] = nil
    else
      self.contacts[index] = left-dt
      local v = car.velocity
      local sq = v.x*v.x+v.z*v.z
      if sq > 55*55 or math.abs(v.y) > 4 then
        local scale = sq > 55*55 and 55/math.sqrt(sq) or 1
        physics.setCarVelocity(index, vec3(v.x*scale,math.max(-4,math.min(4,v.y)),v.z*scale))
      end
    end
  end
end

local function build(self, train)
  assert(physics and physics.allowed and physics.allowed(), 'CSP physics access unavailable')
  assert(physics.RigidBody and physics.Collider and physics.Collider.Box, 'CSP colliders unavailable')
  for i = 1, 4 do
    -- Keep proxies out of the world until their first valid transform.
    local body = assert(physics.RigidBody(shapes(train, i), 32000, vec3(), true, false),
      'Cannot create carriage collider')
    self.bodies[i] = body
    if self.contacts and body.onCollision and physics.setCarVelocity then
      body:onCollision(function(index) gridContact(self, train.bodies[i], i, index) end)
    elseif i == 1 and body.onCollision and physics.setCarVelocity then
      body:onCollision(function(index) push(self, train.bodies[1], index) end)
    end
    body:setSemiDynamic(true, false) -- never switch to free dynamics on contact
  end
end

function Collision.new(train, race)
  local self = setmetatable({bodies = {}, last = {}, contacts = race and {} or nil, zero = vec3()}, Collision)
  local ok, err = pcall(build, self, train)
  if ok then return self end
  self:dispose()
  return nil, tostring(err)
end

function Collision:update(train, dt, reset)
  local estimate = self.active and not reset and dt > 0 and dt <= 0.25
  if self.contacts then
    if reset then self.contacts = {} elseif estimate then settle(self,dt) end
  end
  for i, body in ipairs(self.bodies) do
    local node = train.bodies[i]
    local pos = node:getPosition()
    body:setTransformation(node:getTransformationRaw(), estimate or false)
    if estimate then
      -- CSP estimates at physics rate, which undershoots at high render FPS.
      local velocity = (pos-self.last[i])*(1/dt)
      if i == 1 then self.velocity = velocity end
      body:setVelocity(velocity)
    else
      -- A reset is a teleport. Never transfer the jump as an impulse.
      self.velocity = nil
      body:setVelocity(self.zero)
      body:setAngularVelocity(self.zero)
    end
    self.last[i] = pos
    if not self.active then body:setInWorld(true) end
  end
  self.active = true
end

function Collision:dispose()
  for i = #self.bodies, 1, -1 do
    local body = self.bodies[i]
    self.bodies[i] = nil
    pcall(function() body:dispose() end)
  end
  self.active = false
end

return Collision
