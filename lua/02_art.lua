do
local dirs={{0,-1},{1,0},{0,1},{-1,0},{1,-1},{1,1},{-1,1},{-1,-1}}
function S.outline(im,r,mode,diagonal,col)
  local w,h=im.width,im.height
  local out=image(w,h)
  local cur=im
  -- Grow each side a pixel at a time to avoid a quadratic radius kernel.
  for _,inside in ipairs({true,false}) do
    if mode=="Both" or inside==(mode=="Inner") then
      cur=im
      for k=1,r do
        local tmp=cur:clone()
        for y=0,h-1 do for x=0,w-1 do
          if (A(px(cur,x,y))>0)==inside then
            for j=1,diagonal and 8 or 4 do
              local v=dirs[j]
              if (A(px(cur,x+v[1],y+v[2]))>0)~=inside then
                tmp:drawPixel(x,y,inside and 0 or 0xffffffff)
                out:drawPixel(x,y,col)
                break
              end
            end
          end
        end end
        cur=tmp
      end
    end
  end
  return out
end
register("Outline","Smart outline","Draw",function()
  local s,im=active()
  local o=ask("Smart outline",{{"mode","Side",{"Outer","Inner","Both"}},{"r","Width",1,1,8},
    {"diag","Square corners",false},{"color","Ink",app.fgColor},{"-","Outer strokes need empty canvas around the cel."}},"New layer")
  if o then addLayer(s,S.outline(im,o.r,o.mode,o.diag,ink(o.color)),"Outline") end
end)
function S.shade(im,dx,dy,depth,strength)
  local out=im:clone()
  for y=0,im.height-1 do for x=0,im.width-1 do
    local p=px(im,x,y)
    if A(p)>0 then
      local function edge(d)
        for i=1,depth do
          if A(px(im,x+dx*i*d,y+dy*i*d))==0 then return (depth-i+1)/depth end
        end
        return 0
      end
      local k=strength*(edge(1)-edge(-1))
      out:drawPixel(x,y,tint(p,k))
    end
  end end
  return out
end
register("Shade","Auto shading","Draw",function()
  local s,im,c=active()
  local options={"Top left","Top","Top right","Right","Bottom right","Bottom","Bottom left","Left"}
  local o=ask("Directional shading",{{"dir","Light from",options},{"depth","Depth",2,1,16},{"k","Strength %",35,1,95}},"Shade cel")
  if not o then return end
  for i,name in ipairs(options) do if name==o.dir then
    local a=math.rad(-135+(i-1)*45)
    replace(c,S.shade(im,round(cos(a)),round(sin(a)),o.depth,o.k/100),"Shade cel")
  end end
end)
function S.cleanup(im,remove,gaps,corners)
  local fix,mark=im:clone(),image(im.width,im.height)
  local total=0
  for y=0,im.height-1 do for x=0,im.width-1 do
    local p=px(im,x,y)
    local q,n={},0
    for i,v in ipairs(dirs) do
      q[i]=px(im,x+v[1],y+v[2])
      if A(q[i])>0 then n=n+1 end
    end
    local new,flag
    if remove and A(p)>0 and n==0 then new,flag=0,rgba(255,60,103)
    elseif gaps and A(p)==0 then
      for i=1,2 do
        if A(q[i])>0 and q[i]==q[i+2] then new,flag=q[i],rgba(71,255,223) break end
      end
    elseif corners and A(p)>0 and n==2 then
      for i=1,4 do
        if q[i]==p and q[i%4+1]==p then new,flag=0,rgba(255,200,44) break end
      end
    end
    if new then total=total+1 fix:drawPixel(x,y,new) mark:drawPixel(x,y,flag) end
  end end
  return fix,mark,total
