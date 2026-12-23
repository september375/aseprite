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
