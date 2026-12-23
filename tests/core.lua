-- Invoked both under Aseprite --batch and locally under a minimal test host.
local S=assert(dofile("shadow.lua"))
local pc=app.pixelColor
local function img(w,h)
  local im=Image(w,h,ColorMode.RGB)
  im:clear(0)
  return im
end
local function count(im)
  local n=0
  for y=0,im.height-1 do for x=0,im.width-1 do
    if pc.rgbaA(im:getPixel(x,y))~=0 then n=n+1 end
  end end
  return n
end
local c=pc.rgba(91,51,208,255)
local a=img(12,10)
for y=3,5 do for x=4,6 do a:drawPixel(x,y,c) end end
assert(count(a)==9)
assert(count(S.outline(a,1,"Outer",false,c))==12)
assert(count(S.outline(a,1,"Outer",true,c))==16)
assert(count(S.outline(a,1,"Inner",false,c))==8)
assert(count(S.outline(a,1,"Both",true,c))==24)
assert(count(S.outline(a,2,"Both",true,c))==49)
local lit=S.shade(a,-1,-1,1,.5)
assert(pc.rgbaR(lit:getPixel(4,3))>91 and pc.rgbaR(lit:getPixel(6,5))<91)
local noise=a:clone()
noise:drawPixel(5,4,0) noise:drawPixel(1,1,c)
local clean,mark,n=S.cleanup(noise,true,true,false)
assert(clean:isEqual(a) and count(mark)==2 and n==2)
assert(S.rotate(a,360):isEqual(a))
assert(S.rotate(S.rotate(a,90),-90):isEqual(a))
assert(count(S.rotate(a,37))>0)
for _,m in ipairs({"Isometric 2:1","One point","Two point"}) do assert(count(S.guides(12,10,m,3,40,25,c))>0) end
local flat=S.normal(a,4,"Alpha",false,false)
assert(pc.rgbaB(flat:getPixel(5,4))==255)
assert(pc.rgbaG(S.normal(a,4,"Alpha",true,false):getPixel(5,3))<128)
assert(#S.masks==47 and S.masks[1]==0 and S.masks[47]==255)
local seen={}
for _,m in ipairs(S.masks) do
  assert(not seen[m]) seen[m]=true
  for j=1,7,2 do if m&(1<<j)~=0 then assert(m&(1<<(j-1))~=0 and m&(1<<((j+1)%8))~=0) end end
end
local tile=img(16,16) tile:clear(c)
local atlas=S.tiles(tile,16,false,2,pc.rgba(20,30,50,255))
assert(atlas.width==128 and atlas.height==96 and atlas:getPixel(0,0)==0 and atlas:getPixel(96,80)==c)
local strip=img(80,16)
for i=0,4 do for y=0,15 do for x=0,15 do strip:drawPixel(i*16+x,y,pc.rgba(i,0,0,255)) end end end
local bank=S.tiles(strip,16,true,1,c)
assert(pc.rgbaR(bank:getPixel(1,1))==3 and pc.rgbaR(bank:getPixel(96,80))==0)
local b=img(12,10)
b:drawImage(a,Point(4,0))
for _,style in ipairs({"Motion","Slide","Wipe","Fade","Dither"}) do
  assert(S.transition(a,b,0,style):isEqual(a))
  assert(S.transition(a,b,1,style):isEqual(b))
  assert(S.transition(a,b,.5,style).width==12)
end
assert(S.transition(a,b,.5,"Motion"):getPixel(8,4)==c)
assert(S.idle(a,0,2,0):isEqual(a) and count(S.idle(a,.5,2,0))>9)
for _,m in ipairs({"Rain","Smoke","Fire","Explosion"}) do
  local opts={size=16,count=60,wind=1,seed=77,mode=m}
  local p=S.particles(opts,.4)
  assert(count(p)>0 and p:isEqual(S.particles(opts,.4)))
end
local parts={{x=0,y=0,image=a},{x=1,y=0,image=a}}
local bones={{x=5,y=4,a=0,b=90,parent=0},{x=7,y=4,a=0,b=-90,parent=1}}
local pose,j=S.pose(parts,bones,12,10,1)
assert(math.abs(j[2].x-5)<.01 and math.abs(j[2].y-6)<.01 and math.abs(j[2].angle)<.01)
assert(count(pose)>0)
assert(table.concat(S.sequence(1,4,AniDir.PING_PONG_REVERSE),",")=="4,3,2,1,2,3")
local commands={}
for _,tool in ipairs(S.tools) do assert(not commands[tool.id]) commands[tool.id]=true end
assert(#S.tools>=21 and commands.ShadowGodot and commands.ShadowWalk and commands.ShadowRig)
if app.apiVersion then
  -- Real Aseprite host checks. No editor preferences are changed in batch mode.
  local actor=S.output("Walk",12,10,2,function(i) return i==1 and a or b end,.125)
  assert(#actor.frames==2 and #actor.tags==1)
  local data=S.tres(actor,"res://hero.png",2,S.animations(actor))
  assert(data:find("1.250000",1,true))
  assert(count(S.trail(actor,2,1,.7))>9)
  app.transaction("Hitbox test",function()
    actor.properties.shadow_boxes_v1=json.encode({f1={{x=1,y=2,w=3,h=4,type="attack"}}})
  end)
  assert(S.boxes(actor).f1[1].type=="attack")
  actor:close()
end
print("SHADOW_TESTS_OK")

