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
