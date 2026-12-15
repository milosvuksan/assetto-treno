local Route = require('route')
local Motion = require('motion')
local Mesh = require('mesh')
local Train = require('train')
local Rails = require('rails')
local Collision = require('collision')

local session, message
local accent = rgbm(0.35, 0.84, 1, 1)
local warning = rgbm(1, 0.58, 0.34, 1)
local views = {'Front', 'Cab', 'Chase', 'Overview', 'Wheels'}

local function release()
  if not session then return end
  local old = session
  session = nil
  if old.collision then old.collision:dispose() end
  if old.parked then physics.setCarNoInput(false) end
  if old.camera then old.camera:dispose() end
  if old.trainRoot then old.trainRoot:dispose() end
  if old.railRoot then old.railRoot:dispose() end
end
ac.onRelease(release)
ac.onSessionStart(release)
function script.windowOnHide() release() end

local function reason(t)
  local sim = ac.getSim()
  if sim.isOnlineRace or sim.isReplayActive then return 'Choose an offline session.' end
  if sim.raceSessionType ~= ac.SessionType.Practice then
    return 'Choose offline Practice.'
  end
  if sim.isInMainMenu then return 'Press Drive first.' end
  -- A train impact can move even a parked player car.
  if not (t and t.parked and t.collision) and math.abs(ac.getCar(0).speedKmh) > 1 then
    return 'Park the car before driving the train.'
  end
end

local function spawn(t)
  t.route = Route.build()
  t.motion = Motion.new(t.route)
  local camera, err = ac.grabCamera('Assetto Treno')
  assert(camera, err or 'Could not acquire camera')
  t.camera = camera
  if physics.allowed() then
    physics.setCarNoInput(true)
    t.parked = true
  end
  t.railRoot = Mesh.node(ac.findNodes('trackRoot:yes'), 'Railway')
  t.trainRoot = Mesh.node(ac.findNodes('trackRoot:yes'), 'FLIRT')
  t.rails = Rails.new(t.railRoot, t.route)
  t.train = Train.new(t.trainRoot, Mesh, t.rails)
  local unavailable
  t.collision, unavailable = Collision.new(t.train)
  t.reset = true
  if not t.collision then ac.log('Assetto Treno collisions disabled: ' .. tostring(unavailable)) end
  ac.log(string.format('Assetto Treno ready: %s, %.1f m, %s', ac.getTrackFullID(),
    t.route.length, t.route.source))
end

local function advance(t)
  local blocked = reason(t)
  if blocked then
    message = blocked
    release()
    return
  end
  local dt = ac.getSim().isPaused and 0 or math.min(ac.getGameDeltaT(), 0.25)
  local m = t.motion
  if dt > 0 then
    if not ac.getUI().wantCaptureKeyboard then
      if ac.isKeyPressed(ui.KeyIndex.B) then m.notch = -5
      elseif ac.isKeyPressed(ui.KeyIndex.O) then m.notch = 0
      elseif ac.isKeyPressed(ui.KeyIndex.K) then m.notch = math.max(m.notch - 1, -5)
      elseif ac.isKeyPressed(ui.KeyIndex.U) then m.notch = math.min(m.notch + 1, 4) end
      if ac.isKeyPressed(ui.KeyIndex.V) then t.view = t.view % #views + 1 end
    end
    m:update(dt, t.route)
  end
  local station = m:renderStation()
  t.rails:update(station)
  t.train:update(t.route, station)
  if t.collision then
    local success, err = pcall(t.collision.update, t.collision, t.train, dt, t.reset)
    t.reset = false
    if not success then
      t.collision:dispose()
      t.collision = nil
      ac.log('Assetto Treno collisions disabled: ' .. tostring(err))
    end
  end
  local pos, forward, up = t.train:cab()
  local camera = t.camera.transform
  if t.view == 2 then
    camera.position, camera.look, camera.up = pos, forward, up
  else
    local side = up:cross(forward, vec3()):normalize()
    local cameraUp = vec3(0, 1, 0)
    local target = pos - forward*3
    local eye = pos + forward*9 + side*8 + up*1.65
    if t.view == 3 then
      eye = pos - forward*26 + side*9 + up*4
    elseif t.view == 4 then
      -- Stay over the track instead of looking through trees on the infield.
      -- Frame the entire set, not the rapidly changing tangent under its centre.
      local nose, tail = t.train.bogies[1]:getPosition(), t.train.bogies[5]:getPosition()
      local mid = (nose + tail + t.train.bogies[3]:getPosition()*2)*0.25
      local tangent = (nose-tail):normalize()
      local across = cameraUp:cross(tangent, vec3()):normalize()
      target = mid + cameraUp*1.8
      eye = target + cameraUp*57 + across*5 + tangent*4
      cameraUp = across*-1
    elseif t.view == 5 then
      local joint = t.train.bogies[2]
      local f, u = joint:getLook(), joint:getUp()
      local lateral = u:cross(f, vec3()):normalize()
      target = joint:getPosition() + u*0.56
      eye = target + lateral*3.2 + f*2.3 - u*0.17
      cameraUp = u
    end
    camera.position = eye
    camera.look = (target - eye):normalize()
    camera.up = cameraUp
  end
