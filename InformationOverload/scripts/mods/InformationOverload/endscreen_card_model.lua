-- Information Overload: the End Screen card's figures, in the shape its layout draws: the mission, each operative's plate and card, your
-- averages, the records broken and every down and death. Built once a mission from the debrief's model, the scoreboard's squad rows, the
-- squad's damage and kill tables and the mission clock's minutes.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local Team=mod:io_dofile(base.."team_damage")
local Times=mod:io_dofile(base.."mission_times")
local Overview=mod:io_dofile(base.."io_overview")
local clean=mod:io_dofile(base.."display_name").name
local Icons=mod:io_dofile(base.."weapon_icons")
local Squad=mod:io_dofile(base.."squad_builds")
local Clutch=mod:io_dofile(base.."clutch_tracking")
local Party
local function party_kills(p,counts)Party=Party or mod:io_dofile(base.."party_records");return Party.kills(p,counts)end
local commas=Overview.commas
local Card,Warm
local function card()Card=Card or mod:io_dofile(base.."endscreen_card");return Card end
local X={icons_arrived=Icons.arrived,icons_redraw=Icons.redraw}
local ARMOUR={unarmored="Unarmoured",disgustingly_resilient="Infested",berserker="Maniac",resistant="Unyielding",armored="Flak",super_armor="Carapace",unknown="Unknown"}
-- the records' short names, as the card's tiles have room for
local SHORT={["Most Damage In A Mission"]="Most Damage",["Most Kills In A Mission"]="Most Kills",["Most Elites In A Mission"]="Most Elites",
 ["Most Specials In A Mission"]="Most Specials",["Most Bosses In A Mission"]="Most Bosses"}
local function short(l)return SHORT[l]or l end
local day=mod:io_dofile(base.."stamp_dates").day
local function txt(s)return {s=s or "",syn=false}end
local clock=Times.clock
-- a time as the card writes it: the server's to the millisecond, the mission clock's to the second, an estimate to the nearest second with its ~
local function time_text(s,backend,est)if not s then return nil end;if est then return Times.estimate_text(s)end;return backend and Times.format(s)or clock(s)end
-- a figure as the tile rounds it, so the margin is the gap between the two figures shown and a tie shows none
local function shown(s,time,backend,est)if not time then return tonumber(string.format("%.0f",s))end;if est then return math.floor(math.max(0,s)+.5)end;if backend then return math.floor(math.max(0,s)*1000+.5)/1000 end;return math.max(0,math.floor(s))end
-- one record or class best as a tile: the figure, what it beat and by how much, whose and where the old one was
local function entry(tracker,e)
 local t={label=short(e.label),how=e.how}
 if e.time then t.value=time_text(e.v,e.backend,e.est);if e.prev then t.prev=time_text(e.prev,e.backend,e.prev_est);local d=shown(e.prev,true,e.backend,e.prev_est)-shown(e.v,true,e.backend,e.est);if d>0 then t.delta="-"..time_text(d,e.backend,e.est or e.prev_est)end end
 else t.value=commas(e.v);if e.prev then t.prev=commas(e.prev);local d=shown(e.v)-shown(e.prev);if d>0 then t.delta="+"..commas(d)end end end
 local r=e.who;if r then local wc=r.context or {};t.who=txt(clean(wc.character_name)or "Operative");t.date=day(r.started_at);if not e.time then t.mission=txt(tostring(tracker:run_mission_name(wc)))end end
 return t
