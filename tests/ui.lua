-- Offline callback checks. Uses a small mock, never an actual editor installation.
dofile("../tests/host.lua")
local S=dofile("shadow.lua")
local function nop() end
local function tableWithMethods()
  return setmetatable({},{__index=function() return nop end})
end
local plugin={preferences={splash=false},path=".",commands={},groups={view_controls=true}}
function plugin:newCommand(t) assert(self.groups[t.group] and not self.commands[t.id]) self.commands[t.id]=t end
function plugin:newMenuGroup(t) assert(self.groups[t.group] and not self.groups[t.id]) self.groups[t.id]=true end
function Timer(opts) return {start=nop,stop=nop,ontick=opts.ontick} end
local canvases={}
local dialogNames={}
local paints=0
local function paint(d)
  for _,cv in ipairs(d.canvasItems) do
    local gc=tableWithMethods()
    if cv.onpaint then cv.onpaint{context=gc} paints=paints+1 end
  end
end
function Dialog(o)
  local d={data={},canvasItems={},opts=o,buttons={}}
  dialogNames[o.title]=d
  for _,kind in ipairs({"label","canvas","combobox","button","slider","entry","check","file","color","newrow","tab","endtabs","separator"}) do
    d[kind]=function(self,t)
      t=t or {}
      if t.id then
        self.data[t.id]=t.value or t.option or t.color or t.selected or t.filename or t.text
        if kind=="check" or kind=="button" then self.data[t.id]=t.selected==true end
      end
      if kind=="canvas" then self.canvasItems[#self.canvasItems+1]=t canvases[#canvases+1]=t end
      if kind=="button" then self.buttons[t.text]=t end
      return self
    end
  end
  function d:modify(t)
    self.data[t.id]=t.value or t.option or t.text or t.selected
    return self
  end
  function d:repaint() paint(self) end
  function d:show(opt)
    paint(self)
    if o.title=="Playtest controls" then self.data.ok=true end
    return self
  end
  function d:close() if o.onclose then o.onclose() end end
  return d
end
app.isUIAvailable=true
app.preferences.general.shadow_dock=true
app.preferences.general.keep_closed_sprite_on_memory=true
app.preferences.undo.size_limit=0
app.preferences.tileset.cache_compressed_tilesets=true
app.command={}
local sprite=FakeSprite()
local im=sprite.ims[1]
local layer={name="Hair",isVisible=true,isImage=true,isEditable=true,opacity=255}
local cel={image=im,position=Point(0,0),layer=layer,opacity=255}
function layer:cel() return cel end
layer.cels={cel}
sprite.colorMode=0 sprite.layers={layer,{isGroup=true,isVisible=true,layers={layer},name="Hats"}}
app.sprite=sprite app.cel=cel app.layer=layer app.frame={frameNumber=1}
init(plugin)
assert(plugin.commands.ShadowPanel and plugin.commands.ShadowDock)
for _,t in ipairs(S.tools) do
  if t.id~="ShadowWelcome" then
    assert(plugin.commands[t.id])
    plugin.commands[t.id].onclick()
    assert(#app.errors==0,t.id.." "..tostring(app.errors[1]))
  end
end
plugin.commands.ShadowPanel.onclick()
assert(not app.preferences.general.shadow_dock)
plugin.commands.ShadowDock.onclick()
assert(app.preferences.general.shadow_dock)
plugin.commands.ShadowSearch.onclick()
S.lowMemory(true)
assert(not app.preferences.general.keep_closed_sprite_on_memory and app.preferences.undo.size_limit==64)
S.lowMemory(false)
assert(app.preferences.general.keep_closed_sprite_on_memory and app.preferences.undo.size_limit==0)
local boxes=dialogNames["Hitboxes   /   drag to add"]
local cv=boxes.canvasItems[1]
cv.onmousedown{x=44,y=55} cv.onmousemove{x=75,y=81} cv.onmouseup{x=75,y=81}
boxes.buttons[">"].onclick() boxes.buttons["Copy previous"].onclick()
local rig=dialogNames["Cutout rig   /   click a pivot"]
rig.canvasItems[1].onmousedown{x=14,y=23}
local screen=dialogNames["Playtest   /   WASD and arrows"].canvasItems[1]
screen.onkeydown{code="KeyA",stopPropagation=nop}
for i=1,20 do S.timers.game.ontick() end
screen.onkeyup{code="KeyA",stopPropagation=nop}
assert(S.timers.game and #app.errors==0)
assert(S.godotHelper:find("extends Node2D",1,true))
exit(plugin)
assert(next(S.windows)==nil and next(S.timers)==nil)
print("PASS: menu registration, tools, dock, low RAM, hitbox drag, rig pivot, movement and "..paints.." simulated paints")

