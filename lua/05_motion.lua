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
