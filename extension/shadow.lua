-- Shadow tools for Aseprite. All offsets in this file are in canvas pixels.
local S={version="1.0.0",tools={},windows={},timers={},prefs={}}
local pc=app.pixelColor
local abs,cos,sin,sqrt,floor,ceil,min,max=math.abs,math.cos,math.sin,math.sqrt,math.floor,math.ceil,math.min,math.max
local function round(n) return floor(n+0.5) end
local function clamp(n,a,b) return max(a,min(n,b)) end
local function byte(n) return clamp(round(n),0,255) end
local function rgba(r,g,b,a) return pc.rgba(byte(r),byte(g),byte(b),byte(a or 255)) end
local R,G,B,A=pc.rgbaR,pc.rgbaG,pc.rgbaB,pc.rgbaA
local function px(im,x,y)
  if x<0 or y<0 or x>=im.width or y>=im.height then return 0 end
  return im:getPixel(x,y)
end
local function put(im,x,y,c)
  if x>=0 and y>=0 and x<im.width and y<im.height then im:drawPixel(x,y,c) end
end
local function ink(c) return rgba(c.red,c.green,c.blue,c.alpha) end
local function image(w,h) local im=Image(w,h,ColorMode.RGB) im:clear(0) return im end
local function mix(a,b,t) return a+(b-a)*t end
local function tint(p,k)
  local target=k<0 and 0 or 255
  return rgba(mix(R(p),target,abs(k)),mix(G(p),target,abs(k)),mix(B(p),target,abs(k)),A(p))
end
local function smooth(t) return t*t*(3-2*t) end
local function notify(text) app.alert{title="Shadow Edition",text=text} end
local function safe(fn)
  return function(...)
    local ok,err=pcall(fn,...)
    if not ok then notify(tostring(err)) end
  end
end
local function ask(title,spec,verb)
  local d=Dialog{title=title}
  for _,v in ipairs(spec) do
    local id,label,def=v[1],v[2],v[3]
    if id=="-" then d:label{text=label}
    elseif type(def)=="boolean" then d:check{id=id,text=label,selected=def}
    elseif type(def)=="number" then d:slider{id=id,label=label,min=v[4],max=v[5],value=def}
    elseif id=="color" then d:color{id=id,label=label,color=def}
    elseif type(def)=="table" then d:combobox{id=id,label=label,options=def,option=v[4] or def[1]}
    else d:entry{id=id,label=label,text=def} end
    d:newrow()
  end
  d:button{id="ok",text=verb or "Apply",focus=true}:button{text="Cancel"}:show()
  if d.data.ok then return d.data end
end
local function doc(rgb)
  local s=assert(app.sprite,"Open a sprite first.")
  if rgb and s.colorMode~=ColorMode.RGB then error("Convert a copy to RGB in Sprite > Color Mode first.",0) end
  return s
end
local function budget(w,h,n,mult)
  if w*h*(n or 1)*(mult or 1)>(S.prefs.low and 2000000 or 12000000) then
    error("This operation would create too many pixels. Reduce the canvas or frame count.",0)
  end
end
local function frameNo() return app.frame and app.frame.frameNumber or 1 end
local function render(s,i)
  local im=image(s.width,s.height)
  im:drawSprite(s,i or frameNo(),Point(0,0))
  return im
end
local function active()
  local s=doc(true)
  local c=assert(app.cel,"Pick a painted cel on the timeline.")
  assert(app.layer.isImage and not app.layer.isTilemap and not app.layer.isReference,"Select a regular image layer.")
  budget(s.width,s.height)
  local im=image(s.width,s.height)
  im:drawImage(c.image,c.position)
  return s,im,c
end
local function addLayer(s,im,title)
  local i=frameNo()
  app.transaction(title,function()
    local l=s:newLayer()
    l.name=title
    s:newCel(l,i,im,Point(0,0))
    app.layer=l
  end)
  app.refresh()
end
local function replace(c,im,title)
  assert(c.layer.isEditable and not c.layer.isBackground,"Use an unlocked, transparent image layer.")
  for _,other in ipairs(c.layer.cels) do
    assert(other.frameNumber==c.frameNumber or other.image.id~=c.image.id,
      "Unlink this cel before editing it to avoid changing other frames.")
  end
  assert(c.position.x>=0 and c.position.y>=0 and c.position.x+c.image.width<=im.width and
    c.position.y+c.image.height<=im.height,"Cel extends outside the canvas. Enlarge the canvas before applying.")
  app.transaction(title,function() c.image=im c.position=Point(0,0) end)
  app.refresh()
end
-- Output generators open a separate untitled document. Frames are produced lazily.
local function output(title,w,h,n,make,seconds)
  budget(w,h,n)
  local s=Sprite(w,h,ColorMode.RGB)
  local l=s.layers[1]
  app.transaction(title,function()
    l.name=title
    for i=1,n do
      if i>1 then s:newEmptyFrame() end
      local im=make(i)
      local c=l:cel(i)
      if c then c.image=im c.position=Point(0,0) else s:newCel(l,i,im,Point(0,0)) end
      s.frames[i].duration=type(seconds)=="function" and seconds(i) or seconds or .1
      if S.prefs.low and i%4==0 then collectgarbage("step",100) end
    end
    if n>1 then local tag=s:newTag(1,n) tag.name=title end
  end)
  app.frame=1
  app.refresh()
  return s
end
local function single(name,im) return output(name,im.width,im.height,1,function() return im end) end
local function line(im,x,y,u,v,col)
  local count=max(1,ceil(max(abs(u-x),abs(v-y))))
  for i=0,count do put(im,round(mix(x,u,i/count)),round(mix(y,v,i/count)),col) end