end

local function start()
  message = nil
  local t = {view = 1}
  session = t
  spawn(t)
  advance(t)
end

local function guarded(callback, t)
  local ok, err = pcall(callback, t)
  if not ok then
    message = tostring(err)
    ac.log('Assetto Treno: ' .. message)
    release()
  end
end

function script.update(dt)
  if session then guarded(advance, session) end
end

local function handle(m)
  if m.autoBrake then return m.v > 0 and 'End brake' or 'Terminus' end
  if m.notch == -5 then return 'Emergency' end
  if m.notch < 0 then return 'Brake ' .. -m.notch end
  return m.notch > 0 and 'Power ' .. m.notch or 'Coast'
end

function script.windowMain()
  ui.textColored('SRBIJAVOZ    /    FLIRT 3    /    413', accent)
  ui.separator()
  if not session then
    ui.textWrapped('Drive the train along the racing line. Keep the car parked and in neutral.')
    ui.text('U / K    Increase / decrease handle')
    ui.text('O        Coast')
    ui.text('B        Emergency brake')
    ui.text('V        Change camera')
    local blocked = reason()
    if blocked then ui.textWrapped(blocked)
    elseif ui.button('Start train', vec2(280, 34)) then guarded(start) end
    if message then ui.textWrapped(message) end
    return
  end

  local t, m = session, session.motion
  ui.pushFont(ui.Font.Title)
  ui.text(string.format('%5.1f km/h', m.v * 3.6))
  ui.sameLine(155)
  ui.textColored(handle(m), (m.notch < 0 or m.autoBrake) and warning or accent)
  ui.popFont()
  local progress = t.route.loop and m.s % t.route.length or m.s
  ui.progressBar(progress / t.route.length, vec2(280, 18),
    string.format('%.2f / %.2f km', progress / 1000, t.route.length / 1000))
  ui.text(string.format('Level stop %.0f m   |   %s', m.stoppingDistance,
    m.remaining and string.format('End %.0f m', m.remaining) or 'Circuit'))
  if ui.button('K   -', vec2(80, 28)) then m.notch = math.max(-5, m.notch-1) end
  ui.sameLine()
  if ui.button('O   Coast', vec2(104, 28)) then m.notch = 0 end
  ui.sameLine()
  if ui.button('U   +', vec2(80, 28)) then m.notch = math.min(4, m.notch+1) end
  if ui.button('B   Emergency brake', vec2(280, 28)) then m.notch = -5 end
  if ui.button('V   ' .. views[t.view], vec2(135, 28)) then t.view = t.view % #views + 1 end
  ui.sameLine()
  if ui.button('Reset train', vec2(137, 28)) then
    t.motion, t.reset = Motion.new(t.route), true
  end
  if ui.button('Return to car', vec2(280, 28)) then release() end
  ui.textColored(m.autoBrake and 'Reset to start another run.' or
    (t.collision and 'Train collisions on' or 'Visual only • Collisions off'), t.collision and accent or warning)
end
