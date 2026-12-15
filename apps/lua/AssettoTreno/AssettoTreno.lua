local Route = require('route')
local Motion = require('motion')
local Mesh = require('mesh')
local Train = require('train')
local Rails = require('rails')
local Collision = require('collision')

local session, message
local accent = rgbm(0.35, 0.84, 1, 1)
local warning = rgbm(1, 0.58, 0.34, 1)
local views = {'Front', 'Cab', 'Chase', 'Overview', 'Wheels', 'Pursuit'}

local function release()
  if not session then return end
  local old = session
  session = nil
  if old.collision then old.collision:dispose() end
  if old.autopilot then physics.setCarAutopilot(false) end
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
  local race = sim.raceSessionType == ac.SessionType.Race
  if not race and sim.raceSessionType ~= ac.SessionType.Practice then
    return 'Choose offline Practice or a Monza race.'
  end
  if sim.isInMainMenu then return 'Press Drive first.' end
  if race then
    if ac.getTrackID() ~= 'monza' or sim.carsCount < 2 then return 'Choose modern Monza with AI opponents.' end
    if not physics.allowed() then return 'Grid runs require CSP physics access.' end
    if sim.isSessionFinished or not t and (ac.getCar(0).lapCount > 0 or ac.getCar(0).splinePosition > 0.12) then
      return 'Restart the race for a grid run.'
    end
    return
  end
  if t and t.race then return 'Race ended.' end
  -- A train impact can move even a parked player car.
  if not (t and t.parked and t.collision) and math.abs(ac.getCar(0).speedKmh) > 1 then
    return 'Park the car before driving the train.'
  end
end

local function spawn(t)
  t.route = Route.build()
  t.motion = Motion.new(t.route)
  if t.race then
    t.motion.s, t.motion.previous, t.motion.v = 655, 655, 160/3.6
  end
  local camera, err = ac.grabCamera('Assetto Treno')
  assert(camera, err or 'Could not acquire camera')
  t.camera = camera
  if not t.race and physics.allowed() then
    physics.setCarNoInput(true)
    t.parked = true
  end
  t.railRoot = Mesh.node(ac.findNodes('trackRoot:yes'), 'Railway')
  t.trainRoot = Mesh.node(ac.findNodes('trackRoot:yes'), 'FLIRT')
  t.rails = Rails.new(t.railRoot, t.route)
  t.train = Train.new(t.trainRoot, Mesh, t.rails)
  local unavailable
  t.collision, unavailable = Collision.new(t.train, t.race)
  t.reset = true
  if not t.collision then ac.log('Assetto Treno collisions disabled: ' .. tostring(unavailable)) end
  ac.log(string.format('Assetto Treno ready: %s, %.1f m, %s', ac.getTrackFullID(),
    t.route.length, t.route.source))
end

local function gridClear()
  -- Wait for the field, but don't let a stalled starter hold the train
  -- forever. Keep the entire 77 m set plus a buffer clear at insertion.
  local n, ahead = ac.getSim().carsCount, 0
  for i = 0, n-1 do
    local car = ac.getCar(i)
    if car.isActive and not car.isInPitlane then
      local progress = car.splinePosition
      if progress >= 0.095 and progress < 0.12 then return false end
      if progress >= 0.12 and progress < 0.35 then ahead = ahead+1 end
    end
  end
  return ahead >= math.ceil(n*0.7)
end

local function advance(t)
  local blocked = reason(t)
  if blocked then
    message = blocked
    release()
    return
  end
  local dt = ac.getSim().isPaused and 0 or math.min(ac.getGameDeltaT(), 0.25)
  if t.waiting then
    t.waiting = t.waiting + dt
    if t.waiting > 55 then error('Grid did not clear. Restart the race.') end
    if dt <= 0 or not gridClear() then return end
    t.waiting = nil
    spawn(t)
    dt = 0
  end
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
    elseif t.view == 6 then
      eye = pos - forward*12 - side*6 + up*4
      target = pos + forward*9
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
  local race = ac.getSim().raceSessionType == ac.SessionType.Race
  local t = {view = race and 6 or 1, race = race}
  session = t
  if race then
    t.waiting = 0
    if not ac.getCar(0).isAIControlled then
      physics.setCarAutopilot(true)
      t.autopilot = true
    end
  else
    spawn(t)
  end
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
    local race = ac.getSim().raceSessionType == ac.SessionType.Race
    ui.textWrapped(race and 'Start during the countdown. AI drives your car. Join the pack at 160 km/h.' or
      'Drive the train along the racing line. Keep the car parked and in neutral.')
    ui.text('U / K    Increase / decrease handle')
    ui.text('O        Coast')
    ui.text('B        Emergency brake')
    ui.text('V        Change camera')
    local blocked = reason()
    if blocked then ui.textWrapped(blocked)
    elseif ui.button(race and 'Chase grid' or 'Start train', vec2(280, 34)) then guarded(start) end
    if message then ui.textWrapped(message) end
    return
  end

  if session.waiting then
    ui.textWrapped('AI driving. Waiting for space behind the pack.')
    if ui.button('Cancel grid run', vec2(280, 28)) then release() end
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
  if not t.race then ui.sameLine() end
  if not t.race and ui.button('Reset train', vec2(137, 28)) then
    t.motion, t.reset = Motion.new(t.route), true
  end
  if ui.button('Return to car', vec2(280, 28)) then release() end
  ui.textColored(m.autoBrake and 'Reset to start another run.' or
    (t.collision and 'Train collisions on' or 'Visual only • Collisions off'), t.collision and accent or warning)
end