end
register("Clean","Pixel cleanup","Draw",function()
  local s,im,c=active()
  local o=ask("Pixel cleanup",{{"dots","Red   /   isolated pixels",true},{"gaps","Mint   /   one-pixel gaps",true},
    {"corners","Gold   /   stair-step corners",true},{"mode","Action",{"Mark on a new layer","Fix active cel"}}})
  if not o then return end
  local fixed,mark,total=S.cleanup(im,o.dots,o.gaps,o.corners)
  if total==0 then return notify("No matching pixels found.") end
  if o.mode=="Fix active cel" then
    if app.alert{title="Pixel cleanup",text="Change "..total.." candidate pixels?",buttons={"Fix","Cancel"}}==1 then replace(c,fixed,"Clean cel") end
  else addLayer(s,mark,"Review "..total.." pixels") end
end)
register("Palette","Palette ramps","Draw",function()
  local s=doc(true)
  local o=ask("Palette ramps",{{"color","Seed",app.fgColor},{"n","Colors per ramp",5,3,12},
    {"mode","Harmony",{"Complement","Analogous","Triad","Single"}},{"shift","Hue drift",16,0,45}},"Append")
  if not o then return end
  local offsets=({Complement={0,180},Analogous={0,-30,30},Triad={0,120,240},Single={0}})[o.mode]
  local pal=Palette(s.palettes[1])
  local ix=#pal
  assert(ix+o.n*#offsets<=4096,"Palette too large to append.")
  pal:resize(ix+o.n*#offsets)
  for _,delta in ipairs(offsets) do
    for i=0,o.n-1 do
      local t=i/(o.n-1)*2-1
      local seed=o.color
      local h=(seed.hsvHue+delta-t*o.shift)%360
      local v=clamp(seed.hsvValue+t*(t<0 and .55 or .44),.05,1)
      local sat=clamp(seed.hsvSaturation-t*.22,0,1)
      pal:setColor(ix,Color{h=h,s=sat,v=v,a=255}) ix=ix+1
    end
  end
  app.transaction("Add palette ramps",function() s:setPalette(pal) end)
end)
function S.guides(w,h,mode,step,horizon,vanish,col)
  local out=image(w,h)
  local function ray(x,y,X,Y) line(out,x,y,X,Y,col) end
  if mode=="Isometric 2:1" then
    for y=-w,h+w,step do
      ray(0,y,w,y+w/2) ray(0,y,w,y-w/2)
    end
  else
    local y=round((h-1)*horizon/100)
    local x=round((w-1)*vanish/100)
    ray(0,y,w-1,y)
    for _,vx in ipairs(mode=="One point" and {x} or {x,w-1-x}) do
      for j=0,w-1,step do ray(vx,y,j,h-1) ray(vx,y,j,0) end
    end
  end
  return out
end
register("Guides","Perspective guides","Draw",function()
  local s=doc(true) guardsize(s)
  local o=ask("Guide layer",{{"mode","Grid",{"Isometric 2:1","One point","Two point"}},{"step","Spacing",8,2,96},
    {"h","Horizon %",40,0,100},{"x","Vanishing point %",20,0,100},{"color","Lines",mint}},"New layer")
  if o then
    local c=o.color
    addLayer(s,S.guides(s.width,s.height,o.mode,o.step,o.h,o.x,rgba(c.red,c.green,c.blue,110)),"Guides - hide before export")
  end
end)
-- Scale2x corner rules. Sample the four virtual subpixels and vote without adding colors.
function S.rotate(im,degrees)
  local a=math.rad(degrees)
  local u,v=cos(a),sin(a)
  local w,h=im.width,im.height
  local W=ceil(abs(w*u)+abs(h*v)-1e-8)
  local H=ceil(abs(w*v)+abs(h*u)-1e-8)
  budget(W,H)
  local out=image(W,H)
  local function sample(x,y)
    local sx,sy=floor(x),floor(y)
    local p=px(im,sx,sy)
    local b,l,r,d=px(im,sx,sy-1),px(im,sx-1,sy),px(im,sx+1,sy),px(im,sx,sy+1)
    if b~=d and l~=r then
      local i=x-sx<.5 and l or r
      local j=y-sy<.5 and b or d
      if i==j then return i end
    end
    return p
  end
  for y=0,H-1 do for x=0,W-1 do
    local X,Y=x+.5-W/2,y+.5-H/2
    local sx,sy=X*u+Y*v+w/2,-X*v+Y*u+h/2
    local best=px(im,floor(sx),floor(sy))
    if degrees%90~=0 then
      local counts={[best]=1}
      for dy=-.25,.25,.5 do for dx=-.25,.25,.5 do
        local q=sample(sx+dx*u+dy*v,sy-dx*v+dy*u)
        counts[q]=(counts[q] or 0)+1
        if counts[q]>counts[best] then best=q end
      end end
    end
    out:drawPixel(x,y,best)
  end end
  return out
end
register("Rotate","Pixel rotation","Draw",function()
  local s,im=active()
  local o=ask("Palette-preserving rotation",{{"angle","Clockwise",45,-180,180}},"Rotate copy")
  if o then single("Rotation",S.rotate(im,o.angle)) end
end)
end
