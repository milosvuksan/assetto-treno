-- Geometric wheel-contact probe. Accepts CSP nodes or the offline scene doubles.
-- Compare the nominal tread centres to the top of each rendered rail, including
-- the interpolation between mesh rows. Ignore error along the rolling direction.
local Contact = {}
Contact.__index = Contact
local spans = {17.75, 16.5, 16.5, 17.75}
local halfGauge = 0.7525
function Contact.new(route)
  local chunk = route.length / math.ceil(route.length / 80)
  return setmetatable({route=route, step=chunk/math.ceil(chunk/0.68),
    lateral=0, vertical=0, spacing=0, bank=0, samples=0, angle=0, gap=math.huge}, Contact)
end

local function row(route, s)
  local p, f, u = route:sample(s)
  return p + u*0.15, u:cross(f,vec3()):normalize()*halfGauge
end

function Contact:check(train, s)
  self.samples = self.samples + 1
  local previous
  for i=1,5 do
    if i > 1 then s = self.route:behind(s,spans[i-1]) end
    local bogie = train.bogies[i]
    local p = bogie:getPosition()
    if previous then
      self.spacing = math.max(self.spacing, math.abs(previous:distance(p)-spans[i-1]))
    end
    if i > 1 then
      local body = train.bodies[i-1]
      if i > 2 then
        -- Project both full-width end rectangles onto the joint bisector.
        -- A positive gap separates the two rigid shells even with roll.
        local front = train.bodies[i-2]
        local a, b = front:getLook(), body:getLook()*(i==5 and -1 or 1)
        local bis = (a+b):normalize()
        local u, v = front:getUp(), body:getUp()
        local du, dv = u:dot(bis), v:dot(bis)
        local gap = train.setback*(a+b):dot(bis) + math.min(0.5*du,3.88*du)
          - math.max(0.5*dv,3.88*dv) - 1.4*(math.abs(u:cross(a,vec3()):dot(bis))
          + math.abs(v:cross(b,vec3()):dot(bis)))
        self.gap = math.min(self.gap, gap)
        self.angle = math.max(self.angle, math.deg(math.acos(math.min(1,a:dot(b)))))
      end
      local origin, other = previous, p
      if i == 5 then origin, other = p, previous end
      self.body = math.max(self.body or 0, body:getPosition():distance(origin),
        (body:getPosition()-body:getLook()*spans[i-1]):distance(other))
    end
    previous = p
    for j=1,2 do
      local offset = (i==1 or i==5) and 1.25 or 1.35
      if j==1 then offset = -offset end
      local node = train.axles and train.axles[2*i-2+j] or bogie
      local f, u = node:getLook(), node:getUp()
      local center = node:getPosition() + u*0.15
      if not train.axles then center = center + f*offset end
      local side = u:cross(f, vec3()):normalize()
      local station = s + offset
      local a = math.floor(station/self.step)*self.step
      local t = (station-a)/self.step
      local p0, r0 = row(self.route, a)
      local p1, r1 = row(self.route, a+self.step)
      local rail = p0 + (p1-p0)*t
      local lateral = (r0 + (r1-r0)*t):normalize()
      local up = (p1-p0):cross(lateral):normalize()
      self.bank = math.max(self.bank, math.abs(lateral.y))
      for sign=-1,1,2 do
        local error = center - rail + (side*halfGauge - (r0 + (r1-r0)*t))*sign
        local x, y = math.abs(error:dot(lateral)), math.abs(error:dot(up))
        if x > self.lateral then self.lateral, self.xAt = x, station end
        if y > self.vertical then self.vertical, self.yAt = y, station end
      end
    end
  end
end

function Contact:report()
  return string.format('%d poses, lateral %.2f mm at %.1f m, vertical %.2f mm at %.1f m, pivot %.3f mm, body %.3f mm, bank %.1f deg, joint %.2f deg, gap %.1f mm',
    self.samples, self.lateral*1000,self.xAt or 0, self.vertical*1000,self.yAt or 0,
    self.spacing*1000,self.body*1000,math.deg(math.asin(self.bank)),self.angle,self.gap*1000)
end
return Contact
