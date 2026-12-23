-- Tiny in-memory test host. It tests algorithms and Lua callbacks, not Aseprite itself.
local pc={rgba=function(r,g,b,a) return r|(g<<8)|(b<<16)|((a or 255)<<24) end}
for i,k in ipairs{"R","G","B","A"} do pc["rgba"..k]=function(p) return p>>((i-1)*8)&255 end end
app={pixelColor=pc,version="mock",isUIAvailable=false,fs={},preferences={general={},undo={},tileset={}},events={on=function() return 1 end,off=function() end}}
ColorMode={RGB=0}
AniDir={FORWARD=0,REVERSE=1,PING_PONG=2,PING_PONG_REVERSE=3}
function Point(x,y) return {x=x,y=y} end
function Rectangle(x,y,w,h) return {x=x,y=y,width=w,height=h} end
function Color(c) return {red=c.r,green=c.g,blue=c.b,alpha=c.a or 255,hsvHue=40,hsvValue=.75,hsvSaturation=.5} end
app.fgColor=Color{r=40,g=55,b=100}
function Image(w,h)
  local m={width=w,height=h}
  function m:getPixel(x,y) assert(x>=0 and x<w and y>=0 and y<h) return self[1+x+y*w] or 0 end
  function m:drawPixel(x,y,c) assert(x>=0 and x<w and y>=0 and y<h and c~=nil) self[1+x+y*w]=c end
  function m:clear(c) for i=1,w*h do self[i]=c end end
  function m:clone() local q=Image(w,h) for i=1,w*h do q[i]=self[i] end return q end
  function m:drawImage(im,pos,opacity)
    for y=0,im.height-1 do for x=0,im.width-1 do
      local p=im:getPixel(x,y) local u,v=x+pos.x,y+pos.y
      if u>=0 and u<w and v>=0 and v<h and pc.rgbaA(p)>0 then self:drawPixel(u,v,p) end
    end end
  end
  function m:drawSprite(s,i,pos) self:drawImage(s.ims[i],pos) end
  function m:isEqual(other)
    if self.width~=other.width or self.height~=other.height then return false end
    for i=1,w*h do if (self[i] or 0)~=(other[i] or 0) then return false end end return true
  end
  function m:shrinkBounds()
    local a,b,c,d=w,h,-1,-1
    for y=0,h-1 do for x=0,w-1 do if self:getPixel(x,y)~=0 then a=math.min(a,x) b=math.min(b,y) c=math.max(c,x) d=math.max(d,y) end end end
    return Rectangle(a,b,c-a+1,d-b+1)
  end
  return m
end
function app.transaction(name,f) f() end
function app.refresh() end
app.errors={}
function app.alert(t) app.errors[#app.errors+1]=t.text return 1 end
function app.fs.joinPath(x,y) return x.."/"..y end
function app.fs.isFile(x) local f=io.open(x) if f then f:close() return true end return false end
function app.fs.filePath(x) return x:match("(.*)/") end
function app.fs.fileName(x) return x:match("([^/]+)$") end
function app.fs.filePathAndTitle(x) return (x:gsub("%.[^.]+$","")) end
function app.fs.fileTitle(x) return app.fs.fileName(app.fs.filePathAndTitle(x)) end
function FakeSprite()
  local s={width=16,height=16,frames={{duration=.1},{duration=.25},{duration=.075}},tags={},properties={},ims={},filename="hero.aseprite"}
  for i=1,3 do
    local im=Image(16,16) s.ims[i]=im
    for x=2,6 do for y=6,10 do im:drawPixel(x+i,y,pc.rgba(i*80,99,55,255)) end end
  end
  s.tags={{name="run",aniDir=2,fromFrame={frameNumber=1},toFrame={frameNumber=3},repeats=0},
          {name="attack",aniDir=1,fromFrame={frameNumber=2},toFrame={frameNumber=3},repeats=1}}
  return s
end
