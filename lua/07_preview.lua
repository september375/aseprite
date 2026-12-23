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