end
local function register(id,name,group,fn)
  S.tools[#S.tools+1]={id="Shadow"..id,name=name,group=group,run=safe(fn)}
end
local function guardsize(s) budget(s.width,s.height) end
local function stop(key)
  local t=S.timers[key]
  if t then t:stop() S.timers[key]=nil end
end
local function later(key,seconds,callback)
  stop(key)
  local t=Timer{interval=seconds,ontick=function()
    local ok,err=pcall(callback)
    if not ok then stop(key) print("Shadow: "..tostring(err)) end
  end}
  S.timers[key]=t t:start()
end
local function close(key)
  stop(key)
  if S.windows[key] then S.windows[key]:close() S.windows[key]=nil end
end
local function window(key,title,finish)
  close(key)
  local d
  d=Dialog{title=title,onclose=function()
    stop(key) S.windows[key]=nil
    if finish then finish() end
  end}
  S.windows[key]=d
  return d
end
local function draw(gc,im,x,y,w,h)
  gc:drawImage(im,0,0,im.width,im.height,x,y,w,h)
end
local function fill(gc,col,x,y,w,h)
  gc.color=col gc:fillRect(Rectangle(x,y,w,h))
end
local function color(r,g,b) return Color{r=r,g=g,b=b,a=255} end
local bg=color(24,23,35)
local mint=color(102,235,190)
local violet=color(184,148,255)
local white=color(241,239,252)
local function saveText(path,str)
  local f,err=io.open(path,"wb")
  assert(f,err or "File access denied")
  local ok,msg=f:write(str) f:close() assert(ok,msg)
end
local function filePicker(title,name,ext)
  local d=Dialog{title=title}
  d:file{id="path",label="Save as",title=title,save=true,filename=name,filetypes={ext}}
   :newrow():button{id="ok",text="Export"}:button{text="Cancel"}:show()
  if d.data.ok and d.data.path~="" then return d.data.path end
end
local function approve(paths)
  local files={}
  for _,p in ipairs(paths) do if app.fs.isFile(p) then files[#files+1]=app.fs.fileName(p) end end
  if #files==0 then return true end
  return app.alert{title="Replace existing files?",text=files,buttons={"Replace","Cancel"}}==1
end
S.render=render
S.output=output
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
do
local function boxes(s)
  local str=s.properties.shadow_boxes_v1
  local result={}
  if str and str~="" then
    local src=json.decode(str)
    -- Aseprite exposes JSON arrays as userdata. Copy into mutable Lua tables.
    if #src>0 then
      for key,items in pairs(src) do
        local list={}
        for j=1,#items do
          local q=items[j]
          list[j]={x=q.x,y=q.y,w=q.w,h=q.h,type=q.type}
        end
        result[key]=list
      end
    end
  end
  return result
end
S.boxes=boxes
register("Boxes","Hitbox editor","Game",function()
  local s=doc()
  guardsize(s)
  local i=frameNo()
  local w,h=s.width,s.height
  local zoom=min(12,256/w,170/h)
  local W,H=round(w*zoom),round(h*zoom)
  assert(W>0 and H>0,"Use a less extreme aspect ratio.")
  local im=render(s,i)
  local all=boxes(s)
  local key="f"..i
  local start,ghost
  local d=Dialog{title="Hitboxes   /   drag to add"}
  local function paintBox(g,q)
    g.color=q.type=="attack" and color(255,89,127) or mint
    g:strokeRect(Rectangle(round(q.x*zoom),round(q.y*zoom),max(1,round(q.w*zoom)),max(1,round(q.h*zoom))))
  end
  local function drag(e)
    if not start then return end
    local x,y=clamp(floor(e.x/zoom),0,w-1),clamp(floor(e.y/zoom),0,h-1)
    ghost={x=min(start.x,x),y=min(start.y,y),w=abs(start.x-x)+1,h=abs(start.y-y)+1,type=d.data.kind}
    d:repaint()
  end
  local function step(delta)
    i=clamp(i+delta,1,#s.frames) key="f"..i
    im=render(s,i) start=nil ghost=nil
    d:modify{id="pos",text="Frame "..i.." / "..#s.frames} d:repaint()
  end
  d:label{id="pos",text="Frame "..i.." / "..#s.frames}
   :button{text="<",onclick=function() step(-1) end}:button{text=">",onclick=function() step(1) end}
   :newrow():combobox{id="kind",label="Type",options={"collision","attack"},option="collision"}
   :newrow():canvas{width=W,height=H,autoscaling=true,onpaint=function(e)
      local g=e.context fill(g,bg,0,0,W,H) draw(g,im,0,0,W,H)
      for _,q in ipairs(all[key] or {}) do paintBox(g,q) end
      if ghost then paintBox(g,ghost) end
    end,onmousedown=function(e)
      if e.x<W and e.y<H then start={x=floor(e.x/zoom),y=floor(e.y/zoom)} drag(e) end
    end,onmousemove=drag,onmouseup=function(e)
      if start then
        drag(e) all[key]=all[key] or {} table.insert(all[key],ghost)
        ghost=nil start=nil d:repaint()
      end
    end}:newrow():button{text="Undo box",onclick=function()
      if all[key] and #all[key]>0 then table.remove(all[key]) end d:repaint()
    end}:button{text="Copy previous",onclick=function()
      if i>1 then all[key]={} for j,q in ipairs(all["f"..(i-1)] or {}) do all[key][j]=q end end
      d:repaint()
    end}:button{text="Clear",onclick=function() all[key]=nil d:repaint() end}
    :newrow():button{id="ok",text="Save hitboxes"}:button{text="Cancel"}:show()
  if d.data.ok then
    for k,v in pairs(all) do if #v==0 then all[k]=nil end end
    app.transaction("Save hitboxes",function() s.properties.shadow_boxes_v1=json.encode(all) end)
  end
end)
function S.sequence(first,last,dir)
  local rev=dir==AniDir.REVERSE or dir==AniDir.PING_PONG_REVERSE
  local list={}
  for i=first,last do list[#list+1]=rev and last+first-i or i end
  if dir==AniDir.PING_PONG or dir==AniDir.PING_PONG_REVERSE then
    for i=#list-1,2,-1 do list[#list+1]=list[i] end
  end
  return list
end
function S.animations(s)
  local anims,used={},{}
  for _,tag in ipairs(s.tags) do
    local base=tag.name:gsub("[/\\:,%[%]%%]","_")
    if base=="" then base="animation" end
    local name,j=base,2
    while used[name] do name=base.."_"..j j=j+1 end
    used[name]=true
    anims[#anims+1]={name=name,frames=S.sequence(tag.fromFrame.frameNumber,tag.toFrame.frameNumber,tag.aniDir),loop=tag.repeats~=1}
  end
  if #anims==0 then anims[1]={name="default",loop=true,frames=S.sequence(1,#s.frames,AniDir.FORWARD)} end
  return anims
end
local function quote(s)
  return '"'..s:gsub("\\","\\\\"):gsub('"','\\"'):gsub("\n","\\n"):gsub("\r","\\r")..'"'
end
function S.tres(s,path,cols,anims)
  local lines={'[gd_resource type="SpriteFrames" load_steps='..(#s.frames+2)..' format=3]',
    '[ext_resource type="Texture2D" path='..quote(path)..' id="1_sheet"]'}
  for i=1,#s.frames do
    local x,y=(i-1)%cols*s.width,floor((i-1)/cols)*s.height
    lines[#lines+1]=('[sub_resource type="AtlasTexture" id="F%d"]\natlas = ExtResource("1_sheet")\nregion = Rect2(%d, %d, %d, %d)'):format(i,x,y,s.width,s.height)
  end
  local sequences={}
  for _,anim in ipairs(anims) do
    local items={}
    for _,index in ipairs(anim.frames) do
      local relative=string.format("%.6f",s.frames[index].duration*10):gsub(",",".")
      items[#items+1]='{"duration": '..relative..', "texture": SubResource("F'..index..'")}'
    end
    sequences[#sequences+1]='{\n"frames": ['..table.concat(items,", ")..'],\n"loop": '..tostring(anim.loop)..',\n"name": &'..quote(anim.name)..',\n"speed": 10.0\n}'
  end
  lines[#lines+1]="[resource]\nanimations = ["..table.concat(sequences,", ").."]\n"
  return table.concat(lines,"\n\n")
end
local function resourcePath(p)
  local fs=app.fs
  local parent=fs.filePath(p)
  local sub=fs.fileName(p)
  for i=1,64 do
    if fs.isFile(fs.joinPath(parent,"project.godot")) then return "res://"..sub end
    local up=fs.filePath(parent)
    if not up or up=="" or up==parent then break end
    sub=fs.fileName(parent).."/"..sub parent=up
  end
  error("Choose a folder inside a Godot project containing project.godot.",0)
end
function S.export(s,p,check)
  local root=app.fs.filePathAndTitle(p)
  local png,tres,meta=root..".png",root..".tres",root..".shadow.json"
  local res=resourcePath(png)
  if check and not approve{png,tres,meta} then return false end
  local count,w,h=#s.frames,s.width,s.height
  local cols=clamp(ceil(sqrt(count*h/w)),1,count)
  local rows=ceil(count/cols)
  budget(cols*w,rows*h)
  assert(cols*w<=8192 and rows*h<=8192,"Split the sheet into smaller sprites.")
  local atlas=image(w*cols,h*rows)
  local anims=S.animations(s)
  local info={source=s.filename,animations=anims,boxes=boxes(s),frame_width=w,frame_height=h,
    columns=cols,durations_ms={},frame_origin="top left",frame_base=1}
  for i=1,count do
    atlas:drawImage(render(s,i),Point((i-1)%cols*w,floor((i-1)/cols)*h))
    info.durations_ms[i]=round(s.frames[i].duration*1000)
    if S.prefs.low then collectgarbage("step",80) end
  end
  local text=S.tres(s,res,cols,anims)
  local data=json.encode(info)
  assert(atlas:saveAs(png),"Sprite sheet write failed.")
  saveText(meta,data) saveText(tres,text)
  return true
end
register("Godot","Export to Godot 4","Game",function()
  local s=doc()
  local p=filePicker("Save in your Godot project",(s.filename~="" and app.fs.fileTitle(s.filename) or "sprite")..".tres","tres")
  if p and S.export(s,p,true) then notify({"Exported a PNG, SpriteFrames and hitbox JSON.","In Godot, assign the .tres to AnimatedSprite2D."}) end
end)
end

register("HitboxScript","Godot hitbox script","Game",function()
  local p=filePicker("Save helper in Godot project","ShadowHitboxes.gd","gd")
  if p and approve{p} then
    saveText(p,S.godotHelper)
    notify({"Attach the script to a Node2D in Godot.","Assign the animated sprite and the .shadow.json file."})
  end
end)
S.godotHelper=[==[
## Attach to a Node2D. Assign the AnimatedSprite2D and adjacent .shadow.json file.
## Set the two Area2D collision layers and masks for your game in the inspector.
extends Node2D

@export var sprite: AnimatedSprite2D
@export_file("*.json") var metadata_file: String
@export var collision_area: Area2D
@export var attack_area: Area2D

var _frames: Dictionary = {}
var _boxes: Dictionary = {}
var _pool: Dictionary = {}
var _refresh_pending := false

func _ready() -> void:
	if not sprite or not sprite.sprite_frames or metadata_file.is_empty():
		push_warning("Assign sprite, SpriteFrames and the .shadow.json metadata.")
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(metadata_file))
	if not parsed is Dictionary or not parsed.has("animations"):
		push_error("Invalid Shadow metadata file.")
		return
	for animation in parsed.animations:
		_frames[animation.name] = animation.frames
	if parsed.get("boxes") is Dictionary:
		_boxes = parsed.boxes
	collision_area = _area(collision_area, "Collision")
	attack_area = _area(attack_area, "Attack")
	if collision_area == attack_area:
		push_error("Collision and attack need separate Area2D nodes.")
		return
	_pool[collision_area] = []
	_pool[attack_area] = []
	sprite.frame_changed.connect(_queue_refresh)
	sprite.animation_changed.connect(_queue_refresh)
	sprite.sprite_frames_changed.connect(_queue_refresh)
	_queue_refresh()

func _area(existing: Area2D, label: String) -> Area2D:
	if existing:
		return existing
	var area := Area2D.new()
	area.name = label
	add_child(area)
	return area

func _queue_refresh() -> void:
	if not _refresh_pending:
		_refresh_pending = true
		_refresh.call_deferred()

func _process(_delta: float) -> void:
	if not is_instance_valid(sprite) or _pool.is_empty():
		return
	# The helper and the sprite can have different parents.
	for area in _pool:
		if is_instance_valid(area):
			area.global_transform = sprite.global_transform
	var flip_state := Vector2i(int(sprite.flip_h), int(sprite.flip_v))
	if _last_flip != flip_state or _last_offset != sprite.offset or _centered != sprite.centered:
		_last_flip = flip_state
		_last_offset = sprite.offset
		_centered = sprite.centered
		_queue_refresh()

var _last_flip := Vector2i.ZERO
var _last_offset := Vector2.ZERO
var _centered := true

func _refresh() -> void:
	_refresh_pending = false
	if not is_instance_valid(sprite) or not is_inside_tree():
		return
	for area in _pool:
		for shape in _pool[area]:
			shape.disabled = true
	var anim := String(sprite.animation)
	var timeline: Array = _frames.get(anim, [])
	if not sprite.sprite_frames or sprite.frame >= timeline.size():
		return
	var key := "f%d" % int(timeline[sprite.frame])
	var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if not texture:
		return
	var size := texture.get_size()
	var offset := sprite.offset - (size * 0.5 if sprite.centered else Vector2.ZERO)
	var used := {}
	for box in _boxes.get(key, []):
		var area := attack_area if box.type == "attack" else collision_area
		if not is_instance_valid(area):
			continue
		var index: int = used.get(area, 0)
		var nodes: Array = _pool[area]
		if index == nodes.size():
			var child := CollisionShape2D.new()
			child.shape = RectangleShape2D.new()
			area.add_child(child)
			nodes.append(child)
		var node: CollisionShape2D = nodes[index]
		var extent := Vector2(box.w, box.h)
		var pos := Vector2(box.x, box.y) + extent * 0.5
		if sprite.flip_h:
			pos.x = size.x - pos.x
		if sprite.flip_v:
			pos.y = size.y - pos.y
		node.position = offset + pos
		node.shape.size = extent
		node.disabled = false
		used[area] = index + 1

]==]
do
local thresholds={0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5}
local function center(im)
  local rc=im:shrinkBounds()
  if not rc or rc.width<=0 then return im.width/2,im.height/2 end
  return rc.x+rc.width/2,rc.y+rc.height/2
end
function S.transition(a,b,t,mode)
  if t<=0 then return a:clone() end
  if t>=1 then return b:clone() end
  local w,h=a.width,a.height
  local out=image(w,h)
  if mode=="Slide" then
    local offset=round(t*w)
    out:drawImage(a,Point(-offset,0)) out:drawImage(b,Point(w-offset,0))
    return out
  end
  local dx,dy=0,0
  if mode=="Motion" then
    local x,y=center(a)
    local u,v=center(b)
    dx,dy=round(u-x),round(v-y)
  end
  local ox,oy=round(dx*t),round(dy*t)
  for y=0,h-1 do for x=0,w-1 do
    local p,q=px(a,x-ox,y-oy),px(b,x-ox+dx,y-oy+dy)
    local val
    if mode=="Wipe" then val=x<w*t and q or p
    elseif mode=="Fade" then
      local f,g=(1-t)*A(p),t*A(q)
      local n=f+g
      val=n==0 and 0 or rgba((f*R(p)+g*R(q))/n,(f*G(p)+g*G(q))/n,(f*B(p)+g*B(q))/n,n)
    else val=(thresholds[1+x%4+(y%4)*4]+.5)/16<t and q or p end
    out:drawPixel(x,y,val)
  end end
  return out
end
local function bridge(tween)
  local s=doc()
  assert(#s.frames>=2,"Create two or more frames first.")
  local title=tween and "In-betweens" or "Transition"
  local start=min(frameNo(),#s.frames-1)
  local o=ask(title,{{"a","From",start,1,#s.frames},{"b","To",start+1,1,#s.frames},
    {"mode","Method",tween and {"Motion","Dither","Fade"} or {"Slide","Wipe","Dither","Fade"}},
    {"n","Intermediate frames",4,1,32},{"fps","FPS",12,1,60},{"ease","Ease in and out",true}},"New animation")
  if not o then return end
  local a,b=render(s,o.a),render(s,o.b)
  output(title,s.width,s.height,o.n+2,function(i)
    local t=(i-1)/(o.n+1)
    return S.transition(a,b,o.ease and smooth(t) or t,o.mode)
  end,1/o.fps)
end
register("Tween","In-betweens","Motion",function() bridge(true) end)
register("Transition","Transitions","Motion",function() bridge(false) end)
function S.idle(im,t,n,sway)
  local out=image(im.width,im.height)
  local rect=im:shrinkBounds()
  if not rect or rect.height<=0 then return out end
  local foot=rect.y+rect.height-1
  local scale=1+(1-cos(t*math.pi*2))*.5*n/max(1,rect.height-1)
  for y=0,foot do
    local v=round(foot+(y-foot)/scale)
    local dx=round(sway*sin(t*math.pi*2)*(foot-v)/max(1,rect.height-1))
    for x=0,im.width-1 do out:drawPixel(x,y,px(im,x-dx,v)) end
  end
  return out
end
register("Idle","Breathing loop","Motion",function()
  local s=doc() guardsize(s)
  local o=ask("Breathing loop",{{"n","Frames",12,4,48},{"height","Lift in pixels",1,0,10},
    {"sway","Side sway",0,0,10},{"fps","FPS",8,1,30},{"-","Leave headroom for the highest pose."}},"Generate")
  if not o then return end
  local base=render(s)
  output("Idle",s.width,s.height,o.n,function(i) return S.idle(base,(i-1)/o.n,o.height,o.sway) end,1/o.fps)
end)
function S.trail(s,i,length,strength)
  local out=image(s.width,s.height)
  for j=min(length,i-1),1,-1 do
    out:drawImage(render(s,i-j),Point(0,0),byte(255*strength*(1-j/(length+1))))
  end
  out:drawImage(render(s,i),Point(0,0))
  return out
end
register("Trails","Movement trails","Motion",function()
  local s=doc()
  assert(#s.frames>1,"Trails need a moving sprite with at least two frames.")
  local o=ask("Movement trails",{{"n","Previous frames",3,1,12},{"a","Opacity %",60,5,100}},"New animation")
  if o then output("Trails",s.width,s.height,#s.frames,function(i)
    return S.trail(s,i,o.n,o.a/100)
  end,function(i) return s.frames[i].duration end) end
end)
-- Each looping emitter is deterministic and periodic over t in [0,1).
function S.particles(o,t)
  local w,h=o.size,o.size
  local im=image(w,h)
  local state=o.seed
  local function rand() state=(state*48271)%2147483647 return state/2147483647 end
  for i=1,o.count do
    local a,b,c,d=rand(),rand(),rand(),rand()
    local u=(t+a)%1
    local x,y,p,r
    r=0
    if o.mode=="Rain" then
      x=(b*w-u*o.wind+w*2)%w y=u*h
      p=rgba(118+60*c,177+60*c,255,90+130*d)
      line(im,round(x),round(y),round(x+o.wind*.06),round(y-h*.07),p)
    elseif o.mode=="Explosion" then
      u=clamp((t-a*.13)*1.18,0,1)
      local rad=w*.47*sqrt(u)*(.32+c*.68)
      x=w*.5+cos(b*6.2831853)*rad y=h*.45+sin(b*6.2831853)*rad+u*u*h*.16
      r=floor((1-u)*d*w/13)
      p=rgba(255,235-186*u,134-120*u,(1-u*u)*255)
      if u==0 or u==1 then p=0 end
    else
      x=w*.5+(b-.5)*w*.43*(1-.68*u)+sin((a+u)*7)*c*w*.06+o.wind*u
      y=(h-1)*(1-u*(.48+d*.5))
      if o.mode=="Smoke" then
        r=floor((.02+u*.105)*w*c)
        p=rgba(85+100*u,88+95*u,112+86*u,170*(1-u))
      else
        r=floor((1-u)*w*.06*c)
        p=rgba(255-110*u*u,246-212*u,100-80*u,255*(1-u^3))
      end
    end
    if p~=0 then
      for j=-r,r do for k=-r,r do
        if k*k+j*j<=r*r then put(im,round(x)+k,round(y)+j,p) end
      end end
    end
  end
  return im
end
register("FX","Particles","Motion",function()
  local o=ask("Particle animation",{{"mode","Effect",{"Fire","Smoke","Rain","Explosion"}},{"size","Canvas",32,8,128},
    {"count","Particles",60,5,300},{"n","Frames",16,4,60},{"fps","FPS",16,4,48},{"wind","Drift",3,-32,32},{"seed","Seed",42,1,999}},"Generate")
  if o then
    local s=output(o.mode,o.size,o.size,o.n,function(i)
      return S.particles(o,(i-1)/(o.mode=="Explosion" and o.n-1 or o.n))
    end,1/o.fps)
    if o.mode=="Explosion" then s.tags[1].repeats=1 end
  end
end)
end
do
-- Rigid cutout rig. Parents always precede children, so cycles are impossible.
function S.pose(parts,bones,w,h,t)
  local out=image(w,h)
  local poses={}
  for i,b in ipairs(bones) do
    local x,y,ang=b.x,b.y,math.rad(mix(b.a,b.b,t))
    local p=poses[b.parent]
    if p then
      local parent=bones[b.parent]
      local dx,dy=b.x-parent.x,b.y-parent.y
      x=p.x+dx*p.c-dy*p.s y=p.y+dx*p.s+dy*p.c ang=ang+p.angle
    end
    local u,v=cos(ang),sin(ang)
    poses[i]={x=x,y=y,angle=ang,c=u,s=v}
    local piece=parts[i]
    local layer=image(w,h)
    for Y=0,h-1 do for X=0,w-1 do
      local dx,dy=X-x,Y-y
      local color=px(piece.image,round(b.x+dx*u+dy*v)-piece.x,round(b.y-dx*v+dy*u)-piece.y)
      if A(color)>0 then layer:drawPixel(X,Y,color) end
    end end
    out:drawImage(layer,Point(0,0),piece.opacity or 255)
  end
  return out,poses
end
register("Rig","Bone rig","Motion",function()
  local s=doc(true)
  local f,w,h=frameNo(),s.width,s.height
  local parts,bones,labels={},{},{}
  local saved=s.properties.shadow_rig_v1
  local parsed=saved and json.decode(saved) or {}
  saved={}
  for j=1,#parsed do
    local v=parsed[j]
    saved[j]={name=v.name,x=v.x,y=v.y,parent=v.parent,a=v.a,b=v.b}
  end
  for _,l in ipairs(s.layers) do
    if l.isVisible and l.isImage and not l.isTilemap and not l.isReference then
      local c=l:cel(f)
      if c then
        local i=#parts+1
        labels[i]=i.."  "..l.name
        parts[i]={image=c.image:clone(),x=c.position.x,y=c.position.y,opacity=round(l.opacity*c.opacity/255)}
        local b=saved[i]
        if not b or b.name~=l.name or b.parent>=i then
          b={name=l.name,x=c.position.x+floor(c.image.width/2),y=c.position.y+floor(c.image.height/2),parent=0,a=0,b=0}
        end
        bones[i]=b
      end
    end
  end
  assert(#parts>0,"Put each body part on a visible top-level image layer.")
  budget(w,h,#parts)
  local zoom=min(9,216/w,120/h)
  local W,H=max(1,round(w*zoom)),max(1,round(h*zoom))
  local d=Dialog{title="Cutout rig   /   click a pivot"}
  local i,busy=1,true
  local function sync()
    if busy then return end
    local o=d.data
    local b=bones[i]
    b.a=o.first b.b=o.last b.parent=tonumber(o.parent:match("^%d+")) or 0
    d:repaint()
  end
  local function switch()
    if busy then return end
    busy=true
    i=tonumber(d.data.bone:match("^%d+"))
    local b=bones[i]
    local opts={"0  Root"}
    for j=1,i-1 do opts[#opts+1]=labels[j] end
    d:modify{id="parent",options=opts,option=opts[b.parent+1]}
    d:modify{id="first",value=b.a} d:modify{id="last",value=b.b}
    busy=false d:repaint()
  end
  d:combobox{id="bone",label="Part",options=labels,option=labels[1],onchange=switch}:newrow()
   :combobox{id="parent",label="Parent",options={"0  Root"},option="0  Root",onchange=sync}:newrow()
   :canvas{width=W,height=H,autoscaling=true,onmousedown=function(e)
      if e.x<W and e.y<H then
        local b=bones[i]
        b.x=clamp(floor(e.x/zoom),0,w-1) b.y=clamp(floor(e.y/zoom),0,h-1)
        d:modify{id="rest",selected=true} d:repaint()
      end
    end,onpaint=function(e)
      local g=e.context local o=d.data
      fill(g,bg,0,0,W,H)
      local pose,pts
      if o.rest then
        pose=image(w,h) pts=bones
        for _,p in ipairs(parts) do pose:drawImage(p.image,Point(p.x,p.y),p.opacity) end
      else
        pose,pts=S.pose(parts,bones,w,h,o.t/100)
      end
      draw(g,pose,0,0,W,H)
      for j,p in ipairs(pts) do
        local X,Y=round((p.x+.5)*zoom),round((p.y+.5)*zoom)
        local parent=pts[bones[j].parent]
        if parent then
          g.color=violet g:beginPath() g:moveTo(X,Y)
          g:lineTo(round((parent.x+.5)*zoom),round((parent.y+.5)*zoom)) g:stroke()
        end
        fill(g,j==i and mint or violet,X-2,Y-2,4,4)
      end
    end}:newrow():check{id="rest",text="Rest pose for pivot placement",selected=true,onclick=function() d:repaint() end}
   :newrow():slider{id="first",label="Start angle",min=-180,max=180,value=bones[1].a,onchange=sync}
   :newrow():slider{id="last",label="End angle",min=-180,max=180,value=bones[1].b,onchange=sync}
   :newrow():slider{id="t",label="Preview %",min=0,max=100,value=50,onchange=function()
     if not busy then d:modify{id="rest",selected=false} d:repaint() end
   end}:newrow():slider{id="n",label="Frames",min=2,max=48,value=10}
   :newrow():button{id="bake",text="Save and bake"}:button{id="save",text="Save rig"}:button{text="Cancel"}
  busy=false
  switch()
  d:show()
  local o=d.data
  if not o.bake and not o.save then return end
  app.transaction("Save rig",function() s.properties.shadow_rig_v1=json.encode(bones) end)
  if o.bake then
    budget(w,h,o.n,#parts)
    output("Pose",w,h,o.n,function(j) return S.pose(parts,bones,w,h,smooth((j-1)/(o.n-1))) end,1/12)
  end
end)
end
do
-- Live outfit preview switches the visibility of children without changing pixels.
register("Gear","Equipment preview","Game",function()
  local s=doc() guardsize(s)
  local groups={}
  for _,g in ipairs(s.layers) do
    if g.isGroup and #g.layers>0 then
      groups[#groups+1]=g
    end
  end
  assert(#groups>0,"Make a top-level layer group for each slot, such as Hair or Weapons. Add a layer per item.")
  local d=Dialog{title="Equipment   /   layer groups"}
  local im=render(s)
  local z=min(6,200/s.width,120/s.height)
  local W,H=max(1,round(s.width*z)),max(1,round(s.height*z))
  local function apply()
    for i,g in ipairs(groups) do
      local pick=d.data["g"..i]
      if pick~="Keep current" then
        local n=tonumber(pick:match("^%d+"))
        g.isVisible=n~=nil
        for j,l in ipairs(g.layers) do l.isVisible=j==n end
      end
    end
  end
  local function preview()
    local before={}
    for _,g in ipairs(groups) do
      before[#before+1]={g,g.isVisible}
      for _,l in ipairs(g.layers) do before[#before+1]={l,l.isVisible} end
    end
    local ok,err=pcall(function() apply() im=render(s) end)
    for _,p in ipairs(before) do p[1].isVisible=p[2] end
    if not ok then error(err) end
    d:repaint()
  end
  d:canvas{width=W,height=H,autoscaling=true,onpaint=function(e)
    fill(e.context,bg,0,0,W,H) draw(e.context,im,0,0,W,H)
  end}
  for i,g in ipairs(groups) do
    local items={"Keep current","Hide slot"}
    for j,l in ipairs(g.layers) do items[#items+1]=j.."  "..l.name end
    d:newrow():combobox{id="g"..i,label=g.name,options=items,option=items[1],onchange=safe(preview)}
  end
  d:newrow():button{id="ok",text="Wear outfit"}:button{text="Cancel"}:show()
  if d.data.ok then app.transaction("Equip outfit",apply) end
  app.refresh()
end)
register("Walk","Playtest room","Game",function()
  local s=doc()
  local anims=S.animations(s)
  local names,lookup={},{}
  for _,a in ipairs(anims) do names[#names+1]=a.name lookup[a.name]=a end
  local first=lookup.walk and "walk" or names[1]
  local idle=lookup.idle and "idle" or names[1]
  local choose=ask("Playtest controls",{{"run","Walk cycle",names,first},{"idle","Idle cycle",names,idle},
    {"-","Click the play area. Move with WASD or arrows."},{"-","Directional tags like walk_left switch automatically."}},"Play")
  if not choose then return end
  local used={}
  for _,key in ipairs({choose.run,choose.idle}) do
    for _,dir in ipairs({"","_left","_right","_up","_down"}) do
      local anim=lookup[key..dir]
      if anim then for _,i in ipairs(anim.frames) do used[i]=true end end
    end
  end
  local count=0 for _ in pairs(used) do count=count+1 end
  budget(s.width,s.height,count)
  local frames,durations={},{}
  for i in pairs(used) do frames[i]=render(s,i) durations[i]=s.frames[i].duration end
  local W,H=288,176
  local z=min(3,42/max(s.width,s.height))
  local w,h=max(1,round(z*s.width)),max(1,round(z*s.height))
  local x,y=144,110
  local wall={{36,53,47,21},{188,47,58,18},{89,125,36,20},{215,134,40,20}}
  local function can(X,Y)
    if X<w/2+3 or X>W-3-w/2 or Y<h+3 or Y>H-4 then return false end
    for _,r in ipairs(wall) do
      if X>r[1]-w*.2 and X<r[1]+r[3]+w*.2 and Y>r[2] and Y<r[2]+r[4]+4 then return false end
    end
    return true
  end
  local d=window("game","Playtest   /   WASD and arrows")
  local held,dir,anim,index,elapsed={},"_down",lookup[choose.idle],1,0
  local keys={KeyW="up",KeyA="left",KeyS="down",KeyD="right",ArrowLeft="left",ArrowRight="right",ArrowUp="up",ArrowDown="down"}
  local function input(e,down)
    if keys[e.code] then held[keys[e.code]]=down e.stopPropagation() end
  end
  local grass={color(41,66,65),color(44,71,67)}
  local rock=color(83,77,110)
  local top=color(123,120,151)
  local tuft=color(69,100,80)
  d:canvas{id="screen",focus=true,width=W,height=H,autoscaling=true,
    onkeydown=function(e) input(e,true) end,onkeyup=function(e) input(e,false) end,
    onpaint=function(e)
      local g=e.context
      fill(g,bg,0,0,W,H)
      for j=0,10 do for i=0,17 do
        fill(g,grass[1+(i+j)%2],i*16+1,j*16+1,16,16)
        if (i*97+j*7)%5==0 then
          fill(g,tuft,i*16+6,j*16+8,2,3) fill(g,tuft,i*16+9,j*16+7,2,4)
        end
      end end
      for _,r in ipairs(wall) do
        fill(g,rock,r[1],r[2],r[3],r[4])
        fill(g,top,r[1],r[2]-4,r[3],r[4]-4)
        fill(g,mint,r[1],r[2]-4,r[3],1)
      end
      fill(g,bg,round(x-w*.25),round(y-2),max(2,round(w*.5)),3)
      draw(g,frames[anim.frames[index]],round(x-w/2),round(y-h),w,h)
    end}
  local dt=S.prefs.low and 1/20 or 1/40
  later("game",dt,function()
    local dx=(held.right and 1 or 0)-(held.left and 1 or 0)
    local dy=(held.down and 1 or 0)-(held.up and 1 or 0)
    local step=75*dt/max(1,sqrt(dx*dx+dy*dy))
    if can(x+step*dx,y) then x=x+step*dx end
    if can(x,y+step*dy) then y=y+step*dy end
    if dx~=0 then dir=dx<0 and "_left" or "_right"
    elseif dy~=0 then dir=dy<0 and "_up" or "_down" end
    local k=(dx~=0 or dy~=0) and choose.run or choose.idle
    local nextAnim=lookup[k..dir] or lookup[k]
    if nextAnim~=anim then anim=nextAnim index=1 elapsed=0 end
    elapsed=elapsed+dt
    while elapsed>=durations[anim.frames[index]] do
      elapsed=elapsed-durations[anim.frames[index]]
      index=index%#anim.frames+1
    end
    d:repaint()
  end)
  d:show{wait=false}
end)
end
do
local function remember(s)
  if not s or not s.isValid or not s.hasAssociatedFile or s.filename=="" or not app.fs.isFile(s.filename) then return end
  if s.width*s.height>(S.prefs.low and 262144 or 2097152) then return end
  local past=S.prefs.recent or {}
  local im=render(s,1)
  local z=24/max(s.width,s.height)
  local w,h=max(1,round(s.width*z)),max(1,round(s.height*z))
  im:resize{width=w,height=h}
  local pixels={}
  for y=0,h-1 do for x=0,w-1 do pixels[#pixels+1]=("%08x"):format(im:getPixel(x,y)&0xffffffff) end end
  local list={{path=s.filename,w=w,h=h,data=table.concat(pixels)}}
  for _,v in ipairs(past) do
    if v.path~=s.filename and #list<(S.prefs.low and 4 or 8) then list[#list+1]=v end
  end
  S.prefs.recent=list
end
local function watch(force)
  if S.prefs.history==false then return end
  local s=app.sprite
  if s and (force or S.lastId~=s.id) then
    S.lastId=s.id
    later("remember",.35,function()
      stop("remember")
      if s.isValid and app.sprite==s then remember(s) end
    end)
  elseif not s then S.lastId=nil end
end
function S.watch()
  S.site=app.events:on("sitechange",function() watch(false) end)
  S.after=app.events:on("aftercommand",function(e)
    if e.name=="SaveFile" or e.name=="SaveFileAs" or e.name=="OpenFile" then watch(true) end
  end)
  watch(false)
end
register("Recent","Recent projects","Studio",function()
  if S.prefs.history~=false then remember(app.sprite) end
  local past=S.prefs.recent or {}
  local d=Dialog{title="Recent projects   /   Shadow"}
  if #past==0 then d:label{text="Open and save a small sprite to add its thumbnail."} end
  local chosen
  for _,item in ipairs(past) do
    local im=image(item.w,item.h)
    for j=1,item.w*item.h do
      im:drawPixel((j-1)%item.w,floor((j-1)/item.w),tonumber(item.data:sub((j-1)*8+1,j*8),16))
    end
    local file=item.path
    d:canvas{width=26,height=26,autoscaling=true,onpaint=function(e)
      fill(e.context,bg,0,0,26,26)
      e.context:drawImage(im,floor((26-item.w)/2),floor((26-item.h)/2))
    end}:button{text=app.fs.fileName(file),onclick=function() chosen=file d:close() end}:newrow()
  end
  d:button{id="clear",text="Clear history"}:button{text="Close"}:show()
  if d.data.clear then S.prefs.recent={} end
  if chosen then
    assert(app.fs.isFile(chosen),"File moved or missing: "..chosen)
    for _,s in ipairs(app.sprites) do if s.filename==chosen then app.sprite=s return end end
    app.open(chosen)
  end
end)
local function lowMemory(enable)
  local p=app.preferences
  if enable and not S.prefs.low then
    S.prefs.restore={undo=p.undo.size_limit,keep=p.general.keep_closed_sprite_on_memory,cache=p.tileset.cache_compressed_tilesets}
    p.undo.size_limit=p.undo.size_limit==0 and 64 or min(64,p.undo.size_limit)
    p.general.keep_closed_sprite_on_memory=false
    p.tileset.cache_compressed_tilesets=false
  elseif not enable and S.prefs.low and S.prefs.restore then
    local old=S.prefs.restore
    p.undo.size_limit=old.undo p.general.keep_closed_sprite_on_memory=old.keep
    p.tileset.cache_compressed_tilesets=old.cache
    S.prefs.restore=nil
  end
  S.prefs.low=enable
end
S.lowMemory=lowMemory
function S.dock(mode)
  if S.native then app.preferences.general.shadow_dock=mode end
end
register("Settings","Shadow settings","Studio",function()
  local spec={{"low","Low RAM mode",S.prefs.low==true},
    {"-","Caps undo at 64 MB per document and drops closed sprites."},
    {"-","Also limits generated pixels and disables the tileset cache."},
    {"history","Remember local paths and thumbnails",S.prefs.history~=false},
    {"splash","Show welcome screen at launch",S.prefs.splash~=false}}
  if S.native then
    spec[#spec+1]={"dock","Dock the tool strip",app.preferences.general.shadow_dock}
    spec[#spec+1]={"theme","Theme on restart",{"Keep current","Violet","Mint","Ember","Ice","Original light","Original dark"}}
  end
  local o=ask("Shadow Edition  "..S.version,spec,"Save")
  if not o then return end
  lowMemory(o.low)
  S.prefs.history=o.history S.prefs.splash=o.splash
  if not o.history then stop("remember") S.prefs.recent={} end
  if S.native then
    S.dock(o.dock)
    local themes={Violet="shadow-violet",Mint="shadow-mint",Ember="shadow-ember",Ice="shadow-ice",
      ["Original light"]="default",["Original dark"]="default-dark"}
    if themes[o.theme] then app.preferences.theme.selected=themes[o.theme] end
  end
end)
local actions={
  {"New sprite","NewFile"},{"Open file","OpenFile"},{"Save","SaveFile"},{"Save as","SaveFileAs"},
  {"Export sprite sheet","ExportSpriteSheet"},{"Export tileset","ExportTileset"},{"Resize sprite","SpriteSize"},
  {"Canvas size","CanvasSize"},{"Crop to selection","CropSprite"},{"Trim transparent edges","AutocropSprite"},
  {"New layer","NewLayer"},{"Layer properties","LayerProperties"},{"Merge down","MergeDownLayer"},
  {"New frame","NewFrame"},{"Frame properties","FrameProperties"},{"New animation tag","NewFrameTag"},
  {"Play animation","PlayAnimation"},{"Onion skin","ShowOnionSkin"},{"Keyboard shortcuts","KeyboardShortcuts"},
  {"Preferences","Options"},{"Undo","Undo"},{"Redo","Redo"},{"Paste","Paste"},{"Copy","Copy"},
  {"Palette editor","PaletteEditor"},{"Grid","ShowGrid"},{"Timeline","Timeline"},{"Preview","Preview"}}
function S.search()
  local all={}
  for _,tool in ipairs(S.tools) do all[#all+1]={name=tool.group.."  /  "..tool.name,run=tool.run} end
  for _,a in ipairs(actions) do
    local ok,cmd=pcall(function() return app.command[a[2]] end)
    if ok and cmd and cmd.enabled then all[#all+1]={name="Editor  /  "..a[1],run=function() cmd() end} end
  end
  local d=Dialog{title="Command palette"}
  local found,pick={},nil
  local function filter()
    found={}
    local q=(d.data.q or ""):lower()
    for _,it in ipairs(all) do
      local valid=true
      for word in q:gmatch("%S+") do if not it.name:lower():find(word,1,true) then valid=false break end end
      if valid then found[#found+1]=it end
    end
    local names={}
    for _,it in ipairs(found) do names[#names+1]=it.name end
    if #names==0 then names[1]="No matching command" end
    d:modify{id="choice",options=names,option=names[1]}
  end
  d:entry{id="q",label="Find",focus=true,onchange=filter}
   :newrow():combobox{id="choice",label="Run",options={"Search drawing, motion, game and editor commands"}}
   :newrow():button{id="ok",text="Run"}:button{text="Cancel"}
  filter() d:show()
  if d.data.ok then
    for _,it in ipairs(found) do if it.name==d.data.choice then pick=it end end
    if pick then pick.run() end
  end
end
function S.panel()
  local d=window("panel","Shadow  "..S.version.."   /   Aseprite "..tostring(app.version))
  if S.native then S.dock(false) end
  for _,group in ipairs({"Draw","Game","Motion","Studio"}) do
    d:tab{id=group,text=group}
    local n=0
    for _,item in ipairs(S.tools) do if item.group==group then
      if n%2==0 and n>0 then d:newrow() end
      d:button{text=item.name,onclick=item.run}
      n=n+1
    end end
  end
  d:endtabs():newrow():button{text="Find a command",onclick=safe(S.search)}
  if S.native then d:button{text="Dock",onclick=function() d:close() S.dock(true) end} end
  d:show{wait=false}
end
function S.welcome(auto)
  local logo=Image{fromFile=app.fs.joinPath(S.path,"logo.png")}
  local d=window("splash","Aseprite   /   Shadow Edition")
  local tick=0
  d:canvas{width=258,height=92,autoscaling=true,onpaint=function(e)
    local g=e.context fill(g,bg,0,0,258,92)
    if logo then draw(g,logo,8,8,76,76) end
    g.color=mint g:fillText("S H A D O W    /    "..S.version,94,20)
    g.color=white g:fillText("Aseprite "..tostring(app.version),94,38)
    g.color=violet g:fillText(S.native and "Ctrl + Shift + P   /   Search" or "View > Shadow Edition",94,55)
    fill(g,violet,94,73,auto and round(144*smooth(tick/18)) or 144,2)
  end}:newrow():button{text="Tools",onclick=function() close("splash") S.panel() end}
    :button{text="Close"}:show{wait=false}
  if auto then later("splash",.075,function()
    tick=tick+1
    if tick>=18 then close("splash") else d:repaint() end
  end) end
end
register("Welcome","About Shadow","Studio",function() S.welcome(false) end)
end
function init(plugin)
  if not app.isUIAvailable then return end
  S.path=plugin.path
  S.prefs=plugin.preferences
  S.native=pcall(function() return app.preferences.general.shadow_dock end)
  plugin:newMenuGroup{id="shadowMenu",title="Shadow Edition",group="view_controls"}
  plugin:newCommand{id="ShadowPanel",title="Float tools",group="shadowMenu",onclick=safe(S.panel)}
  plugin:newCommand{id="ShadowSearch",title="Command palette",group="shadowMenu",onclick=safe(S.search)}
  if S.native then
    plugin:newCommand{id="ShadowDock",title="Dock tools",group="shadowMenu",onclick=function() close("panel") S.dock(true) end}
  end
  for _,group in ipairs({"Draw","Game","Motion","Studio"}) do
    plugin:newMenuGroup{id="shadow"..group,title=group,group="shadowMenu"}
    for _,it in ipairs(S.tools) do
      if it.group==group then plugin:newCommand{id=it.id,title=it.name,group="shadow"..group,onclick=it.run} end
    end
  end
  S.watch()
  if S.prefs.splash~=false then
    later("startup",.35,function() stop("startup") if not app.sprite then S.welcome(true) end end)
  end
end
function exit(plugin)
  if S.site then app.events:off(S.site) end
  if S.after then app.events:off(S.after) end
  for key in pairs(S.timers) do stop(key) end
  for key in pairs(S.windows) do close(key) end
end
return S
