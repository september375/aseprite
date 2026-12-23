do
function S.normal(im,strength,height,flip,wrap)
  local out=image(im.width,im.height)
  local function z(x,y)
    if wrap then x=x%im.width y=y%im.height end
    local p=px(im,x,y)
    if height=="Alpha" then return A(p)/255 end
    return (.2126*R(p)+.7152*G(p)+.0722*B(p))*A(p)/65025
  end
  for y=0,im.height-1 do for x=0,im.width-1 do
    local a,b,c=z(x-1,y-1),z(x,y-1),z(x+1,y-1)
    local d,e=z(x-1,y),z(x+1,y)
    local f,g,h=z(x-1,y+1),z(x,y+1),z(x+1,y+1)
    local dx=(a+2*d+f-c-2*e-h)*strength/8
    local dy=(f+2*g+h-a-2*b-c)*strength/8*(flip and -1 or 1)
    local m=127.5/sqrt(dx*dx+dy*dy+1)
    out:drawPixel(x,y,rgba(127.5+dx*m,127.5+dy*m,127.5+m,255))
  end end
  return out
end
register("Normals","Normal map","Game",function()
  local s=doc() guardsize(s)
  local o=ask("Normal map",{{"z","Height",{"Luminance","Alpha"}},{"k","Relief",4,1,32},
    {"flip","Invert green channel",false},{"wrap","Wrap tile edges",false}},"New sprite")
  if o then single("Normal",S.normal(render(s),o.k,o.z,o.flip,o.wrap)) end
end)
-- Clockwise bits N NE E SE S SW W NW. A diagonal requires both adjoining sides.
S.masks={}
for m=0,255 do
  local ok=true
  for k=1,7,2 do
    if m&(1<<k)~=0 and (m&(1<<(k-1))==0 or m&(1<<((k+1)%8))==0) then ok=false end
  end
  if ok then S.masks[#S.masks+1]=m end
end
assert(#S.masks==47)
function S.tiles(src,t,manual,n,edge)
  assert(t>=4 and t%2==0 and src.width==(manual and t*5 or t) and src.height==t,
    "Use one even square tile or a strip of five even square tiles.")
  budget(8*t,6*t)
  local atlas=image(8*t,6*t)
  for i,m in ipairs(S.masks) do
    local ox,oy=(i-1)%8*t,floor((i-1)/8)*t
    for y=0,t-1 do for x=0,t-1 do
      local left,top=x<t/2,y<t/2
      local a=left and 64 or 4
      local b=top and 1 or 16
      local c=top and (left and 128 or 2) or (left and 32 or 8)
      local ew,ns,diag=m&a~=0,m&b~=0,m&c~=0
      local slot=not ew and (not ns and 3 or 1) or (not ns and 2 or (not diag and 4 or 0))
      local p=px(src,x+(manual and t*slot or 0),y)
      if not manual then
        local u,v=min(x,t-1-x),min(y,t-1-y)
        local border=(not ew and u<n) or (not ns and v<n) or
          (ew and ns and not diag and u*u+v*v<n*n)
        if not ew and not ns and u+v<n then p=0
        elseif border or (not ew and not ns and u+v<2*n) then p=edge end
      end
      atlas:drawPixel(ox+x,oy+y,p)
    end end
  end
  return atlas
end
register("Tiles","47 terrain tiles","Game",function()
  local s=doc()
  local t=s.height
  local o=ask("47 terrain tiles",{{"-","Use one square tile or five squares in a row."},
    {"-","Strip order: fill, sides, top/bottom, outer, inner."},
    {"n","Single tile border",1,1,max(2,floor(t/2))},{"color","Border",app.fgColor},
    {"save","Also export PNG and neighbor mask JSON",false}},"Generate")
  if not o then return end
  local im=S.tiles(render(s),t,s.width==5*t,min(o.n,t/2),ink(o.color))
  local a=single("47 terrain tiles",im)
  a.gridBounds=Rectangle(0,0,t,t)
  if o.save then
    local p=filePicker("Terrain atlas","terrain.png","png")
    if not p then return end
    local meta=app.fs.filePathAndTitle(p)..".json"
    if approve{p,meta} then
      assert(im:saveAs(p),"PNG export failed")
      saveText(meta,json.encode{tile_size=t,columns=8,rows=6,
        bits={"N","NE","E","SE","S","SW","W","NW"},masks=S.masks})
    end
  end
end)
end