end
-- an operative's useful damage by armour, largest first, and their melee, ranged, damage over time and other split
local function armour(team,id)
 if not team then return {},{0,0,0,0}end
 local useful=Team.summary(team,id,"total").useful or 0;local list={}
 for key in pairs(Team.armours(team))do local u=Team.summary(team,id,"total",key).useful or 0;if u>0 then list[#list+1]={ARMOUR[key]or "Unknown",u}end end
 table.sort(list,function(a,b)if a[2]~=b[2]then return a[2]>b[2]end;return a[1]<b[1]end);for i=#list,7,-1 do list[i]=nil end
 local mel,ran,dot=Team.summary(team,id,"melee").useful or 0,Team.summary(team,id,"ranged").useful or 0,Team.summary(team,id,"dot").useful or 0
 return list,{mel,ran,dot,math.max(0,useful-mel-ran-dot)}
end
-- an operative's three most killed enemies, named as the other lists name them
local Catalog;local function shown(id,l)Catalog=Catalog or mod:io_dofile(base.."enemy_catalog");return type(Catalog)=="table"and type(Catalog.current)=="function"and Catalog.current(id,l)or l end
-- counts: the match's kills by enemy, kept apart from the party's records once the mission ends; party holds them itself while it runs and in an older save
local function most(party,id,counts)
 local from=type(counts)=="table"and type(counts.members)=="table"and counts.members[id]and counts or party
 local p=from and from.members and from.members[id];if not p then return {}end
 local by={};for _,k in pairs(party_kills(p,from))do local l=shown(k.enemy,k.label or "Unknown Enemy");by[l]=(by[l]or 0)+(k.count or 0)end
 local list={};for l,v in pairs(by)do if v>0 then list[#list+1]={l,v}end end
 table.sort(list,function(a,b)if a[2]~=b[2]then return a[2]>b[2]end;return a[1]<b[1]end);for i=#list,4,-1 do list[i]=nil end
 return list
end
-- an operative's biggest hits this mission: single target, melee cleave and explosion, nil where they had none
local Executions,Timeline=mod:io_dofile(base.."hyper_critical"),mod:io_dofile(base.."combat_timeline")
local function hits(party,id,run,you)
 local p=party and party.members and party.members[id];local b=p and p.best or {}
 local function v(k)return b[k]and b[k].value and math.floor(b[k].value+.5)or nil end
 -- a match saved before explosions were kept apart holds its biggest explosion as its single-target hit too, so that one is left out
 local single=b.single_hit and b.single_hit.category~="explosion"and not Executions.saved_execution(run,id,you,b.single_hit,Timeline,Squad.builds)and v("single_hit")or nil
 return {single=single,cleave=not (b.melee_cleave and b.melee_cleave.targets==1)and v("melee_cleave")or nil,blast=v("explosive_single_hit")}
end
-- your own useful damage in the squad's damage table, over each entry of yours, nil when it holds none of yours
local function own_useful(team,c)
 local n;for id,p in pairs(team and team.members or {})do if id~="unknown_operative"and (p.personal==true or tostring(id)==tostring(c.character))then n=(n or 0)+(Team.summary(team,id,"total").useful or 0)end end
 return n
end
-- f: the finished mission as the scoreboard holds it; run: its saved copy or nil; D: the debrief's model of it; rows: the scoreboard's squad
-- rows, yours first; team and party: the squad's damage and kill tables; seconds: the mission's length;
-- untimed: that length is only the clock the match was on, as nothing timed it
function X.model(tracker,f,run,D,rows,team,party,seconds,counts,untimed)
 local src=run or f.m;local c=src.context or f.m.context or {};counts=counts or {}
 local E=card()
 local M={result=D.won and "won"or "lost",map=txt(D.map or ""),diff=txt(D.diff or ""),date=D.date or "",secs=seconds or 0,records={},classBests={},events={}}
 -- what the figures a minute are over: a late join's or a rejoin's only the time it was there for
 M.rate_secs=Times.rate_seconds(src,seconds,Times.basis())or 0
 -- a saved match keeps the squad's builds in its file
 local L=Squad.builds(src,c);local roster=c.operative_roster or {}
 local mins=team and Team.minutes(team,src.timing_origin)
 local idx={}
 M.squad={}
 local clutch=Clutch.shown(src,D.won==true)
 -- a match you quit with nothing done, your own roster row left and never back, no clear time, no kills and no damage, has no End Screen, as the game shows none
 local mine;for id,ro in pairs(roster)do if type(ro)=="table"and (ro.personal==true or tostring(id)==tostring(c.character))then mine=ro end end
 local busy=(tonumber(src.kills)or 0)>0 or (D.kills and D.kills.total or 0)>0 or (own_useful(team,c)or 0)>0
 for _,r in ipairs(rows or {})do if r.you and ((r.damage or 0)>0 or (r.kills or 0)>0)then busy=true end end
 M.left_alone=mine~=nil and mine.left==true and not D.won and (seconds==nil or untimed==true)and not busy
 -- a teammate who left having done nothing, such as the slot a bot took over, gets no plate; your own stays, as a match you quit keeps you as left
 local kept={};for _,r in ipairs(rows or {})do if r.you or not (r.left and (r.damage or 0)<=0 and (r.kills or 0)<=0)then kept[#kept+1]=r end end;rows=kept
 -- with no squad rows to hand, your own plate from the debrief's figures; damage or kills the match never saved stay unknown, the dash
 local unsaved
 if #rows==0 then local k,by=D.kills or {},{};for _,row in ipairs(k.rows or {})do by[row[1]]=row[2]end
  unsaved={dmg=not team,kills=type(src.kills)~="number"and type(src.kill_categories)~="table"}
  rows={{id=tostring(c.character),you=true,name=clean(c.character_name)or "Your Operative",class=D.class,damage=own_useful(team,c)or 0,kills=k.total or 0,
   lesser=by.Horde or 0,elites=by.Elites or 0,specials=by.Specials or 0,monst=by.Bosses or 0,downs=D.you and D.you[1]or 0,deaths=D.you and D.you[2]or 0,share=1}}
 end
 for i,r in ipairs(rows)do if i>4 then break end
  local lo=L[r.id]or (r.you and (L[tostring(c.character)]or L[c.character_name]))or {}
  local inc=r.you and counts.personal or counts.members and counts.members[r.id]and counts.members[r.id].counts or {}
  local ro=roster[r.id]or roster[tonumber(r.id)or false]or {}
  local op={id=r.id,own=r.you==true,lvl=tonumber(ro.level),name=txt(r.name),acct=(ro.friend_name or ro.steam_name)and txt(ro.friend_name or ro.steam_name)or nil,cls=r.class or "",arch=r.arch,dmg=r.damage,boss=r.boss,ws=r.weak,crit=r.crit,lesser=r.lesser,elites=r.elites,
   specials=r.specials,monst=r.monst,ranged=r.ranged,melee=r.melee,kills=r.kills,downs=r.downs,deaths=r.deaths,share=r.share,hp_lost=r.hp_lost,
   weapons={melee=type(lo.melee)=="string"and lo.melee~=""and txt(lo.melee)or nil,ranged=type(lo.ranged)=="string"and lo.ranged~=""and txt(lo.ranged)or nil},
   icons=setmetatable({},{__index=function(_,slot)return type(lo[slot])=="string"and Icons.of(lo[slot])or nil end}),
   disabled=not (Team.other_mod(src)and inc.pounces==nil and inc.nets==nil and inc.mutant_charges==nil)and {pounces=inc.pounces or 0,nets=inc.nets or 0,mutant=inc.mutant_charges or 0}or nil}
  local typed=(op.lesser or 0)+(op.elites or 0)+(op.specials or 0)+(op.monst or 0)
  op.clutch_line=Clutch.text(clutch[r.you and "me"or tostring(r.id)])
  op.kinds={{"Horde",op.lesser},{"Elites",op.elites},{"Specials",op.specials},{"Bosses",op.monst}}
  if op.kills and op.kills>typed then op.kinds[5]={"No Type",op.kills-typed}end
  op.armour,op.split=armour(team,r.id)
 -- useful damage, for Minute By Minute and Boss Damage against your average; boss damage only from a
  -- match that kept the void shield apart, as the average's matches did
  if team then op.useful=op.dmg and (Team.summary(team,r.id,"total").useful or 0);if team.shield_partition then op.boss_useful=Team.summary(team,r.id,"boss").useful or 0 end end
  op.most=most(party,r.id,src.enemy_kill_counts or f.m.enemy_kill_counts);op.hits=hits(party,r.id,src,r.you)
  -- what their figures a minute are over: a teammate's the time they were there for, false when that is not known
  if r.you then op.rate_secs=M.rate_secs else op.rate_secs=Times.operative_seconds(src,r.id,seconds,Times.basis())or false end
  local kd=team and Team.kinds(team,r.id,"useful")
  op.kindDmg=kd and {horde=kd.lesser,elite=kd.elites,special=kd.specials,boss=kd.monst}or nil
  -- in a match that kept its minutes every operative has them, one with none of their own an empty clock, so picking them keeps the clock
  local m=mins and mins.members[r.id];op.minutes=m and {dmg=m.useful,kills=m.kills}or mins and {dmg={},kills={}}or nil
  M.squad[#M.squad+1]=op;idx[r.id]=#M.squad
 end
 if #M.squad==1 and M.squad[1].dmg then M.squad[1].share=1 end
 if unsaved and M.squad[1]then local o=M.squad[1];if unsaved.dmg then o.dmg,o.share=nil,nil end;if unsaved.kills then o.kills=nil end end
 -- your kills by type against your average there, as the debrief reads them
 local me=M.squad[1]
 if me and D.kills and D.kills.n>0 then local by={}
  for _,row in ipairs(D.kills.rows)do by[row[1]]=row[3]end
  for _,k in ipairs(me.kinds)do k[3]=by[k[1]]end
 end
 -- your averages from the debrief's figures, worded as every average row is; damage and kills by how far off, the rest by how many
 local rows_avg={};local n=0
 for _,r in ipairs(D.avg or {})do local pct=r.l=="Damage"or r.l=="Kills"
  if r.mean then local a=E.avgRow(r.l,r.v,r.mean,pct,not pct);a.rate=r.rate;rows_avg[#rows_avg+1]=a;n=math.max(n,r.n or 0)else rows_avg[#rows_avg+1]={l=r.l,text=E.commas(r.v)}end
 end
 M.avg={n=n,rows=rows_avg}
 -- Boss Damage goes before the downs, its average put in by X.boss_average from the matches before this one
 if me and #rows_avg>0 then local at=#rows_avg+1
  for i,r in ipairs(rows_avg)do if r.l=="Downs"or r.l=="Deaths"or r.l=="Disabled"then at=i;break end end
  local v=me.boss_useful or me.boss
  table.insert(rows_avg,at,{l="Boss Damage",text=E.commas(v)})
  if type(v)=="number"then M.boss={list=D.before or {},i=1,sum=0,n=0,at=at,v=v}end
 end
 for _,e in ipairs(D.records or {})do M.records[#M.records+1]=entry(tracker,e)end
 for _,e in ipairs(D.class_records or {})do M.classBests[#M.classBests+1]=entry(tracker,e)end
 -- downs and deaths: whose, as a squad index from 1, a left player's 0 and named, on the others' lane, at the times the debrief placed them;
 -- an event it could not place keeps no time, so the card shows it in order untimed rather than at 0:00
 for n,e in ipairs(D.events or {})do
  local who=e.you and 1 or (e.id and idx[e.id])or 0;local t=type(e.t)=="number"and e.t or nil
  M.events[#M.events+1]={who=who,name=who<1 and txt(e.name or "Teammate")or nil,outcome=e.outcome,t=t,diedT=t and type(e.died_t)=="number"and e.died_t or nil,n=n,cause=e.what and txt(e.what)or nil}
 end
 table.sort(M.events,function(a,b)if (a.t==nil)~=(b.t==nil)then return b.t==nil end;if a.t and a.t~=b.t then return a.t<b.t end;return a.n<b.n end)
 for _,e in ipairs(M.events)do e.n=nil end
 -- the length the times are drawn over, when it is not the match's own
 local last,n=0,mins and mins.count or 0;for _,e in ipairs(M.events)do last=math.max(last,e.t or 0,e.diedT or 0)end
 M.span=Times.trial_length(src,last);if M.span and M.span<=(n-1)*60 then M.span=n*60 end
 return M
end
-- Boss Damage against your average: what each earlier match at this difficulty keeps on its line or the Mourningstar read ahead, and only for
-- one it has not reached, what its file holds, at most budget files a call (nil for no limit); true once every one is in, or one failed, and a
-- second true on the call that finished it, so the card is laid out again once
local function boss_step(b,budget)
 Warm=Warm or mod:io_dofile(base.."warm_parts")
 local read=0
 while b.i<=#b.list do local run=b.list[b.i];local w=Warm.boss_of(run)
  if not w then if budget and read>=budget then return true end;read=read+1;w=Warm.read_boss(run)end
  if type(w.mine)=="number"then b.sum,b.n=b.sum+w.mine,b.n+1 end;b.i=b.i+1
 end
end
function X.boss_average(M,budget)
 local b=M.boss;if not b or b.done then return true end
 local ok,more=pcall(boss_step,b,budget);if ok and more then return false end
 b.done=true
 if ok and b.n>0 then M.avg.rows[b.at]=card().avgRow("Boss Damage",b.v,b.sum/b.n,true,false)end
 return true,true
end
-- what the model otherwise loads the first time a card needs it
function X.preload()Party=Party or mod:io_dofile(base.."party_records");card();Catalog=Catalog or mod:io_dofile(base.."enemy_catalog");Warm=Warm or mod:io_dofile(base.."warm_parts")end
return X
