-- Run the actual app against a circular racing line and mock CSP scene.
package.path = 'apps/lua/AssettoTreno/?.lua;' .. package.path
dofile('tests/vector.lua')
local function noop() end
local function identity(x) return x end
vec2, rgbm = identity, identity
render = {CullMode = {None = 2}}
local meshes, chunks, bodies, bogies = 0, 0, {}, {}
local node = {setMaterialTexture = noop, setCullMode = noop, setMaterialProperty = noop}
node.__index = node
function node:createNode(name)
  local n = setmetatable({name = name, children = {}}, node)
  if name:match('^AT_Rail%d') then chunks = chunks + 1 end
  if name:match('^AT_Body') then bodies[#bodies+1] = n end
  if name:match('^AT_Bogie') then bogies[#bogies+1] = n end
  self.children[#self.children+1] = n
  return n
end
function node:setVisible(visible)
  if (not self.hidden) == visible then return end
  self.hidden = not visible
  chunks = chunks + (visible and 1 or -1)
end
function node:dispose()
  if self.disposed then return end
  self.disposed = true
  for _, child in ipairs(self.children) do child:dispose() end
  if self.name:match('^AT_Rail%d') then self:setVisible(false) end
end
function node:createMesh(name, material, vertices, indices)
  assert(#vertices < 65536 and #indices == #vertices / 4 * 6)
  for _, i in ipairs(indices) do assert(vertices[i+1]) end
  meshes = meshes + 1
  return self
end
function node:setPosition(p) self.p = p end
function node:getPosition() return self.p end
function node:getLook() return self.f end
function node:getUp() return self.u end
function node:setOrientation(f, u)
  assert(math.abs(f:dot(u)) < 1e-6)
  self.f, self.u = f, u
end

-- Exercise all ten axle frames through changing cant and a lap seam.
local Route, Rails, Train = require('route'), require('rails'), require('train')
local Contact = dofile('tests/contact.lua')
local sim = {raceSessionType = 1, trackLengthM = 400*math.pi}
local key, click, parked, released, lastLog
local camera = {transform = {}, dispose = function() released = true end}
local root = setmetatable({children = {}}, node)
ac = {
  getSim = function() return sim end, getCar = function() return {speedKmh=0} end,
  getUI = function() return {} end, getGameDeltaT = function() return 0.1 end,
  isKeyPressed = function(k) return key == k end, getTrackFullID = function() return 'circle' end,
  FolderID = {}, getFolder = function() return '' end, hasTrackSpline = function() return true end,
  trackProgressToWorldCoordinate = function(u)
    return vec3(200*math.sin(2*math.pi*u), 0.3, 200*math.cos(2*math.pi*u))
  end,
  SessionType = {Practice = 1}, onRelease = noop, onSessionStart = noop,
  grabCamera = function() return camera end, findNodes = function() return root end,
  VertexBuffer = identity, IndicesBuffer = identity,
  MeshVertex = function(p,n) assert(math.abs(n:dot(n)-1)<1e-6) return p end,
  log = function(s) lastLog = s end
}
physics = {
  raycastTrack = function(origin,_,_,_,up)
    local roll = math.rad(31) * math.sin(3*math.atan2(origin.x,origin.z))
    up.x, up.y, up.z = origin.x/200*math.sin(roll), math.cos(roll), origin.z/200*math.sin(roll)
    return 1.3
  end,
  allowed = function() return true end, setCarNoInput = function(b) parked = b end
}
script = {}
ui = setmetatable({
  Font = {}, KeyIndex = {U='U', K='K', O='O', B='B', V='V'},
  button = function(label) return click == label end
}, {__index = function() return noop end})
dofile('apps/lua/AssettoTreno/AssettoTreno.lua')
click = 'Start train'
script.windowMain()
assert(parked and not released and #bodies == 4 and #bogies == 5, lastLog)
assert(meshes > 30)
local function tick(input)
  key = input
  script.update(0.1)
  assert(not released and chunks <= 11, lastLog)
end
for _ = 1, 4 do tick('U') end
local spans = {17.75, 16.5, 16.5, 17.75}
local crossed, initialMeshes = false, meshes
for i = 1, 650 do
  tick(i%100 == 0 and 'V' or nil)
  if bogies[1].p.x > 0 and bogies[5].p.x < 0 and bogies[1].p.z > 0 then crossed = true end
  for j, span in ipairs(spans) do
    assert(math.abs(bogies[j].p:distance(bogies[j+1].p)-span)<1e-5)
  end
end
assert(crossed and chunks == 11 and meshes == initialMeshes)
tick('B')
for _ = 1, 400 do tick() end
local stopped = bogies[1].p
tick()
assert(stopped:distance(bogies[1].p) == 0)
click = 'Return to car'
script.windowMain()
assert(released and not parked and chunks == 0 and bodies[1].disposed)
print('Train, streamed rails, lap seam, controls and cleanup passed')

local function checkContacts(route)
  local parent = root:createNode('Probe')
  local rails = Rails.new(parent, route)
  local train = Train.new(parent, require('mesh'), rails)
  local audit = Contact.new(route)
  assert(#train.axles == 10)
  for s = 0, route.length, 0.5 do
    train:update(route, s)
    audit:check(train, s)
  end
  print(audit:report())
  assert(audit.gap > 0, 'carriage ends overlap')
  assert(audit.body < 0.0002 and audit.spacing < 0.0002 and audit.lateral < 0.001 and audit.vertical < 0.001)
  parent:dispose()
  return audit
end

assert(checkContacts(Route.build()).bank > 0.5)

-- Long routes must bound memory instead of prebuilding the entire line.
local longRoot = root:createNode('LongRoute')
local long = Rails.new(longRoot, {
  length = 25000, loop = false,
  sample = function(_, s) return vec3(0,0,s), vec3(0,0,1), vec3(0,1,0) end
})
assert(not long.cache and chunks == 0)
for _, s in ipairs({90, 5050, 14400, 24990, 90}) do
  for _ = 1, 12 do
    long:update(s)
    assert(chunks <= 11 and long.nodes[math.floor(s/long.size)])
  end
end
longRoot:dispose()
assert(chunks == 0)

if arg[1] then
  physics.raycastTrack = function(_,_,_,_,up) up.y = 1 return 1.3 end
  function io.load(path)
    local file = assert(io.open(path, 'rb'))
    local bytes = file:read('*a')
    file:close()
    return bytes
  end
  for _, layout in ipairs({'ks_monza66/road', 'ks_monza66/full', 'monza'}) do
    ac.getFolder = function() return arg[1] .. '/' .. layout end
    local route = Route.build()
    assert(route.loop)
    io.write(layout .. ' (simulated surface): ')
    local result = checkContacts(route)
    if layout == 'monza' then assert(result.angle > 39 and result.gap > 0.2) end
  end
end

-- Race mode must not park the player on a live grid. Simulate a failed
-- starter, a car in the insertion zone and a fully moving field.
sim.raceSessionType, sim.carsCount, ac.SessionType.Race = 3, 26, 3
local cars, autopilot = {}, false
for i=0,25 do
  cars[i]={isActive=true, lapCount=0, splinePosition=0.04, speedKmh=0}
end
ac.getCar=function(i) return cars[i] end
ac.getTrackID=function() return 'monza' end
physics.setCarAutopilot=function(value) autopilot=value end
click='Chase grid'
sim.isOnlineRace=true
script.windowMain()
assert(not autopilot)
sim.isOnlineRace,sim.isReplayActive=false,true
script.windowMain()
assert(not autopilot)
sim.isReplayActive=false
script.windowMain()
assert(autopilot and not parked)
local count=#bodies
script.update(0.1)
assert(#bodies==count)
for i=0,23 do cars[i].splinePosition=0.15 end
cars[24].splinePosition=0.11
script.update(0.1)
assert(#bodies==count)
cars[24].splinePosition=0.13
script.update(0.1)
assert(#bodies==count+4 and autopilot and not parked, lastLog)
local nose=bogies[#bogies-4]
local start=nose.p
script.update(0.1)
assert(nose.p:distance(start)>3.9)
click='Return to car'
script.windowMain()
assert(not autopilot and chunks==0)
cars[0].splinePosition=0.03
cars[0].isAIControlled=true
click='Chase grid'
script.windowMain()
assert(not autopilot)
script.windowOnHide()
assert(not autopilot)
print('Offline grid, occupancy check, rolling start and AI handover passed')
