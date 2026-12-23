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
