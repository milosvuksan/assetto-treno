-- Batch faces by material. List storage is one-based, triangle indices zero-based.
local Mesh = {}
Mesh.__index = Mesh

function Mesh.node(parent, name)
  return assert(parent:createNode('AT_' .. name, false), 'Cannot create node ' .. name)
end

function Mesh.new()
  return setmetatable({groups = {}}, Mesh)
end

local uv = vec2(0.5, 0.5)
function Mesh:quad(a, b, c, d, hex)
  local g = self.groups[hex]
  if not g then
    g = {vertices = {}, indices = {}}
    self.groups[hex] = g
  end
  local v, t = g.vertices, g.indices
  local n, i = #v, #t
  local normal = (b - a):cross(c - a):normalize()
  v[n+1], v[n+2] = ac.MeshVertex(a, normal, uv), ac.MeshVertex(b, normal, uv)
  v[n+3], v[n+4] = ac.MeshVertex(c, normal, uv), ac.MeshVertex(d, normal, uv)
  t[i+1], t[i+2], t[i+3] = n, n+1, n+2
  t[i+4], t[i+5], t[i+6] = n, n+2, n+3
end

-- x, y, z are half-extent vectors in a right-handed local frame.
function Mesh:beam(center, x, y, z, hex)
  local a, b, c, d = center-x-y-z, center+x-y-z, center+x+y-z, center-x+y-z
  local e, f, g, h = center-x-y+z, center+x-y+z, center+x+y+z, center-x+y+z
  self:quad(a,d,c,b,hex)
  self:quad(e,f,g,h,hex)
  self:quad(d,h,g,c,hex)
  self:quad(a,b,f,e,hex)
  self:quad(a,e,h,d,hex)
  self:quad(b,c,g,f,hex)
end

function Mesh:box(cx, cy, cz, sx, sy, sz, hex)
  self:beam(vec3(cx,cy,cz), vec3(sx/2,0,0), vec3(0,sy/2,0), vec3(0,0,sz/2), hex)
end

function Mesh:build(parent, name)
  for hex, g in pairs(self.groups) do
    assert(#g.vertices < 65536, 'Mesh index overflow')
    local id = 'AT_' .. name .. '_' .. hex
    local mesh = assert(parent:createMesh(id, id, ac.VertexBuffer(g.vertices),
      ac.IndicesBuffer(g.indices), false, true), 'Cannot create mesh ' .. id)
    local function channel(i) return tonumber(hex:sub(i, i+1), 16) / 255 end
    mesh:setCullMode(render.CullMode.None)
    mesh:setMaterialTexture('txDiffuse', rgbm(channel(1), channel(3), channel(5), 1))
    mesh:setMaterialProperty('ksAmbient', 0.45)
    mesh:setMaterialProperty('ksDiffuse', 0.65)
  end
end

return Mesh
