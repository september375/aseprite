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
