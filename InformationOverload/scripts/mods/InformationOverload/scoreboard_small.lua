-- Small HUD projections; shared capture remains owned by the existing collectors.
return function(mod,collectors,api,S,D)
 local Renderer=require("scripts/managers/ui/ui_renderer")
 local UISettings=require("scripts/settings/ui/ui_settings")
 local class_icons=UISettings.archetype_font_icon or {}
 -- capture is refreshed on the HUD tick, so a damage report with the popup off reads one boolean
 -- squad and bars are set by scoreboard_hud: the main scoreboard's own rows, and the cutscene bars' height
 local B={capture=false};mod.io_small_boards=B
 local mission,bosses,pending,shown,expires,cut
 local function clear()bosses=setmetatable({},{__mode="k"});pending={};shown=nil;expires=nil end
 local function reset(m)mission=m;cut=nil;clear()end
 local get=function(k)return mod:get(k)end
 -- the game hands a dead boss's unit to a later one, which starts its own count
 local function boss_of(target,label)
  local b=bosses[target]
  if not b or b.dead and os.clock()-b.dead>1 then b={label=label,damage={},total=0};bosses[target]=b end
  return b
 end
 function B.hit(m,target,id,boss,label,measurement,armour,result)
  if not B.capture or not m or not target or not boss then return end
  if mission~=m then reset(m)end
  local b=boss_of(target,label)
  local n=armour~="void_shield"and measurement and measurement.useful or 0
  if n and n>0 then b.total=b.total+n;if id then b.damage[id]=(b.damage[id]or 0)+n end end
  if result=="died"then B.dead(m,target,label)end
 end
 function B.dead(m,target,label)
  if not B.capture or not m or not target then return end
  if mission~=m then reset(m)end
  local b=boss_of(target)
  b.label=label or b.label or "Boss";if b.dead then return end;b.dead=os.clock()
  pending[#pending+1]=b;if #pending>4 then table.remove(pending,1)end
 end
 local clean=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/display_name").clean
 -- the popup's rows: up to four operatives by damage, then Other for what no shown operative dealt, so the rows add up to the total
 local function boss_rows(m,b)
  local out={};local roster=m.context and m.context.operative_roster or {}
  for id,p in pairs(roster)do id=tostring(id);local n=clean(p.name);out[#out+1]={id=id,name=n~=nil and n~=""and n or "Unknown",you=p.personal==true,arch=p.class,damage=b.damage[id]or 0}end
  table.sort(out,function(x,y)if x.damage~=y.damage then return x.damage>y.damage end;return x.id<y.id end)
  for i=#out,5,-1 do out[i]=nil end
  local other=b.total;for _,r in ipairs(out)do other=other-r.damage end
  if other>1e-6 then out[#out+1]={name="Other",damage=other}end
  return out
 end
 -- the popup's title in capitals, as its preview has it, a saved label's " - " shown as a dot
 local function title(label)local s=tostring(label or "Boss"):gsub(" %- "," · ");local u=Utf8 and Utf8.upper;return u and u(s)or s:upper()end
 local gold,ink,dim,bg={255,232,185,82},{255,220,226,210},{255,152,174,135},{150,18,24,18}
 local function num(n)if n>=1000 then return string.format("%.1fK",n/1000)end;return string.format("%.0f",n)end
 -- one pen, reused, that maps the 520 wide design onto the overlay's place at its size
 local sp={}
 -- sized on the Move screen it spreads across by fx and down by fy, its type kept at f, which comes down with either where it is less
 function sp:rect(px,py,w,h,c)local fx,fy,x,y=self.fx,self.fy,self.x,self.y;self.raw:rect(x+(px-x)*fx,y+(py-y)*fy,w*fx,h*fy,c)end
 function sp:text(s,px,py,w,h,size,c,align)local f,fx,fy,x,y=self.f,self.fx,self.fy,self.x,self.y;self.raw:text(s,x+(px-x)*fx,y+(py-y)*fy,w*fx,h*fy,size*f,c,align)end
 -- each name is cut to fit once, again only when the pen or the size changes
 local function fit(raw,name,f)
  local fx=sp.fx or f
  if not cut or cut.raw~=raw or cut.f~=f or cut.fx~=fx or cut.k~=raw.k then cut={raw=raw,f=f,fx=fx,k=raw.k,names={}}end
  local s=cut.names[name];if s then return s end
  s=name;while #s>0 and raw:width(s,18*f)/fx>220 do s=s:match("^(.*)[%z\1-\127\194-\244][\128-\191]*$")or ""end
  cut.names[name]=s;return s
 end
 local player_labels=setmetatable({},{__mode="k"})
 local function player_label(row)
  local glyph=class_icons[row.arch]
  if not glyph or glyph=="" then return row.name end
  local label=player_labels[row]
  if label and label.glyph==glyph and label.name==row.name then return label.text end
  local text=glyph.."  "..row.name
  player_labels[row]={glyph=glyph,name=row.name,text=text}
  return text
 end
 local live_order={}
 function B.paint(raw,kind,x,y,list,title,total,sw,sh)
  local f=S.small_scale(kind,get);local nw,nh=S.size(kind);local wx,hy=S.stretch(kind,get,nw,nh,f,sw,sh);local p=sp;p.raw,p.f,p.fx,p.fy,p.x,p.y=raw,f*math.min(1,wx,hy),f*wx,f*hy,x,y
  local w,h=S.size(kind);local boss=kind=="boss";p:rect(x,y,w,h,bg);p:rect(x,y,w,3,dim)
  p:text(title or "LIVE STATS",x+14,y+8,w-28,32,23,gold)
  p:text("PLAYER",x+14,y+44,230,22,14,dim)
  p:text("DAMAGE",x+245,y+44,82,22,14,dim,"right")
  if boss then p:text("%",x+435,y+44,65,22,14,dim,"right")
  else p:text("KILLS",x+332,y+44,86,22,13,dim,"right");p:text("HP LOST",x+422,y+44,78,22,13,dim,"right")end
  -- the popup holds a fifth row, Other, by closing the rows up
  local most=boss and 5 or 4;local step=#list>4 and boss and 31 or 34
  local n=math.min(most,#list)
  local best_damage,best_kills,least_hp,most_hp=0,0,math.huge,0
  if not boss then
   -- Keep the shared squad rows untouched and keep their order on damage ties.
   for i=1,n do
    local r=list[i]
    best_damage=math.max(best_damage,r.damage)
    best_kills=math.max(best_kills,r.kills or 0)
    -- a player who has left is not the one who lost least
    local hp=r.hp_lost or 0;most_hp=math.max(most_hp,hp);if not r.left then least_hp=math.min(least_hp,hp)end
    local j=i
    while j>1 and live_order[j-1].damage<r.damage do
     live_order[j]=live_order[j-1];j=j-1
    end
    live_order[j]=r
   end
   list=live_order
  end
  for i=1,n do local r=list[i];local yy=y+70+(i-1)*step
   p:text(fit(raw,player_label(r),p.f),x+14,yy,224,30,18,r.you and gold or ink)
   p:text(num(r.damage),x+245,yy,82,30,19,(boss or best_damage>0 and r.damage==best_damage)and gold or ink,"right")
   if boss then p:text(total>0 and string.format("%.0f%%",100*r.damage/total)or "—",x+435,yy,65,30,18,ink,"right")
   else
    local kills,hp=r.kills or 0,r.hp_lost or 0
    -- gold only for a real leader: none before anyone scores or is hit
    p:text(kills,x+332,yy,86,30,18,best_kills>0 and kills==best_kills and gold or ink,"right")
    p:text(num(hp),x+422,yy,78,30,18,most_hp>0 and not r.left and hp==least_hp and gold or ink,"right")
    live_order[i]=nil
   end
  end
  if boss then p:rect(x,y+228,w,58,bg);p:text("TOTAL OBSERVED DAMAGE",x+14,y+240,330,30,15,dim);p:text(num(total).." HP",x+350,y+240,150,30,20,gold,"right")end
 end
 local preview={{name="Your Operative",arch="psyker",damage=12880,kills=290,hp_lost=111,you=true},{name="Operative Two",arch="veteran",damage=9310,kills=201,hp_lost=90},{name="Operative Three",arch="ogryn",damage=6120,kills=150,hp_lost=70},{name="Operative Four",arch="zealot",damage=4410,kills=64,hp_lost=120}}
 function B.preview(p,kind,x,y,sw,sh)B.paint(p,kind,x,y,preview,kind=="boss"and "BEAST OF NURGLE"or "LIVE STATS",32720,sw,sh)end
 local pen,ALIGN={},nil
 function pen:rect(x,y,w,h,c)Renderer.draw_rect(self.r,Vector3(x,y,980),Vector2(w,h),c)end
 function pen:text(s,x,y,w,h,size,c,align)
  if not ALIGN then local v=Gui.VerticalAlignCenter;ALIGN={left={horizontal_alignment=Gui.HorizontalAlignLeft,vertical_alignment=v},right={horizontal_alignment=Gui.HorizontalAlignRight,vertical_alignment=v}}end
  Renderer.draw_text(self.r,tostring(s),size*self.k,D.font.body,Vector3(x,y,984),Vector2(w,h),c,ALIGN[align or "left"])
 end
 function pen:width(s,size)local ok,w=pcall(Renderer.text_size,self.r,s,D.font.body,size*self.k);return ok and type(w)=="number"and w/self.k or #s*size*.5 end
 local function draw(kind,list,title,total,sw,sh)local w,h=S.small_size(kind,get,sw,sh);local x,y=S.place(kind,get,sw,sh,w,h);B.paint(pen,kind,x,y,list,title,total,sw,sh)end
 local function draw_both(squad,popup,sw,sh)
  if squad then draw("live",squad,"LIVE STATS",nil,sw,sh)end
  if popup then draw("boss",popup.rows,popup.title,popup.total,sw,sh)end
 end
 local scenegraph,settings={}, {material_flags=0}
 local function body(hud)
  local base=mod:is_enabled()and mod:get("screen_tracker")~=false
  local live,boss=base and get("scoreboard_live")==true,base and get("scoreboard_boss")==true
  if B.capture and not boss then clear()end;B.capture=boss
  if not live and not boss then return end
  local m=api.tracker().mission;if m~=mission then reset(m)end
  if not m or not m.context or m.context.excluded or m.context.difficulty=="psykhanium"or api.in_hub()then return end
  -- hidden as the main scoreboard hides: under the Esc menu, and wherever the game hides its HUD; a view the game keeps its HUD up under, the auspex's, leaves them up
  local ui=Managers.ui;if not ui or ui:active_top_view()=="system_view"or ui.allow_hud and not ui:allow_hud()then return end
  local now=os.clock()
  if boss then
   if expires and now>=expires then shown=nil;expires=nil end
   -- a boss nothing was captured on, a Hexbound ritual stopped with no hits, shows no popup
   while not shown and pending[1]and now>=pending[1].dead+.25 do local b=table.remove(pending,1)
    if b.total>0 then shown={rows=boss_rows(m,b),title=title(b.label),total=b.total};expires=now+12 end end
  end
  local squad=live and B.squad and B.squad()or nil;local popup=boss and shown or nil
  if not squad and not popup then return end
  local r=hud._ui_renderer;if not r or not r.gui then return end;pen.r=r;pen.k=r.scale or RESOLUTION_LOOKUP.scale or 1
  local sw,sh=RESOLUTION_LOOKUP.width/pen.k,RESOLUTION_LOOKUP.height/pen.k
  if B.bars and B.bars(sw,sh)>0 then return end
  Renderer.begin_pass(r,scenegraph,nil,0,settings)
  local ok,err=pcall(draw_both,squad,popup,sw,sh)
  Renderer.end_pass(r);if not ok then error(err)end
 end
 -- a fault is told once and stops them for the mission it came in; the next mission tries again
 local broken,broken_m=false,nil
 function B.hud(hud)
  if broken then local m=api.tracker().mission;if not m or m==broken_m then return end;broken=false end
  local ok,err=pcall(body,hud);if not ok then broken=true;broken_m=api.tracker().mission;mod:error("I/O small scoreboards: %s",tostring(err))end
 end
 reset(nil);return B
end
