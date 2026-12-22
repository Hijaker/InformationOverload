-- Information Overload: data and small drawing helpers for Dossier, Team, Friends, Psykhanium and Settings.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local D=mod:io_dofile(base.."io_view_definitions")
local Overview=mod:io_dofile(base.."io_overview")
local Labels=mod:io_dofile(base.."saved_labels")
local Private=mod:io_dofile(base.."private_games")
local Records=mod:io_dofile(base.."records")
local Imported=mod:io_dofile(base.."imported_records")
local Times=mod:io_dofile(base.."mission_times")
local Nav=mod:io_dofile(base.."dashboard_navigation")
local Sum=mod:io_dofile(base.."psyk_summary")
local Identity=mod:io_dofile(base.."player_identity")
local Patch=mod:io_dofile(base.."game_patch")
local Catalog=mod:io_dofile(base.."enemy_catalog")
local Team=mod:io_dofile(base.."team_damage")
local Name=mod:io_dofile(base.."display_name")
local C,DASH=D.c,Overview.dash
local P={dash=DASH,commas=Overview.commas,compact=Overview.compact,class_names=Overview.class_names,mode_names=Overview.mode_names,mode_of=Private.mode}
function P.class_name(id)return Overview.class_name(id)end
P.ARMOUR,P.ARMOUR_NAME=Team.ARMOUR,Team.ARMOUR_NAME
local function plural(n,one,many)return tostring(n).." "..(n==1 and one or many or one.."s")end
P.plural=plural
function P.times(n)return n==1 and "Once"or n==2 and "Twice"or n.." Times"end
function P.day(ts)local y,m,d=tostring(ts or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)");return y and d.."/"..m.."/"..y or DASH end
function P.dm(ts)local _,m,d=tostring(ts or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)");return m and d.."/"..m or DASH end
P.mss=Times.clock
-- Leave Abuse: what it means, and each operative's leaves as a count
P.LEAVE_NOTE="Left the mission to escape a net, a fall or a death."
function P.left_times(n)return "Left "..n..(n==1 and " Time"or " Times")end
-- Character Select's record figures, kept short for that screen whatever Number Format says
function P.short(n)n=math.floor(n+.5);if n>=999500 then return string.format("%.2fM",n/1e6)elseif n>=1e4 then return string.format("%.0fK",n/1e3)end;return Overview.commas(n)end
-- one row per teammate: a row saved under their Steam id before account keys and one under their account since add up
function P.allies(allies)
 local by,out={},{}
 local function most(m,e,n,c)if (e[n]or 0)>(m[n]or 0)then m[n]=e[n];m[c]=e[c];m[n.."_patch"]=e[n.."_patch"]end end
 for id,e in pairs(allies or {})do local k=Identity.steam_id(id)or tostring(id);local m=by[k]
  if not m then m={};for f,v in pairs(e)do m[f]=v end;by[k]=m;out[#out+1]=m
  else m.clutch_wins=(m.clutch_wins or 0)+(e.clutch_wins or 0);m.personal=m.personal or e.personal;m.name=m.name or e.name
   most(m,e,"clutch_episodes","clutch_record_class");most(m,e,"full_clutch_episodes","full_clutch_record_class")
   most(m,e,"semi_clutch_episodes","semi_clutch_record_class");most(m,e,"failed_clutches_game","failed_clutch_record_class")
  end
 end
 return out
end
function P.wrap(view,text,size,width,font)
 local lines,cur={},""
 for word in tostring(text):gmatch("%S+")do local try=cur==""and word or cur.." "..word
  if cur~=""and view:_w(try,size,font)>width then lines[#lines+1]=cur;cur=word else cur=try end
 end
 if cur~=""then lines[#lines+1]=cur end;return lines
end
-- dis dims it and shuts it, still showing what it is set to
function P.toggle(view,cv,x,y,on,fn,dis)
 local w,h=46,24
 local k=view:_ctl(cv,"base",x,y,w,h,fn,{sel=on,dis=dis,hv={bg=C.fill_h,edge=C.hover}})
 cv.z=5;cv:rect(on and x+w-20 or x+6,y+5,14,14,on and C.gold or C.label,false,k)
end
-- a whole number from min to max along a track w wide, its value named to the left; pressed anywhere on it, the knob follows the pointer until let go
function P.slider(view,cv,id,x,y,w,v,min,max,label,set)
 local key="io_slide|"..id;local held=view.io_slide and view.io_slide.id==id;local lit=held or view.io_hkey==key
 local k=max>min and (v-min)/(max-min)or 0;local kx=x+math.floor(k*(w-14)+.5)
 cv:text(label,x-160,y,144,24,16,C.value,"right")
 cv.z=4;cv:rect(x,y+11,w,2,C.frame);cv:rect(x,y+11,kx-x+7,2,C.gold)
 cv.z=5;cv:rect(kx,y+5,14,14,lit and C.gold_hi or C.gold)
 view:_hit("base",x-8,y-4,w+16,32,function()view.io_slide={id=id,key=key,x=x,w=w,min=min,max=max,v=v,set=set,fresh=true};return true end,nil,nil,nil,key)
end
-- the game's popup with a confirm and a Cancel: fn runs on confirm unless the mods were reloaded since, as that answer belongs to the old
-- load; without the event manager nothing is asked and nothing done
function P.confirm(title,body,label,fn)
 if not (Managers.event and Managers.event.trigger)then return end
 Managers.event:trigger("event_show_ui_popup",{title_text_unlocalized=title,description_text_unlocalized=body,
  options={{text=label,no_localization=true,close_on_pressed=true,callback=function()if mod.io_current()then fn()end end},{text="Cancel",no_localization=true,close_on_pressed=true,hotkey="back"}}})
end
function P.button(view,cv,x,y,w,h,label,fn,opt)
 opt=opt or {};local k=view:_ctl(cv,"base",x,y,w,h,fn,{sel=opt.sel,dis=opt.dis,hv={bg=C.fill_s,edge=C.sel}})
 cv:text(label,x,y,w,h,16,opt.sel and C.gold_hi or opt.danger and C.bad or C.value,"center",nil,k)
end
function P.select(view,cv,popup,id,x,y,w,value,options,pick)
 local open=view.dd==id
 local _,wh=view:_ctl(cv,"base",x,y,w,34,function()view.dd=not open and id or nil end,{open=open});if view._wheel then view:_wheel(wh,options,pick)end
 cv:text(value,x+14,y,w-50,34,16,C.value);cv:chevron(x+w-24,y+13,"down",10,C.value)
 if not open then return end
 local sc=view.sheet;local sy=y+(sc and sc.dy or 0)
 local pw=math.max(w,260);local h=#options*30+2;local py=sy+38;if py+h>850 then py=sy-4-h end
 view:_panel(popup,x,py,pw,h)
 for i,o in ipairs(options)do local oy=py+1+(i-1)*30;local on=o.value==o.current
  if i>1 then popup:rect(x+1,oy,pw-2,1,C.line)end
  if on then popup:rect(x+1,oy,pw-2,30,C.on);popup:rect(x+1,oy,3,30,C.sel)end
  popup:text(o.label,x+12,oy,o.n and pw-140 or pw-24,30,16,on and C.gold_hi or o.dis and C.muted or C.value)
  if o.n then popup:text(o.n,x+pw-132,oy,120,30,14,C.muted,"right")end
  if not o.dis then view:_hit("popup",x+1,oy,pw-2,30,function()view.dd=nil;pick(o.value)end,{bg=C.fill_h},nil,nil,id.."|"..tostring(o.value))end
 end
end
function P.open_run(view,id)return function()D.open_run(view,id)end end

local function mode_label(c)local l=Overview.diff_label(c):gsub(" Maelstrom$","");return c.mode=="expedition"and "Expedition "..l or c.mode=="mortis"and "Mortis Trial "..l or l end
local function diff_rank(label)local n=label:match("^Havoc (%d+)$");if n then return -tonumber(n)end
 local exp=label:match("^Expedition (.+)$");if exp then return 100+diff_rank(exp)end
 local trial=label:match("^Mortis Trial (.+)$");if trial then return 200+diff_rank(trial)end
 local r=({Sedition=1,Uprising=2,Malice=3,Heresy=4,Damnation=5,Auric=6})[label]or 9;return 100-r end
local STATS={{"mkills","Most Kills In A Mission"},{"mdmg","Most Damage In A Mission"},{"mboss","Most Bosses In A Mission"},{"single","Biggest Single-Target Hit"},
 {"dodges","Melee Dodges In A Row"},{"head","Headshots In A Row"},{"kir","Kills In A Row"}}
P.dossier_stats=STATS
-- Most Damage is useful damage, overkill left out, as the Overview has it; the biggest hit keeps its overkill
-- a match imported from Power DI holds none of them, unless Imported Matches Count For Records is on
local function stat(run,k)
 if not Imported.ranked(run)then return nil end
 local r=run.records or {}
 if k=="mkills"then return run.kills elseif k=="mdmg"then return (Records.run_useful(run))elseif k=="mboss"then return Imported.kind(run,"boss")
 elseif k=="single"then return r.single_hit elseif k=="dodges"then return r.dodges elseif k=="head"then return r.head_combined elseif k=="kir"then return r.kills end
end
local function holder(runs,k)local best;for _,run in ipairs(runs)do local v=stat(run,k);if type(v)=="number"and (not best or v>=best[1])then best={v,run}end end;return best end
local function wins_in_a_row(runs)
 local best,cur,start,span=0,0,nil,nil
 for _,run in ipairs(runs)do if run.victory then if cur==0 then start=run end;cur=cur+1;if cur>best then best=cur;span={start,run}end else cur=0 end end
 return best,cur,span
end
local function lethality(tracker,runs)
 local E,order,with,two={},{},{},false;local ld,lk,imported=0,0,false
 -- causes are saved only when someone in the squad goes down, so a file without them is on file when its own counts show none of your downs
 for _,run in ipairs(runs)do
  if not Records.keeps_causes(run)then local a,b=Records.lost_causes(run);ld,lk,imported=ld+a,lk+b,imported or run.imported~=nil
  else with[#with+1]=run.id
  for _,e in ipairs(run.lethality_events or {})do if e.personal and (e.outcome=="down"or e.outcome=="down_to_death"or e.outcome=="direct_death")then
   local named,seen={},{};for _,s in ipairs(e.sources or {})do local l=s.label and Catalog.current(s.enemy,s.label);if l and l:lower()~="unknown cause"and not seen[l]then seen[l]=true;named[#named+1]=l end end
   if #named==0 then named={"Unknown Cause"}end;if #named>1 then two=true end
   for _,l in ipairs(named)do local x=E[l];if not x then x={n=l,down=0,death=0,assist=0,runs={}};E[l]=x;order[#order+1]=x end
    if e.outcome=="down"then x.down=x.down+1 else x.death=x.death+1 end;if x.runs[#x.runs]~=run.id then x.runs[#x.runs+1]=run.id end
   end
   -- a specialist that held you while something else downed or killed you; a cause seen later can name the holder itself
   for _,a in ipairs(e.assists or {})do local l=a.label and Catalog.current(a.enemy,a.label)
    if l and not seen[l]then seen[l]=true;local x=E[l];if not x then x={n=l,down=0,death=0,assist=0,runs={}};E[l]=x;order[#order+1]=x end
     x.assist=x.assist+1;if x.runs[#x.runs]~=run.id then x.runs[#x.runs+1]=run.id end end
   end
  end end
 end end
 table.sort(order,function(a,b)local ua,ub=a.n=="Unknown Cause",b.n=="Unknown Cause";if ua~=ub then return ub end;if a.down+a.death~=b.down+b.death then return a.down+a.death>b.down+b.death end;if a.death~=b.death then return a.death>b.death end;if a.assist~=b.assist then return a.assist>b.assist end;return a.n<b.n end)
 return order,with,two,ld+lk>0 and Records.lost_line(ld,lk)or nil,imported
end
local Loadouts
local function named_template(n)Loadouts=Loadouts or mod:io_dofile(base.."operative_loadout");return Loadouts.template_of(n)end
-- an operative's wins by difficulty, totals and weapons over some of their missions, oldest first, as the Dossier works them out over all of them
function P.figures(ms)
 local f={first=ms[1],last=ms[#ms]}
 local won,wl={},{}
 for _,run in ipairs(ms)do local c=run.context;local key=c.mode..":"..mode_label(c)
  local x=won[key];if not x then x={mode=c.mode,label=mode_label(c),g=0,w=0,mw=0,seq={}};won[key]=x;wl[#wl+1]=x end
  x.g=x.g+1;if run.victory then x.w=x.w+1;if Overview.diff_label(c):find("Maelstrom",1,true)then x.mw=x.mw+1 end end;x.seq[#x.seq+1]={id=run.id,win=run.victory==true}
 end
 table.sort(wl,function(a,b)return diff_rank(a.label)<diff_rank(b.label)end);f.won=wl
 local tot={kills={n=0},dmg={n=0},bosses={n=0},downs={n=0},deaths={n=0}}
 local function add(k,v)if type(v)=="number"then local t=tot[k];t.v=(t.v or 0)+v;t.n=t.n+1 end end
 for _,run in ipairs(ms)do add("kills",run.kills);local dmg,dealt=Records.run_mission_damage(run);add("dmg",dmg);if dealt and dmg>0 then tot.dmg.over=(tot.dmg.over or 0)+1 end;add("bosses",Imported.kind(run,"boss"))
  if run.incidents then local own=Records.incident_counts(run).personal or {};add("downs",Records.incident_count(run,own,"downs"));add("deaths",Records.incident_count(run,own,"deaths"))end
 end
 f.tot=tot;tot.dmg.note=Overview.overkill_note(tot.dmg.over,tot.dmg.n)
 -- a weapon is its template, as its name changes with the game's language or a patch: a match that kept only the name takes the template another
 -- of these kept with it, else the game's for that name; the newest name shows
 local W,wl2,with,nolo,T={},{},{},0,{}
 local function kept(lo,slot)local t=lo[slot.."_template"];return type(t)=="string"and t~=""and t or nil end
 for _,run in ipairs(ms)do local lo=Sum.loadout(run);for _,slot in ipairs({"melee","ranged"})do local n,t=lo[slot],kept(lo,slot);if t and type(n)=="string"then T[slot..":"..n]=t end end end
 for _,run in ipairs(ms)do local lo=Sum.loadout(run)
  if lo and (lo.melee or lo.ranged)then with[#with+1]=run.id
   for _,slot in ipairs({"melee","ranged"})do local n=lo[slot];if type(n)=="string"and n~=""then
    local named=slot..":"..n;local t=kept(lo,slot)or T[named];if t==nil then t=named_template(n)or false;T[named]=t end
    local key=slot..":"..(t or n);local x=W[key]
    if not x then x={slot=slot,template=t or nil,runs={}};W[key]=x;wl2[#wl2+1]=x end;x.n=n;x.runs[#x.runs+1]=run.id end end
  else nolo=nolo+1 end
 end
 table.sort(wl2,function(a,b)if #a.runs~=#b.runs then return #a.runs>#b.runs end;if a.slot~=b.slot then return a.slot=="melee"end;return a.n<b.n end)
 f.weapons,f.wd_runs,f.nolo=wl2,with,nolo
 return f
end
-- a mission's difficulty as the Dossier names it, Maelstrom counted in with its own
P.mode_label=mode_label
P.incident_count=Records.incident_count
function P.dossier(tracker)
 local all=Overview.runs(tracker);local chrono={};for i=#all,1,-1 do chrono[#chrono+1]=all[i]end
 local account={}
 for _,mode in ipairs(Nav.modes())do local ms={};for _,run in ipairs(chrono)do if Private.mode(run.context)==mode then ms[#ms+1]=run end end
  local a={};for _,s in ipairs(STATS)do a[s[1]]=holder(ms,s[1])end;account[mode]=a
 end
 local chars,list={},{}
 for _,run in ipairs(chrono)do local c=run.context;local id=tostring(c.character or "unknown")
  local ch=chars[id];if not ch then ch={id=id,cls=c.class,runs={},names={},first_seen={},seen=0};chars[id]=ch;list[#list+1]=ch end
  ch.runs[#ch.runs+1]=run;local n=c.character_name;if type(n)=="string"and n~=""then ch.names[n]=(ch.names[n]or 0)+1;ch.seen=ch.seen+1;ch.first_seen[n]=ch.first_seen[n]or ch.seen end
 end
 local basis=Times.basis()
 for _,ch in ipairs(list)do local ms=ch.runs;local N=#ms
  local names={};for n in pairs(ch.names)do names[#names+1]=n end
  table.sort(names,function(a,b)if ch.names[a]~=ch.names[b]then return ch.names[a]>ch.names[b]end;return ch.first_seen[a]<ch.first_seen[b]end)
  ch.name=names[1]or "Unknown Operative";ch.others={};for i=2,#names do ch.others[#ch.others+1]={n=names[i],k=ch.names[names[i]]}end
  table.sort(ch.others,function(a,b)return ch.first_seen[a.n]<ch.first_seen[b.n]end)
  ch.first,ch.last=ms[1],ms[N];ch.newest_ts=tostring(ms[N].started_at or "")
  -- the class the newest match knows, as an import may have kept none
  for i=N,1,-1 do local k=ms[i].context.class;if Overview.class_names[k]then ch.cls=k;break end end
  local fig=P.figures(ms);ch.won=fig.won
  for i=N,1,-1 do local lo=Sum.loadout(ms[i])
   if lo and (lo.keystone or lo.blitz)then ch.keystone=lo.keystone;ch.blitz=lo.blitz;break end end
  ch.tot=fig.tot;ch.enemies,ch.leth_runs,ch.leth_two,ch.leth_lost,ch.leth_imported=lethality(tracker,ms)
  ch.bests={}
  for _,mode in ipairs(Nav.modes())do local mm={};for _,run in ipairs(ms)do if Private.mode(run.context)==mode then mm[#mm+1]=run end end
   if #mm>0 then local row={n=#mm}
    for _,s in ipairs(STATS)do local k=s[1];local h=holder(mm,k);local n=0;for _,run in ipairs(mm)do if type(stat(run,k))=="number"then n=n+1 end end
     if h then local a=account[mode][k];row[k]={v=h[1],run=h[2],n=n,of=#mm,rec=a and a[2]==h[2]and "holds"or a and a[1]==h[1]and "equals"or nil}else row[k]={n=0,of=#mm}end
    end
    local best,cur,span=wins_in_a_row(mm);row.wins={v=best,run=span and span[2],from=span and span[1],going=span~=nil and span[2]==mm[#mm]and cur==best}
    ch.bests[mode]=row
   end
  end
  ch.weapons,ch.wd_runs,ch.nolo=fig.weapons,fig.wd_runs,fig.nolo
  local clears={}
  for _,mode in ipairs(Nav.modes())do local timed=Times.build(ms,mode,basis);local G,gl={},{}
   for _,run in ipairs(ms)do local c=run.context;if Private.mode(c)==mode then local key=c.mode.."|"..tostring(c.difficulty).."|"..tostring(c.mission_name)
    local g=G[key];if not g then g={map=tracker:run_mission_name(c),label=mode_label(c),diff=Times.dkey(c),mission=c.mission_name,runs={}};G[key]=g;gl[#gl+1]=g end;g.runs[#g.runs+1]=run end end
   for _,g in ipairs(gl)do local t=timed[g.diff]and timed[g.diff][g.mission];local row={map=g.map,label=g.label,n=#g.runs}
    if t then row.st="time";row.s=t.completion_time.seconds;row.run=t;row.mael=Overview.diff_label(t.context):find("Maelstrom",1,true)~=nil
    else local win;for _,run in ipairs(g.runs)do if run.victory then win=run end end
     if win then row.st="won";row.run=win;row.partial=true;for _,run in ipairs(g.runs)do if run.victory and run.full~=false then row.partial=false end end
     else row.st="lost";row.run=g.runs[#g.runs]end
    end
    clears[#clears+1]=row
   end
  end
  local rank={time=0,won=1,lost=2}
  table.sort(clears,function(a,b)if a.st~=b.st then return rank[a.st]<rank[b.st]end;if a.st=="time"then if Times.faster(a.run,b.run)then return true elseif Times.faster(b.run,a.run)then return false end end;return tostring(a.run.started_at)<tostring(b.run.started_at)end)
  ch.clears=clears
 end
 local corder={};for i,c in ipairs(Nav.classes)do corder[c]=i end
 table.sort(list,function(a,b)local x,y=corder[a.cls]or 99,corder[b.cls]or 99;if x~=y then return x<y end;return a.name<b.name end)
 local newest;for _,ch in ipairs(list)do if not newest or ch.newest_ts>newest.newest_ts then newest=ch end end
 return {chars=list,newest=newest and newest.id}
end
-- The dossier is counted once and kept on mod, as io_dofile reruns this file for every page, until the history is replaced or the runs, the
-- counting rules, the boss timing option, a mission's time or a saved match's damage figures change. The Dossier page reads it here, and a loading screen counts it ahead.
function P.dossier_kept(tracker)
 local d=tracker.data or {};local dcs=mod.io_doss or setmetatable({},{__mode="k"});mod.io_doss=dcs
 local key=table.concat({tostring(d.run_sequence),tostring(d.history_policy_revision),tostring(d.friend_tracking_revision),tostring(mod.io_times_revision),tostring((mod.io_display_options and mod.io_display_options()or {}).boss_map_timing)},"|")
 local dc=dcs[d]
 if not dc or dc.key~=key then dc={key=key,data=P.dossier(tracker)};dcs[d]=dc end
 return dc
end

local BOSS_ORDER={chaos_beast_of_nurgle=1,chaos_spawn=2,chaos_plague_ogryn=3,chaos_ogryn_houndmaster=4,hammer_captain=5,sword_captain=6,captain=6.5,renegade_captain=6.5,cultist_captain=6.5,
 renegade_twin_captain_two=7,renegade_twin_captain=8,renegade_wizard=9,chaos_daemonhost=10,chaos_daemonhost_torment=10,chaos_mutator_daemonhost=10}
local RITUAL=" %- Ritual stopped$"
-- reads only: the tracker's running_tallies would make the patch and mode's tally for the next save to keep
local function tally(tracker,patch,mode)return Nav.read(tracker.data,"running_tallies",patch or "Unknown patch",mode)or {}end
local older,where=Patch.older,Patch.label
-- every patch's store for the mode, oldest first; one copied into the next patch's when that began is marked, as the next already counts it
local function stores(tracker,name,cat,mode)
 local map=tracker.data[name]or {};local copied={}
 for _,e in ipairs(tracker.data.history_patch_carries or {})do local cats=type(e.policy)=="table"and e.policy.categories or {};if cats[cat]~=false and map[e.new]then copied[e.old]=true end end
 local list={};for p,modes in pairs(map)do if type(modes)=="table"and modes[mode]then list[#list+1]={p=p,v=modes[mode],copied=copied[p]}end end
 table.sort(list,function(a,b)return older(a.p,b.p)end);return list
end
-- One patch's own counts. A stats group made from another starts as a copy of its tallies, and Games and Wins beside them count only the
-- group's own matches: what the old group holds is taken off each count, as All Patches takes it off, and each best is kept as it is
local COUNT_FIELDS={"games","wins","clutch_wins","full_clutch_wins","semi_clutch_wins"}
local function less(n,old)return math.max(0,(tonumber(n)or 0)-(tonumber(old)or 0))end
local function shallow(t)local o={};for k,v in pairs(t)do o[k]=v end;return o end
local function own_tally(tracker,patch,mode)
 local v=tally(tracker,patch,mode);local old=patch and Nav.copied_from(tracker,patch,"tallies");if not old then return v end
 local o=tally(tracker,old,mode);local tl=shallow(v)
 if v.psyker_total~=nil then tl.psyker_total=less(v.psyker_total,o.psyker_total)end
 if v.psyker_detonating~=nil then tl.psyker_detonating=less(v.psyker_detonating,o.psyker_detonating)end
 if v.repeats then tl.repeats={};for n,c in pairs(v.repeats)do tl.repeats[n]=less(c,(o.repeats or {})[n])end end
 if v.leave_abuse then tl.leave_abuse={};for id,e in pairs(v.leave_abuse)do local q=(o.leave_abuse or {})[id]or {};local x=shallow(e)
  x.count=less(e.count,q.count);x.failed=less(e.failed,q.failed);if e.bot_clutches then x.bot_clutches=less(e.bot_clutches,q.bot_clutches)end
  if x.count>0 or x.failed>0 or (x.bot_clutches or 0)>0 then tl.leave_abuse[id]=x end end end
 if v.allies then tl.allies={};for id,e in pairs(v.allies)do local q=(o.allies or {})[id]or {};local x=shallow(e)
  for _,k in ipairs(COUNT_FIELDS)do if e[k]then x[k]=less(e[k],q[k])end end;if x.games~=0 then tl.allies[id]=x end end end
 return tl
end
local function own_bosses(tracker,patch,mode)
 local groups=tracker.data.boss_tallies or {};local key=patch or "Unknown patch";local entries=groups[key]and groups[key][mode]or {}
 local old=patch and Nav.copied_from(tracker,patch,"tallies");local o=old and groups[old]and groups[old][mode]
 if not o then return entries end
 local out={};for id,e in pairs(entries)do local q=o[id]or {};local x=shallow(e);x.count=less(e.count,q.count);x.weakened=less(e.weakened,q.weakened);if x.count>0 then out[id]=x end end
 return out
end
local CLUTCH_BESTS={{"clutch_episodes","clutch_record_class"},{"full_clutch_episodes","full_clutch_record_class"},{"semi_clutch_episodes","semi_clutch_record_class"},{"failed_clutches_game","failed_clutch_record_class"}}
-- All Patches: counts add up over the patches, a best is the highest, kept with the oldest patch that reached it
local function all_tallies(tracker,mode)
 local tl={psyker_total=0,psyker_detonating=0,repeats={},allies={},leave_abuse={}}
 for _,s in ipairs(stores(tracker,"running_tallies","tallies",mode))do local v=s.v
  if not s.copied then tl.psyker_total=tl.psyker_total+(tonumber(v.psyker_total)or 0);tl.psyker_detonating=tl.psyker_detonating+(tonumber(v.psyker_detonating)or 0)
   for n,c in pairs(v.repeats or {})do tl.repeats[n]=(tl.repeats[n]or 0)+(tonumber(c)or 0)end
   for id,e in pairs(v.leave_abuse or {})do local x=tl.leave_abuse[id]or {count=0,failed=0};tl.leave_abuse[id]=x;x.name=e.name or x.name
    x.count=x.count+(e.count or 0);x.failed=x.failed+(e.failed or 0);if e.bot_clutches then x.bot_clutches=(x.bot_clutches or 0)+e.bot_clutches end end
  end
  for id,e in pairs(v.allies or {})do local x=tl.allies[id]or {games=0,wins=0,clutch_wins=0};tl.allies[id]=x;x.name=e.name or x.name;x.personal=x.personal or e.personal
   if not s.copied then for _,k in ipairs({"games","wins","clutch_wins","full_clutch_wins","semi_clutch_wins"})do if e[k]then x[k]=(x[k]or 0)+e[k]end end end
   for _,b in ipairs(CLUTCH_BESTS)do if (e[b[1]]or 0)>(x[b[1]]or 0)then x[b[1]]=e[b[1]];x[b[2]]=e[b[2]];x[b[1].."_patch"]=s.p end end
  end
 end
 return tl
end
function P.team(tracker,patch,mode,all)
 local t={bosses={},rituals={},clutches={},quiet=0,more=0,fun={},leave={},leave_total=0,bots={}}
 local entries=own_bosses(tracker,patch,mode)
 if all then entries={};for _,s in ipairs(stores(tracker,"boss_tallies","tallies",mode))do if not s.copied then for id,e in pairs(s.v)do
  local x=entries[id]or {label=e.label,count=0,weakened=0};entries[id]=x;x.count=x.count+(e.count or 0);x.weakened=x.weakened+(e.weakened or 0)end end end end
 -- breeds of one name are one row, as the event Daemonhost with the other
 local named={}
 for id,e in pairs(entries)do local label=tostring(e.label or "Unknown Boss");local ritual=label:find(RITUAL)~=nil
  local name=(ritual or label:find("^Hexbound"))and label or Catalog.current(id,label);local x=named[name]or {n=0,weak=0,order=99,ritual=ritual};named[name]=x
  x.n=x.n+(e.count or 0)-(e.weakened or 0);x.weak=x.weak+(e.weakened or 0);x.order=math.min(x.order,BOSS_ORDER[id]or 99)
 end
 for name,x in pairs(named)do local v=tostring(x.n)..(x.weak>0 and " · "..x.weak.." Weakened"or "")
  if x.ritual then t.rituals[#t.rituals+1]={(name:gsub(RITUAL,"")),v}else t.bosses[#t.bosses+1]={name,v,x.order}end
 end
 table.sort(t.bosses,function(a,b)if a[3]~=b[3]then return a[3]<b[3]end;return a[1]<b[1]end)
 local tl=all and all_tallies(tracker,mode)or own_tally(tracker,patch,mode)
 local people=P.allies(tl.allies)
 local cn=Overview.class_name
 local function at(e,k)local p=all and e[k.."_patch"];return p and " · "..where(p)or ""end
 for _,e in ipairs(people)do if (e.clutch_wins or 0)>0 then
  local rows={{"Missions Won With A Clutch",tostring(e.clutch_wins)},{"Most Clutches In One Win",(e.clutch_episodes or 0).." · "..cn(e.clutch_record_class)..at(e,"clutch_episodes")}}
  if (e.full_clutch_episodes or 0)>0 then rows[#rows+1]={"Most Full Clutches In One Win",e.full_clutch_episodes.." · "..cn(e.full_clutch_record_class)..at(e,"full_clutch_episodes")}end
  if (e.semi_clutch_episodes or 0)>0 then rows[#rows+1]={"Most Semi-Clutches In One Win",e.semi_clutch_episodes.." · "..cn(e.semi_clutch_record_class)..at(e,"semi_clutch_episodes")}end
  if (e.failed_clutches_game or 0)>0 then rows[#rows+1]={"Most Failed Clutches In One Loss",e.failed_clutches_game.." · "..cn(e.failed_clutch_record_class)..at(e,"failed_clutches_game")}end
  t.clutches[#t.clutches+1]={name=(Name.shown(e.name)or "Steam Name Unavailable")..(e.personal and " (You)"or ""),me=e.personal==true,wins=e.clutch_wins,rows=rows}
 elseif not e.personal then t.quiet=t.quiet+1 end end
 table.sort(t.clutches,function(a,b)if a.me~=b.me then return a.me end;if a.wins~=b.wins then return a.wins>b.wins end;return a.name<b.name end)
 while #t.clutches>10 do table.remove(t.clutches);t.more=t.more+1 end
 local fun=t.fun
 local fi=not all and Nav.read(tracker.data,"mode_streaks",patch or "Unknown patch",mode)or {}
 if all then local n=0;for _,s in ipairs(stores(tracker,"mode_streaks","streaks",mode))do if not s.copied then n=n+(s.v.field_improv_missing_total or 0)end end;fi={field_improv_missing_total=n}end
 local old=not all and patch and Nav.copied_from(tracker,patch,"streaks")
 if old then fi={field_improv_missing_total=less(fi.field_improv_missing_total,(Nav.read(tracker.data,"mode_streaks",old,mode)or {}).field_improv_missing_total)}end
 if (fi.field_improv_missing_total or 0)>0 then fun[#fun+1]={"Veterans Without Field Improvisation",tostring(fi.field_improv_missing_total)}end
 if (tonumber(tl.psyker_total)or 0)>0 then
  fun[#fun+1]={"Psykers Who Detonated",tostring(tl.psyker_detonating or 0)};fun[#fun+1]={"Psykers In Your Teams",tostring(tl.psyker_total)}
  -- repeats[n] counts the psykers with n detonations or more, so each row takes off the next
  local reps=tl.repeats or {};local ns={};for n,v in pairs(reps)do if (tonumber(v)or 0)>0 then ns[#ns+1]=tonumber(n)end end;table.sort(ns)
  for _,n in ipairs(ns)do local k=(tonumber(reps[tostring(n)])or 0)-(tonumber(reps[tostring(n+1)])or 0);if k>0 then fun[#fun+1]={"Psykers With "..n.." Detonations",tostring(k)}end end
 end
 local s=Nav.kept_incident_summary(tracker,not all and patch or nil,mode)
 -- on All Patches a record names the patch its mission was played on
 local byid;local function set_in(id)if not all or not id then return ""end
  if not byid then byid={};for _,run in ipairs(tracker.data.run_history or {})do if run.id~=nil then byid[run.id]=run end end end
  local run=byid[id];return run and run.context and " · "..where(run.context.patch)or ""end
 for _,f in ipairs({{"lethal_kicks","Downed After A Specialist Kick"},{"murders","Murders"},{"suicides","Suicides"}})do
  local team=s.best["team_"..f[1].."_mission"]
  if (team or 0)>0 then fun[#fun+1]={f[2]..", Team, Most In One Mission",tostring(team)..set_in(s.record_runs["team_"..f[1].."_mission"]),s.record_runs["team_"..f[1].."_mission"]}
   local own,other=s.best["personal_"..f[1].."_mission"]or 0,s.best["teammate_"..f[1].."_mission"]or 0
   if math.max(own,other)>0 then local mine=own>=other;local id=mine and "personal_"..f[1].."_mission"or "teammate_"..f[1].."_mission";local src=s.sources[id]or {}
    local who=mine and "You"or Name.shown(src.friend_name);fun[#fun+1]={f[2]..", Top Operative, Most In One Mission",math.max(own,other).." · "..cn(src.class)..(who and " ("..who..")"or "")..set_in(s.record_runs[id]),s.record_runs[id]}
   end
  end
 end
 -- only Havoc matches write these, private ones into the Private tally
 do local rows={};for _,e in pairs(tl.leave_abuse or {})do rows[#rows+1]=e end;table.sort(rows,function(a,b)return (a.name or "")<(b.name or "")end)
  for _,e in ipairs(rows)do if (e.count or 0)>0 then t.leave_total=t.leave_total+e.count;t.leave[#t.leave+1]={Name.shown(e.name)or "Steam Name Unavailable",P.left_times(e.count)..((e.failed or 0)>0 and " · "..e.failed.." Failed"or "")}end
   if (e.bot_clutches or 0)>0 then t.bots[#t.bots+1]={Name.shown(e.name)or "Steam Name Unavailable",tostring(e.bot_clutches)}end end
 end
 t.named=Nav.show_leave_abuse();return t
end

function P.friends(tracker,patch,mode,all)
 local rows=mod.io_friend_rows and mod.io_friend_rows(not all and patch or nil,mode)or {}
 local out={}
 for _,r in ipairs(rows)do local s=r.stats or {};local games=s.games or 0
  local f={id=r.id,name=r.name,info={},clutch={},enemies={}}
  f.info[#f.info+1]={"Missions Together",tostring(games)};f.info[#f.info+1]={"Wins Together",tostring(s.wins or 0)}
  f.info[#f.info+1]={"Win Rate With You",games>0 and string.format("%.1f%%",100*(s.wins or 0)/games)or DASH}
  local best,class;for id,x in pairs(s.classes or {})do if id~="unknown"and (x.games or 0)>=5 and (not best or x.wins*best.games>best.wins*x.games or x.wins*best.games==best.wins*x.games and x.games>best.games)then best=x;class=id end end
  f.info[#f.info+1]={"Most Successful Class",best and Overview.class_name(class)or DASH}
  f.info[#f.info+1]={"Class Win Rate",best and string.format("%.1f%%",100*best.wins/best.games).." Of "..best.games or DASH}
  local cn=Overview.class_name
  f.clutch[#f.clutch+1]={"Missions Won With A Clutch",tostring(s.clutch_wins or 0)}
  for _,k in ipairs({{"clutch_episodes","Most Clutches In One Win","clutch_record_class"},{"full_clutch_episodes","Most Full Clutches In One Win","full_clutch_record_class"},{"semi_clutch_episodes","Most Semi-Clutches In One Win","semi_clutch_record_class"},{"failed_clutches_game","Most Failed Clutches In One Loss","failed_clutch_record_class"}})do
   if (s[k[1]]or 0)>0 then local p=s[k[1].."_patch"];f.clutch[#f.clutch+1]={k[2],s[k[1]].." · "..cn(s[k[3]])..(p and " · "..where(p)or "")}end end
  -- breeds of one name, as a mutator's Pox Hound is, are one enemy
  local named={}
  for eid,e in pairs(s.enemies or {})do if (e.downs or 0)+(e.deaths or 0)>0 or (e.count or 0)>0 then local n=Catalog.current(eid,e.label or "Unknown Enemy");local x=named[n]
   if x then x.down=(x.down or 0)+(e.downs or 0);x.death=(x.death or 0)+(e.deaths or 0);x.count=x.count+(e.count or 0)
   else x={n=n,down=e.downs,death=e.deaths,count=e.count or 0};named[n]=x;f.enemies[#f.enemies+1]=x end end end
  table.sort(f.enemies,function(a,b)if a.count~=b.count then return a.count>b.count end;return a.n<b.n end)
  out[#out+1]=f
 end
 local tracked=tracker.data.friend_tracking and tracker.data.friend_tracking.tracked or {}
 -- tracked players get stats only while Stats For Tracked Players is on
 local n=0;if mod:get("friend_stats_scope")~="off"then for _ in pairs(tracked)do n=n+1 end end
 return out,n
end

local function melee_of(run)return Sum.loadout(run)end
local armour_hits=Sum.hits
-- run.damage on a saved log decodes its file. Saved logs never change in place (save, delete, reset and merges bring new tables), so the table keys its totals.
-- Kept on mod because io_dofile reruns this file for every page; the hub warm-up fills the same cache.
mod.io_saved_armour=mod.io_saved_armour or setmetatable({},{__mode="k"})
local saved_hits=mod.io_saved_armour
-- an unreadable match file counts as no hits, cached so it is not read again
local function saved_armour(run)local a=saved_hits[run];if not a then local ok,h=pcall(armour_hits,run);a=ok and h or armour_hits(nil);saved_hits[run]=a end;return a end
-- the whole session where the counter kept it (all_*), else the last burst alone, as older saves have it. While Hitting is the rate over
-- the bursts the counter timed (dps_counter.lua), the open one with them; a save from before bursts were timed divides by its bare gaps
local function dps(state)if not state or not state.first or not state.last then return end;local tot=state.all_total or state.total or 0;local hits=state.all_hits or state.hits or 0
 if state.burst_hits then local n,d,timed=state.burst_hits,state.timed_span or 0,state.timed_total or 0;if n>1 then d=d+(state.last-state.first)*n/(n-1);timed=timed+(state.burst_total or 0)end;return {total=tot,hits=hits,dur=d,wh=d>0 and timed/d or nil}end
 local d=(state.all_span or 0)+state.last-state.first;return {total=tot,hits=hits,dur=d,wh=d>0 and tot/d or nil}end
-- the first saved logs kept no loadout, only the melee weapon the session started with
local function first_melee(c)if c.category=="melee"then return Labels.weapon(c.weapon)end end
function P.bench_session(run,id,live)
 local lo=melee_of(run);local c=run.context or {};local arm=live and armour_hits(run)or saved_armour(run);local d=dps(run.psyk_dps)
 local single=run.records and run.records.single_hit
 return {id=id,live=live,run=run,weapon=lo.melee or first_melee(c)or "Unknown Weapon",blessings=lo.melee_blessings,perks=lo.melee_perks,op=c.character_name or "Unknown Operative",cls=c.class,
  arm=arm,dps=d,dmg=arm.all.dmg,hits=arm.all.n,any=d and d.hits or arm.all.n,best=single,dur=d and d.dur or 0,label=c.mission_display_name}
end
-- While Hitting, the time it covers and the best hit, from the session's melee hits where its timeline kept them; the counter it saved
-- also took in bleeds, shots and grenades, so it stands only for a session with no timeline
function P.bench_melee(s,d)if d and d.count then s.dps=dps(d.count);s.dur=s.dps and s.dps.dur or 0;s.best=d.top end end
-- the main file keeps the summary, counted over frames in the hub
local function summary(data)if mod.io_psyk_summary then return mod.io_psyk_summary(data)end end
-- Each session's mission figures are its own loadout's (s.own) or, when that loadout was never taken into a mission, its weapon's.
function P.psyk(tracker)
 local session=mod.io_psykhanium and mod.io_psykhanium()
 local m=session and session.mission
 local out={saved={},held={}}
 if m then
  local state=mod.io_collectors and mod.io_collectors.dps_snapshot and mod.io_collectors:dps_snapshot()
  local run={context=m.context,damage=m.damage,psyk_dps=state or m.psyk_dps,records=m.record_values}
  out.live=P.bench_session(run,"live",true)
 end
 local logs=mod.io_psykhanium_logs and mod.io_psykhanium_logs();local hist=logs and logs.data and logs.data.run_history or {}
 for i=#hist,1,-1 do local run=hist[i];if run.context then out.saved[#out.saved+1]=P.bench_session(run,"log"..tostring(run.id or i),false)end end
 for _,run in ipairs(mod.io_held_sessions or {})do local s=P.bench_session(run,run.id,false);s.held=true;out.held[#out.held+1]=s end
 local cur=out.live or out.held[1]or out.saved[1]
 if cur then
  local sum,progress=summary(tracker and tracker.data)
  if not sum then out.counting=progress and string.format("Counting your missions, %d of %d.",progress.done,progress.total)or "Your missions are counted next time you are in the Mourningstar."end
  local all={cur};for _,s in ipairs(out.held)do all[#all+1]=s end;for _,s in ipairs(out.saved)do all[#all+1]=s end
  for _,s in ipairs(all)do s.mis,s.own=Sum.pick(sum,s.weapon,s.blessings,s.perks,melee_of(s.run))end
  -- sessions of one weapon go by its newest name, as names change with the game's language
  local names,called={},{};for _,s in ipairs(all)do local lo=melee_of(s.run);local t=lo.melee_template;if t and Labels.known(lo.melee)then names[t]=names[t]or lo.melee;called[lo.melee]=names[t]end end
  for _,s in ipairs(all)do s.weapon=called[s.weapon]or s.weapon end
  out.same={runs=cur.mis and cur.mis.runs or 0,diffs=Sum.diffs(cur.mis),data=cur.mis,own=cur.own}
  local rows,rseen={},{}
  for _,s in ipairs(all)do if not rseen[s.weapon]then rseen[s.weapon]=true;rows[#rows+1]=s end end
  out.rows=rows
 end
 return out
end
-- Takes in every saved log that keeps its melee hits and decodes at most one other a call; true once every log the tab reads is cached.
function P.warm()
 local logs=mod.io_psykhanium_logs and mod.io_psykhanium_logs();local hist=logs and logs.data and logs.data.run_history or {}
 for _,run in ipairs(hist)do if run.context and not saved_hits[run]then local kept=Sum.kept(run);saved_armour(run);if not kept then return false end end end
 return true
end
return P
