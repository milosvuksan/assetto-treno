-- Minimal vec3 implementation for offline LuaJIT tests.
local Vec = {}
Vec.__index = Vec
function vec3(x, y, z) return setmetatable({x=x or 0, y=y or 0, z=z or 0}, Vec) end
function Vec.__add(a, b) return vec3(a.x+b.x, a.y+b.y, a.z+b.z) end
function Vec.__sub(a, b) return vec3(a.x-b.x, a.y-b.y, a.z-b.z) end
function Vec.__mul(a, n) return vec3(a.x*n, a.y*n, a.z*n) end
function Vec:dot(b) return self.x*b.x + self.y*b.y + self.z*b.z end
function Vec:normalize()
  local n = math.sqrt(self:dot(self))
  if n > 0 then self.x, self.y, self.z = self.x/n, self.y/n, self.z/n end
  return self
end
function Vec:distance(b) local v = self - b; return math.sqrt(v:dot(v)) end

function Vec:cross(b, out)
  out = out or self
  out.x, out.y, out.z = self.y*b.z-self.z*b.y, self.z*b.x-self.x*b.z, self.x*b.y-self.y*b.x
  return out
end
