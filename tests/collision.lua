-- Verify the CSP contract. Actual contact response requires a live session.
dofile('tests/vector.lua')
local Collision = dofile('apps/lua/AssettoTreno/collision.lua')
local Train = dofile('apps/lua/AssettoTreno/train.lua')
local train = setmetatable({bodies = {}}, Train)
for i = 1, 4 do
  train.bodies[i] = {x = i, getPosition = function(self) return vec3(self.x,0,0) end, pose = {i}, getTransformationRaw = function(self) return self.pose end}
end

local created, disposed, failAt = 0, 0
local Body = {}
Body.__index = Body
function Body:onCollision(fn) self.hit = fn end
function Body:setSemiDynamic(active, release)
  if self.id == failAt then error('setup failed') end
  assert(active and release == false)
  self.locked = true
end
function Body:setTransformation(pose, estimate)
  assert(self.locked and not self.disposed)
  self.pose, self.estimate = pose, estimate
end
function Body:setVelocity(v) self.velocity = v end
function Body:setAngularVelocity(v) self.angular = v end
function Body:setInWorld(value)
  assert(self.pose and value and not self.active)
  self.active = true
end
function Body:dispose()
  self.disposed = true
  disposed = disposed + 1
end

physics = {allowed = function() return true end}
assert(not Collision.new(train))
physics.Collider = {Box = function(size, offset)
  assert(size.x > 0 and size.y > 0 and size.z > 0)
  return {lo = offset.z - size.z/2, hi = offset.z + size.z/2}
end}
physics.RigidBody = function(boxes, mass, cog, semi, inWorld)
  assert(semi and not inWorld and mass > 0)
  created = created + 1
  return setmetatable({boxes = boxes, id = created}, Body)
end
physics.allowed = function() return false end
assert(not Collision.new(train) and created == 0)
physics.allowed = function() return true end
failAt = 3
local unavailable, reason = Collision.new(train)
assert(not unavailable and reason:find('setup failed') and disposed == 3)

local car = {position=vec3(), velocity=vec3(3,-2,-6)}
local pushed
ac = {getCar=function(i) assert(i==0) return car end}
physics.setCarVelocity = function(i, v) assert(i==0) pushed=v end
train.bodies[1].getLook = function() return vec3(1,0,0) end
train.bodies[1].getUp = function() return vec3(0,1,0) end
local proxies = assert(Collision.new(train))
assert(#proxies.bodies == 4)
for i, body in ipairs(proxies.bodies) do
  assert(body.locked and not body.active)
  local boxes = body.boxes
  table.sort(boxes, function(a,b) return a.lo < b.lo end)
  assert(boxes[1].lo <= -train.spans[i]-1.16*math.tan(math.rad(39.25/2)))
  for k = 2, #boxes do assert(boxes[k].lo <= boxes[k-1].hi+1e-6) end
  assert(math.abs(boxes[#boxes].hi - ((i == 1 or i == 4) and 4.3 or 0.5)) < 1e-6)
end

local function update(dt, reset, estimate)
  for i, body in ipairs(proxies.bodies) do
    body.pose, body.velocity, body.angular = {}, vec3(5,0,0), vec3(0,3,0)
    train.bodies[i].pose = {i}
    train.bodies[i].x = train.bodies[i].x + (reset and 100 or 18*dt)
  end
  proxies:update(train, dt, reset)
  for i, body in ipairs(proxies.bodies) do
    assert(body.pose == train.bodies[i].pose and body.pose[1] == i)
    assert(body.active and body.estimate == estimate)
    if estimate then
      assert(math.abs(body.velocity.x-18) < 1e-7)
    else
      assert(body.velocity:distance(vec3()) == 0 and body.angular:distance(vec3()) == 0)
    end
  end
end
update(1/60, false, false) -- first insertion
update(1/700, false, true)
local hit = proxies.bodies[1].hit
hit(nil)
hit(0) -- behind the cab
assert(not pushed)
car.position = train.bodies[1]:getPosition()+vec3(6,0,0)
hit(0)
assert(pushed:distance(vec3(20.7,0,-6))<1e-7)
pushed, car.velocity = nil, vec3(24,0,0)
hit(0) -- already moving away faster
assert(not pushed)
car.velocity = vec3()
update(0, false, false) -- paused
hit(0)
assert(not pushed)
update(1/60, false, true)
update(1/60, true, false) -- reset
proxies:dispose()
proxies:dispose()
hit(0)
assert(not pushed)
assert(disposed == created)
print('Collision setup, geometry, transform sync, reset and disposal passed')

-- A nose impact in a pack needs lateral separation as well as a push.
-- Only recently touched cars get a short correction for extreme impulses.
for i=2,4 do
  train.bodies[i].getLook = train.bodies[1].getLook
  train.bodies[i].getUp = train.bodies[1].getUp
end
local race = assert(Collision.new(train,true))
race:update(train,1/60,true)
train.bodies[1].x=train.bodies[1].x+40/60
race:update(train,1/60,false)
car.position=train.bodies[1]:getPosition()+vec3(6,0,0.3)
car.velocity=vec3(3,0,0)
race.bodies[1].hit(0)
assert(pushed:distance(vec3(41.2,0,10.4))<1e-6)
car.velocity=vec3(120,-20,0)
race:update(train,1/60,false)
assert(pushed:distance(vec3(55,-4,0))<1e-6)
pushed=nil
race:update(train,0.1,true)
race:update(train,0.1,false)
assert(not pushed)
car.isInPitlane=true
race.bodies[4].hit(0)
assert(not pushed)
race:dispose()
assert(disposed == created)
print('Grid contact, lateral deflection, speed limit and reset passed')
