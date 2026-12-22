-- Information Overload: shared drawing and figures for Classes, Streaks, Deaths and Speedrunning.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local D=mod:io_dofile(base.."io_view_definitions")
local Overview=mod:io_dofile(base.."io_overview")
local Private=mod:io_dofile(base.."private_games")
local Nav=mod:io_dofile(base.."dashboard_navigation")
local Records=mod:io_dofile(base.."records")
local H=mod:io_dofile(base.."history_presentation")
local Times=mod:io_dofile(base.."mission_times")
local Grouping=mod:io_dofile(base.."enemy_grouping")
local Enemies=mod:io_dofile(base.."enemy_catalog")
local Hyper=mod:io_dofile(base.."hyper_critical")
local Patch=mod:io_dofile(base.."game_patch")
local Labels=mod:io_dofile(base.."saved_labels")
local C,DASH,commas=D.c,Overview.dash,Overview.commas
local K={dash=DASH}
local function num(n)return (string.format("%.1f",n):gsub("%.0$",""))end
function K.share(n,total)if type(n)~="number"or type(total)~="number"or total<=0 then return nil end;return num(100*n/total).."%"end
local function pct(w,g)if not g or g<=0 then return DASH end;return num(100*w/g).."%"end
local function count(n)return type(n)=="number"and n>0 and tostring(n)or DASH end
function K.weapon(id)return Labels.weapon(id)or id and tostring(id)or DASH end
function K.open_run(view,id)return function()D.open_run(view,id)end end
function K.parts(label)local out={};for p in tostring(label):gmatch("[^/]+")do out[#out+1]=p:gsub("^%s+",""):gsub("%s+$","")end;return out end
-- drawing
-- parts drawn with a chevron between them, the way the crumbs are
function K.label(view,cv,parts,x,y,h,size,c,font)
 if type(parts)~="table"then parts={parts}end
 for i,p in ipairs(parts)do local w=view:_w(p,size,font);cv:text(p,x,y,w+6,h,size,c,"left",font);x=x+w
  if i<#parts then x=x+6;cv:chevron(x,y+h/2-4,"right",8,C.muted);x=x+12 end
 end
 return x
end
function K.empty(view,cv,title)view:_card(cv,D.left,D.row2,D.width,92,title or "No Missions Recorded Yet")end
function K.dropdown(view,base,popup,id,x,y,w,label,value,current,options,pick)
 local open=view.dd==id
 local _,wh=view:_ctl(base,"base",x,y,w,34,function()view.dd=not open and id or nil end,{open=open});if view._wheel then view:_wheel(wh,options,pick,current)end
 local lw=view:_w(label,16);base:text(label,x+12,y,lw+4,34,16,C.label);base:pick(value,D.fit(view,value,16,w-lw-66),x+20+lw,y,w-lw-56)
 base:chevron(x+w-24,y+13,"down",10,C.value)
 if not open or #options==0 then return end
 local pw,py=math.max(w,260),y+38;local per=math.max(1,math.floor((D.bottom-py)/30));local cols=math.ceil(#options/per)
 for c=1,cols do local cx=x-(c-1)*pw;local h=math.min(per,#options-(c-1)*per)*30+2;view:_panel(popup,cx,py,pw,h)end
 for i,o in ipairs(options)do local cx=x-math.floor((i-1)/per)*pw;local oy=py+1+((i-1)%per)*30
  if (i-1)%per>0 then popup:rect(cx+1,oy,pw-2,1,C.line)end
  if o.h then popup:text(D.fit(view,o.h,14,pw-24),cx+12,oy,pw-24,30,14,C.gold)
  else local on=o.value==current;local lx=cx+12+18*(o.ind or 0)
   if on then popup:rect(cx+1,oy,pw-2,30,C.on);popup:rect(cx+1,oy,3,30,C.sel)end
   popup:text(D.fit(view,o.label,16,cx+pw-(o.n and 140 or 12)-lx),lx,oy,cx+pw-lx-12,30,16,on and C.gold_hi or C.value)
   if o.n then popup:text(o.n,cx+pw-132,oy,120,30,14,C.muted,"right")end
   view:_hit("popup",cx+1,oy,pw-2,30,function()view.dd=nil;pick(o.value)end,{bg=C.fill_h})
  end
 end
end
function K.tabs(view,cv,list,current,set)
 local tx=100;for _,t in ipairs(list)do local w=view:_w(t[2],16)+30;local sel=current==t[1]
  view:_ctl(cv,"base",tx,D.row2,w,34,function()set(t[1])end,{sel=sel,tab=true});cv:text(t[2],tx,D.row2,w,34,16,sel and C.gold_hi or C.value,"center");tx=tx+w+8 end
end
function K.seg(view,cv,x,y,label,list,current,set)
 local lw=view:_w(label,16);cv:text(label,x,y,lw+4,34,16,C.label);x=x+lw+10
 for _,t in ipairs(list)do local w=view:_w(t[2],16)+24;local sel=current==t[1]
  view:_ctl(cv,"base",x,y,w,34,function()set(t[1])end,{sel=sel});cv:text(t[2],x,y,w,34,16,sel and C.gold_hi or C.value,"center");x=x+w+2 end
end
local function value(view,cv,v,edge,y,h,size,dim)
 if type(v)=="table"then
  cv:text(tostring(v.n),edge-350,y,300,h,size,C.value,"right")
  if v.p then cv:text(v.p,edge-44,y,44,h,14,C.muted)end
 else cv:text(tostring(v),edge-400,y,400,h,size,(dim or v==DASH)and C.muted or C.value,"right")end
end
-- rows: {label|parts, value, fn=, big=, head=}; returns the height used
function K.rows(view,cv,x,y,w,rows)
 local ry=y
 for _,r in ipairs(rows)do local h=r.big and 30 or 26
  if r.fn then view:_jump(cv,x+8,ry+(h-22)/2,r.fn)end
  if r.head then K.label(view,cv,r.head,x+36,ry,h,16,C.value)
  else K.label(view,cv,r[1],x+36,ry,h,16,C.label);if r[2]~=nil then value(view,cv,r[2],x+w-13,ry,h,r.big and 20 or 16)end end
  ry=ry+h
 end
 return ry-y
end
function K.rows_h(rows)local h=0;for _,r in ipairs(rows)do h=h+(r.big and 30 or 26)end;return h end
-- h, when given, is the least height, so two cards side by side can end level
function K.card(view,cv,x,y,w,title,sub,rows,jump,h)
 h=math.max(h or 0,52+K.rows_h(rows));view:_card(cv,x,y,w,h,title,nil,jump)
 if sub then K.label(view,cv,K.parts(sub),x+46+view:_w(title,20),y+13,30,14,C.muted)end
 K.rows(view,cv,x,y+45,w,rows);return h
end
-- cols: {label, right edge} or {label, left x, "left", width}; rows: {grp=label} or {label|parts, cells..., fn=, ind=}
function K.table(view,cv,x,y,w,cols,rows)
 for i,c in ipairs(cols)do
  if i==1 then cv:text(c[1],x+10,y,300,30,14,C.muted)
  elseif c[3]=="left"then cv:text(c[1],c[2],y,c[4],30,14,C.muted)
  else cv:text(c[1],c[2]-300,y,300,30,14,C.muted,"right")end
 end
 cv:rect(x,y+29,w,1,C.frame,true);y=y+30
 for _,r in ipairs(rows)do
  if r.grp then K.label(view,cv,r.grp,x+10,y,28,14,C.gold);cv:rect(x,y+27,w,1,C.line,true);y=y+28
  else
   if r.on then cv.z=4;cv:rect(x,y,w,31,C.on);cv.z=5 end
   if r.fn then view:_hit("base",x,y,w,32,r.fn,{bg=C.row_h})end
   K.label(view,cv,r[1],x+10+(r.ind and 18 or 0),y,32,16,r.on and C.gold_hi or r.ind and C.muted or C.label)
   for i=2,#cols do local c=cols[i];local v=r[i]
    if c[3]=="left"then cv:text(D.fit(view,v or "",16,c[4]),c[2],y,c[4],32,16,C.value)else value(view,cv,v==nil and DASH or v,c[2],y,32,16,c[3]=="dim")end
   end
   cv:rect(x,y+31,w,1,C.line,true);y=y+32
  end
 end
 return y
end
-- streaks: the same records the old Streaks screen read
local MODE={{"win","Wins In A Row"},{"loss","Losses In A Row"},{"undowned","Wins Without A Down"},{"death_free","Wins Without A Death"},{"unpounced","Wins Without A Pounce"},
 {"unnetted","Wins Without A Net"},{"uncharged","Wins Without A Mutant Catch"},{"kill_run","Kills Without A Down"}}
local TEAM={{"psyker_no_detonations","Games With No Psyker Detonations"},{"psyker_detonations","Games With Psyker Detonations"},{"field_improv_games","Games With No Field Improvisation Veterans"},{"field_improv_vets","Veterans Without Field Improvisation In A Row"}}
-- a patch's Maelstrom streak, of one class or of every class, read without making it
local function maelstrom(d,patch,class)local g=class and Nav.read(d,"maelstrom_streaks",patch,"classes",class)or not class and Nav.read(d,"maelstrom_streaks",patch,"overall")or {};return {current=g.current or {},best=g.best or {}}end
local COMBAT={{"head_combined","Headshots In A Row (Combined)"},{"head_melee","Melee Headshots In A Row"},{"head_ranged","Ranged Headshots In A Row"},{"kills","Kills In A Row"},{"dodges","Melee Dodges In A Row"}}
function K.streaks(tracker,patch,mode,class)
 patch=patch or "Unknown patch"
 -- reads only: the streak accessors make a bucket for every scope looked at, which the next save would keep
 local d=tracker.data;local record=class and Nav.read(d,"class_mode_streaks",patch,mode,class)or not class and Nav.read(d,"mode_streaks",patch,mode)or {}
 local cur,best=record.current or {},record.best or {}
 local mine,team={},{}
 local function add(list,label,c,b)if (tonumber(c)or 0)>0 or (tonumber(b)or 0)>0 then list[#list+1]={label,count(c),count(b)}end end
 for _,p in ipairs(MODE)do add(mine,p[2],cur[p[1]],best[p[1]])end
 if mode=="non-havoc"then local m=maelstrom(d,patch,class);add(mine,"Maelstrom Wins In A Row",m.current.win,m.best.win);add(mine,"Maelstrom Losses In A Row",m.current.loss,m.best.loss)end
 if class=="psyker"then add(mine,"Missions Without A Peril Detonation",cur.personal_peril_safe,best.personal_peril_safe)end
 for _,p in ipairs(TEAM)do add(team,p[2],cur[p[1]],best[p[1]])end
 local top=Nav.summary(tracker,{patch=patch,mode=mode,class=class}).best
 local active=tracker.mission and tracker.mission.context and Private.mode(tracker.mission.context)==mode and (not class or tracker.mission.context.class==class)and (tracker.mission.context.patch or "Unknown patch")==patch
 for _,p in ipairs(COMBAT)do mine[#mine+1]={p[2],active and count(tracker.current[p[1]])or DASH,count(top[p[1]])}end
 return mine,team
end
function K.streak_table(view,cv,y,mine,team)
 local rows={};for _,r in ipairs(mine)do rows[#rows+1]=r end
 if #team>0 then rows[#rows+1]={grp="About Your Teammates"};for _,r in ipairs(team)do rows[#rows+1]=r end end
 return K.table(view,cv,D.left,y,D.width,{{"Streak"},{"Current",1122},{"Best",D.right-10}},rows)
end
-- classes
K.patch_list,K.copied_from,K.sum_patches=Nav.patch_list,Nav.copied_from,Nav.sum_patches
K.patch_name=Patch.label
function K.played(tracker,patch,mode,all)
 local list={};for _,class in ipairs(Nav.classes)do local row=Nav.class_missions(tracker,not all and patch or nil,mode,class);if row.games>0 then list[#list+1]={id=class,name=Overview.class_names[class]or class,games=row.games,wins=row.wins}end end
 return list
end
-- each scans the whole history, so a result is kept on the view until the model, the scope or the tracker changes
function K.kept(view,tracker,key,make)
 local s=view.scope or {};local all=s.all_patches==true;local c=view.io_cls_kept
 if not c or c.model~=view.model or c.tracker~=tracker or c.patch~=s.patch or c.all~=all or c.mode~=s.mode then
  c={model=view.model,tracker=tracker,patch=s.patch,all=all,mode=s.mode,v={}};view.io_cls_kept=c
 end
 if c.v[key]==nil then c.v[key]=make()end
 return c.v[key]
end
local function streak_pair(c,b)return ((tonumber(c)or 0)>0 and tostring(c)or DASH).." Now, Best "..((tonumber(b)or 0)>0 and tostring(b)or DASH)end
-- on All Patches the figures cover every patch: counts added up, each best the highest with the patch it was set in, and no streaks
function K.class_overview(tracker,scope,class)
 local all=scope.all_patches;local patch,mode=not all and scope.patch or nil,scope.mode;local key=patch or "Unknown patch";local m={}
 local gm=Nav.class_missions(tracker,patch,mode,class)
 local function in_patch(p)return p and " · "..K.patch_name(p)or ""end
 local function gat(k)local run=all and gm.runs[k];return in_patch(run and run.context.patch or all and gm.patches[k])end
 m.results={{"Games",tostring(gm.games)},{"Wins",tostring(gm.wins)},{"Win Rate",pct(gm.wins,gm.games)}}
 local function pair(label,c,b)if (tonumber(c)or 0)>0 or (tonumber(b)or 0)>0 then m.results[#m.results+1]={label,streak_pair(c,b)}end end
 -- reads only, as the streak accessors would make a bucket for every class and patch looked at
 local d=tracker.data;local general=Nav.read(d,"class_mode_streaks",key,mode,class)or {};general={current=general.current or {},best=general.best or {}}
 if not all then local win=Nav.read(d,"class_win_streaks",key,mode,class)or {}
  pair("Win Streak",win.current,win.best);pair("Loss Streak",general.current.loss,general.best.loss)
  if mode=="non-havoc"then local ms=maelstrom(d,key,class);pair("Maelstrom Win Streak",ms.current.win,ms.best.win);pair("Maelstrom Loss Streak",ms.current.loss,ms.best.loss)end
 end
 local high={kills=0,damage=0,categories={}};local src,at={},{}
 -- the bests span Havoc and Non-Havoc together, Expeditions, Mortis Trials and Private only their own
 local own=mode=="expedition"or mode=="mortis"or mode=="private"
 local span=own and {mode}or {"havoc","non-havoc"};m.span=own and Overview.mode_names[mode]or "Both Modes"
 for _,each in ipairs(span)do local stats=Nav.class_missions(tracker,patch,each,class)
  local runs,ats={},{}
  if all then for k,run in pairs(stats.runs)do runs[k]=run.id;ats[k]=run.context.patch end;for k,p in pairs(stats.patches)do ats[k]=p end
  else runs=Nav.mission_sources(tracker,patch,each,stats,class)end
  for _,k in ipairs({"kills","damage"})do if stats[k]>high[k]then high[k]=stats[k];src[k]=runs[k];at[k]=ats[k]end end
  for id,n in pairs(stats.categories or {})do if n>(high.categories[id]or 0)then high.categories[id]=n;src[id]=runs[id];at[id]=ats[id]end end
 end
 m.bests={}
 if high.kills>0 then m.bests[#m.bests+1]={"Most Kills In A Mission",commas(high.kills)..in_patch(at.kills),run=src.kills}end
 if high.damage>0 then local share=src.damage and Nav.damage_share(tracker,src.damage)
  m.bests[#m.bests+1]={"Most Damage In A Mission",commas(high.damage)..(share and " ("..num(share).."% Of Team Damage)"or "")..in_patch(at.damage),run=src.damage}end
 m.kills={};for _,p in ipairs({{"horde_melee","Melee Horde"},{"horde_ranged","Ranged Horde"},{"elite","Elites"},{"special","Specials"},{"boss","Bosses"}})do local n=high.categories[p[1]]or 0
  if n>0 then m.kills[#m.kills+1]={p[2],commas(n)..in_patch(at[p[1]]),run=src[p[1]]}end end
 m.other={};local total,dh,hex=0,0,0;local bosses={}
 if all then bosses=K.sum_patches(tracker,"tallies",class,function(p)local g=tracker.data.class_boss_tallies;g=g and g[p];g=g and g[mode];g=g and g[class]
   if not g then return end;local out={};for id,e in pairs(g)do out[id]=e.count end;return out end)
 else
  -- a stats group made from another starts as a copy of its tallies: the kills are the group's own, as its Games beside them are
  local old=Nav.copied_from(tracker,key,"tallies",class);local before=old and Nav.read(tracker.data,"class_boss_tallies",old,mode,class)or {}
  for id,e in pairs(Nav.read(tracker.data,"class_boss_tallies",key,mode,class)or {})do if type(e)=="table"then local was=type(before[id])=="table"and before[id].count or 0;bosses[id]=math.max(0,(e.count or 0)-was)end end
 end
 for id,n in pairs(bosses)do if id~="hexbound_ritual"then total=total+n;if id=="hexbound_daemonhost"then hex=hex+n elseif id:find("daemonhost",1,true)then dh=dh+n end end end
 if total>0 then m.other[#m.other+1]={"Total Bosses Killed",tostring(total)}end
 if dh>0 then m.other[#m.other+1]={"Daemonhosts Killed",tostring(dh)}end
 if mode=="havoc"and hex>0 then m.other[#m.other+1]={"Hexbound Daemonhosts Killed",tostring(hex)}end
 if (gm.clutch_wins or 0)>0 then m.other[#m.other+1]={"Missions Won With A Clutch",tostring(gm.clutch_wins)};m.other[#m.other+1]={"Most Clutches In One Win",tostring(gm.clutch_episodes or 0)..gat("clutch_episodes")}
  for _,p in ipairs({{"full","Full Clutch","Full Clutches"},{"semi","Semi-Clutch","Semi-Clutches"}})do local n=gm[p[1].."_clutch_wins"]or 0
   if n>0 then m.other[#m.other+1]={"Missions Won With A "..p[2],tostring(n)};m.other[#m.other+1]={"Most "..p[3].." In One Win",tostring(gm[p[1].."_clutch_episodes"]or 0)..gat(p[1].."_clutch_episodes")}end end
 end
 if (gm.failed_clutches_game or 0)>0 then m.other[#m.other+1]={"Most Failed Clutches In One Loss",tostring(gm.failed_clutches_game)..gat("failed_clutches_game")}end
 m.hyper={};if class=="broker"then local s=Hyper.summary(tracker,patch,mode)
  local set;if all and s and (s.highest or 0)>0 then for _,p in ipairs(K.patch_list(tracker))do if not set and Hyper.summary(tracker,p,mode).highest==s.highest then set=p end end end
  if s and (s.highest or 0)>0 then m.hyper={{"Most Hyper-Critical Kills In A Mission",tostring(s.highest)..in_patch(set)},{"Average Hyper-Critical Kills Per Mission",num(s.average or 0)}}end end
 m.perils={};if class=="psyker"and not all then
  -- the class streak across difficulties, the one the Streaks page shows
  local best=tonumber(general.best.personal_peril_safe)or 0;local now=tonumber(general.current.personal_peril_safe)or 0
  if best>0 or now>0 then m.perils={{"Missions Without A Peril Detonation (Best)",tostring(best)},{"Missions Without A Peril Detonation (Current)",tostring(now)}}end
 end
 local runs={};for _,run in ipairs(Overview.runs(tracker))do local c=run.context
  if Private.mode(c)==mode and c.class==class and (not patch or c.patch==patch)then runs[#runs+1]=run end end
 -- your revives and saves over the class's matches played with someone else
 local revives,saves=0,0
 for _,run in ipairs(runs)do local sup=Nav.shared_support(run);local r=sup and sup[tostring(run.context.character)]
  if type(r)=="table"then revives=revives+(tonumber(r.revives)or 0);saves=saves+(tonumber(r.saves)or 0)end end
 m.support=revives+saves>0 and {{"Total Revives",commas(revives)},{"Total Saves",commas(saves)}}or {}
 m.bars={};for i=math.min(40,#runs),1,-1 do local run=runs[i];local dmg,dealt=Records.run_mission_damage(run)
  local mo,d=tostring(run.started_at or ""):match("^%d+%-(%d+)%-(%d+)");m.bars[#m.bars+1]={id=run.id,win=run.victory==true,damage=dmg,over=dealt and dmg>0 or nil,date=d and d.."/"..mo or ""}end
 return m
end
-- deaths: his grouping of what downed or killed the player
local SUB={ranged="Ranged",bruiser="Bruiser",horde="Horde",melee="Melee",monstrosity="Monstrosities",captain="Captains",daemonhost="Daemonhosts"}
local function title(s)return (tostring(s):gsub("(%f[%w])(%l)",function(_,c)return c:upper()end))end
local function group_label(id)for _,g in ipairs(Grouping.groups)do if g.id==id then return g.label end end;return title(Grouping.label(id))end
function K.deaths(tracker,scope)
 local data=Grouping.build(tracker,not scope.all_patches and scope.patch or nil,scope.mode,Enemies);local all=data.all;local m={all=all,downs_games=data.downs_games or 0,deaths_games=data.deaths_games or 0,games=data.games,games_total=data.games_total or 0,groups={},enemies={},opts={}}
 local function pairs3(b)return {downs={n=b.downs,p=K.share(b.downs,all.downs)},deaths={n=b.deaths,p=K.share(b.deaths,all.deaths)},total={n=b.total,p=K.share(b.total,all.total)}}end
 local best=Grouping.best(data)
 if best then m.lethal={parts=K.parts(best.label),downs=best.downs,deaths=best.deaths,total=best.total}end
 local order={normal=1,elite=2,special=3,boss=4,environment=5,unknown=6}
 for id,g in pairs(data.groups)do local subs=Grouping.subgroups[id]
  if subs and id~="boss"then for _,s in ipairs(subs)do local b=g.subgroups[s.id];if b and b.total>0 then m.groups[#m.groups+1]={parts={group_label(id),s.label},v=pairs3(b),total=b.total}end end
  elseif g.total>0 then local row={parts={group_label(id)},v=pairs3(g),total=g.total,subs={}}
   for _,s in ipairs(subs or {})do local b=g.subgroups[s.id];if b and b.total>0 then row.subs[#row.subs+1]={parts={s.label},v=pairs3(b)}end end
   m.groups[#m.groups+1]=row
  end
  for sub,b in pairs(g.subgroups or {})do for eid,e in pairs(b.enemies or {})do if e.total>0 then
   m.enemies[#m.enemies+1]={key=id.."|"..tostring(sub).."|"..tostring(eid),label=tostring(e.label or eid):lower()=="unknown cause"and "Unknown Cause"or e.label or tostring(eid),group=id,sub=sub,go=order[id]or 9,parts={group_label(id),subs and SUB[sub]or nil},v=pairs3(e),e=e}
  end end end
 end
 table.sort(m.groups,function(a,b)if a.total~=b.total then return a.total>b.total end;return table.concat(a.parts)<table.concat(b.parts)end)
 local suborder={};for gid,subs in pairs(Grouping.subgroups)do for i,s in ipairs(subs)do suborder[gid.."|"..s.id]=i end end
 table.sort(m.enemies,function(a,b)if a.go~=b.go then return a.go<b.go end;local x,y=suborder[a.group.."|"..tostring(a.sub)]or 9,suborder[b.group.."|"..tostring(b.sub)]or 9
  if x~=y then return x<y end;if a.e.total~=b.e.total then return a.e.total>b.e.total end;return a.label<b.label end)
 m.opts={{value="all",label="All Enemies"}};local seen,subs={},{}
 for _,e in ipairs(m.enemies)do subs[e.group]=subs[e.group]or {n=0};if not subs[e.group][e.sub]then subs[e.group][e.sub]=true;subs[e.group].n=subs[e.group].n+1 end end
 local plain={ranged=true,bruiser=true,horde=true,melee=true}
 for _,e in ipairs(m.enemies)do
  if not seen[e.group]then seen[e.group]=true;m.opts[#m.opts+1]={value="g:"..e.group,label=group_label(e.group)}end
  local split=Grouping.subgroups[e.group]and SUB[e.sub]and (subs[e.group].n>1 or plain[e.sub])
  if split and not seen[e.group.."|"..e.sub]then seen[e.group.."|"..e.sub]=true;m.opts[#m.opts+1]={value="s:"..e.group.."|"..e.sub,label=SUB[e.sub],ind=1,parts={group_label(e.group),SUB[e.sub]}}end
  m.opts[#m.opts+1]={value="e:"..e.key,label=e.label,ind=split and 2 or 1}
 end
 return m
end
-- speedrunning: his fastest clears, grouped by zone, a zone named in quotes kept in them
local function zone(c)local id,label,quoted=Times.zone(c);if not label then return id,"Unknown Area"end;return id,quoted and '"'..label..'"'or label end
function K.speed(tracker,scope)
 local basis=Times.basis()
 local history={};for _,run in ipairs(tracker.data.run_history or {})do local c=run.context;if c and (scope.diff=="all"or (Private.mode(c)=="private"and Overview.private_label(c)or Overview.diff_label(c))==scope.diff)and (scope.all_patches or not scope.patch or c.patch==scope.patch)then history[#history+1]=run end end
 local built=Times.build(history,scope.mode,basis);local maps={}
 if scope.mode=="havoc"and scope.diff=="all"then local key;for k in pairs(built)do if not key or (tonumber(k)or 0)>(tonumber(key)or 0)then key=k end end;maps=key and built[key]or {}
 else for _,list in pairs(built)do for map,run in pairs(list)do if not maps[map]or Times.faster(run,maps[map])then maps[map]=run end end end end
 local zones,list={},{}
 for key,run in pairs(maps)do local id,label=zone(run.context);local z=zones[id];if not z then z={label=label,maps={}};zones[id]=z;list[#list+1]=z end
  z.maps[#z.maps+1]={key=key,run=run,name=tracker:run_mission_name(run.context),time=Times.estimate(run)and Times.estimate_text(run.completion_time.seconds)or Times.format(run.completion_time.seconds)}end
 table.sort(list,function(a,b)return a.label<b.label end);for _,z in ipairs(list)do table.sort(z.maps,function(a,b)return a.name<b.name end)end
 return list
end
function K.speed_rows(run)
 local c=run.context;local rows={{"Fastest Clear",Times.estimate(run)and Times.estimate_text(run.completion_time.seconds)or Times.format(run.completion_time.seconds),big=true},{"Date",run.started_at and H.timestamp(run.started_at)or DASH}}
 local mods={};for id,name in pairs(c.modifiers or {})do if id~="mutator_increased_difficulty"and id~="mutator_highest_difficulty"and type(name)=="string"and name~=""then mods[#mods+1]=name end end;table.sort(mods)
 if #mods>0 then rows[#rows+1]={"Modifiers",table.concat(mods,", ")}end
 if run.average_time then rows[#rows+1]={"Average Time",(run.average_estimate and Times.estimate_text or Times.format)(run.average_time)}end
 return rows
end
return K
