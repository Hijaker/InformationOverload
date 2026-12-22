-- Information Overload: the End Screen's Mission Debrief figures, read from the run just saved and the history before it; the card lays them out.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local Records=mod:io_dofile(base.."records")
local Imported=mod:io_dofile(base.."imported_records")
local Overview=mod:io_dofile(base.."io_overview")
local Times=mod:io_dofile(base.."mission_times")
local clean=mod:io_dofile(base.."display_name").name
local B={}
-- a death cause as the other lists show it
local Catalog;local function shown(id,l)Catalog=Catalog or mod:io_dofile(base.."enemy_catalog");return type(Catalog)=="table"and type(Catalog.current)=="function"and Catalog.current(id,l)or l end
local CN=Overview.class_names
local day=mod:io_dofile(base.."stamp_dates").day
local function stamp(ts)local d=day(ts);local hm=tostring(ts or ""):match("^%d+%-%d+%-%d+[ T](%d%d:%d%d)");return d and (hm and d..", "..hm or d)end
local function useful(run)return (Records.run_useful(run))end
local function kills(run)return type(run.kills)=="number"and run.kills or nil end
local function rec(k)return function(run)local r=run.records;return r and r[k]end end
local function cat(k)return function(run)return Imported.kind(run,k)end end
-- the Dossier's bests, each read from what a saved run keeps resident, so no match file is opened; damage is useful damage, as the Dossier's is
B.STATS={{"dmg","Most Damage In A Mission",useful},{"kills","Most Kills In A Mission",kills},{"elites","Most Elites In A Mission",cat("elite")},
 {"specials","Most Specials In A Mission",cat("special")},{"bosses","Most Bosses In A Mission",cat("boss")},{"single","Biggest Single-Target Hit",rec("single_hit")},
 {"cleave","Biggest Melee Cleave",rec("melee_cleave")},{"blast","Biggest Explosion",rec("explosive_hit")},{"dodges","Dodges In A Row",rec("dodges")},
 {"head","Headshots In A Row",rec("head_combined")},{"kir","Kills In A Row",rec("kills")}}
local function best(list,get)local v,who;for _,r in ipairs(list)do local n=get(r);if type(n)=="number"and n>0 and (not v or n>v)then v,who=n,r end end;return v,who end
-- what this run broke: a first or faster clear of its map on its patch, then each best it beat across its mode; a best beaten only within its class goes to the second list
function B.broken(tracker,run,basis)
 local c=run.context or {};local out,cls={}, {};local history=tracker.data.run_history or {}
 -- a match imported from Power DI breaks no record, and is no record to break, unless Imported Matches Count For Records is on
 if not Imported.ranked(run)then return out,cls end
 local function clear(list)local maps=Times.build(list,Overview.mode_of(c),basis)[Times.dkey(c)];return maps and maps[c.mission_name]end
 local own=clear({run})
 if own then local before={};for _,r in ipairs(history)do if r.id~=run.id and r.context and r.context.patch==c.patch then before[#before+1]=r end end
  local old=clear(before);local t=own.completion_time.seconds;local o=old and old.completion_time.seconds
  -- the two clocks cannot be compared, so a clear with only the other kind before it on the patch claims no record
  local comparable=not old or (own.completion_time.source=="backend")== (old.completion_time.source=="backend")
  local backend=own.completion_time.source=="backend"
  -- a server-timed clear with only mission-clock clears before it is set against them by its own mission clock, as the Tracker Panel does,
  -- re-timed on the basis Settings has as they are; the game saves the server's time over the clock's, so the markers time it
  if not comparable and backend and old.completion_time.source~="backend"then
   local s=Times.clock_seconds(run,basis)
   if s then comparable,t,backend=true,s,false end
  end
  -- an imported match's estimate on either side shows marked as one
  local est=t==own.completion_time.seconds and Times.estimate(own)~=nil or nil;local prev_est=old and Times.estimate(old)~=nil or nil
  if comparable and (not o or t<o)then out[1]={key="clear",label="Fastest Clear",v=t,time=true,backend=backend,est=est,prev=o,prev_est=prev_est,who=old,how=not o and "First Clear On This Patch"or nil}end
 end
 if not Overview.accepted(run)then return out,cls end
 local same,mine={}, {}
 for _,r in ipairs(history)do local rc=r.context;if r.id~=run.id and rc and Overview.mode_of(rc)==Overview.mode_of(c)and Overview.accepted(r)and Imported.ranked(r)then same[#same+1]=r;if rc.class==c.class then mine[#mine+1]=r end end end
 for _,s in ipairs(B.STATS)do local v=s[3](run)
  if type(v)=="number"and v>0 then local p,who=best(same,s[3])
   if p and v>p then out[#out+1]={key=s[1],label=s[2],v=v,prev=p,who=who,how=s[4]}
   else local q,qwho=best(mine,s[3]);if q and v>q then cls[#cls+1]={key=s[1],label=s[2],v=v,prev=q,who=qwho}end end
  end
 end
 return out,cls
end
local function personal(r)if not r.incidents and not r.lethality_events then return nil end;return Records.incident_counts(r).personal or {}end
local function disabled(p)return (p.pounces or 0)+(p.nets or 0)+(p.mutant_charges or 0)end
-- horde, elite, special and boss kills, nil for a kind that is not known
local function typed(run)local k=run.kill_categories or {};local h=(k.horde_melee or k.horde_ranged)and (k.horde or 0)or Imported.kind(run,"horde")
 return {h and h+(k.horde_melee or 0)+(k.horde_ranged or 0),Imported.kind(run,"elite"),Imported.kind(run,"special"),Imported.kind(run,"boss")}end
-- m is the mission just played and run its saved copy, if it was saved; the figures come from the saved run first
-- the downs and deaths at their mission time: every one by the time saved with it, a down that ended in death at its down with died_t at its
-- death where both were saved; or, in a match from before teammates' were saved, the player's own from the damage timeline's resets when it
-- holds every one of them, a down that ended in death at the death; true when everyone's is placed
local function placed(src,ev)
 local o=type(src.timing_origin)=="number"and math.floor(src.timing_origin*1000+.5)or 0
 local tl=type(src.combat_timeline)=="table"and type(src.combat_timeline.segments)=="table"and src.combat_timeline or nil
 local downs,deaths,last,stop={}, {}, {},0
 for _,s in ipairs(tl and tl.segments or {})do if type(s)=="table"and type(s.last_ms)=="number"then stop=math.max(stop,(s.last_ms-o)/1000)end end
 local all=#ev>0;for _,e in ipairs(ev)do if type(e.at)~="number"then all=false end end
 if all then local most=stop
  for _,e in ipairs(ev)do
   if e.outcome=="down_to_death"and type(e.down_at)=="number"and type(e.died_at)=="number"then e.t,e.died_t=math.max(0,(e.down_at-o)/1000),math.max(0,(e.died_at-o)/1000)
   else e.t=math.max(0,(e.at-o)/1000)end
   most=math.max(most,e.died_t or e.t)
  end
  if most>0 then return true end;for _,e in ipairs(ev)do e.t,e.died_t=nil,nil end
 end
 if not tl then return nil end
 for _,s in ipairs(tl.segments)do if type(s)=="table"then
  for _,e in ipairs(s.streak_events or {})do local k=e[3]=="reset"and (e[4]=="knocked_down"and downs or e[4]=="died"and deaths)
   if k then local t=(e[1]-o)/1000;if not last[k]or t-last[k]>1 then k[#k+1]=t;last[k]=t end end end
 end end
 local di,xi,mine,ok=0,0,0,true
 for _,e in ipairs(ev)do if e.you then mine=mine+1
  if e.outcome=="down"then di=di+1;e.t=downs[di]elseif e.outcome=="down_to_death"then di=di+1;xi=xi+1;e.t=deaths[xi]else xi=xi+1;e.t=deaths[xi]end
  if not e.t then ok=false end;stop=math.max(stop,e.t or 0)end end
 if mine==0 or not ok or di~=#downs or xi~=#deaths or stop<=0 then for _,e in ipairs(ev)do e.t=nil end;return nil end
 return nil
end
-- the figures the End Screen card is built from
function B.model(tracker,m,run,basis,list,cls)
 local src=run or m;local c=src.context or m.context or {};local history=tracker.data.run_history or {}
 local M={won=run and run.victory==true or not run and m.completion_time~=nil,date=stamp(src.started_at),map=tracker:run_mission_name(c),diff=Overview.diff_label(c),class=Overview.class_name(c.class),run_id=run and run.id}
 M.records,M.class_records={}, {};if run then if list then M.records,M.class_records=list,cls or {}else M.records,M.class_records=B.broken(tracker,run,basis)end end
 local before={};for _,r in ipairs(history)do if (not run or r.id~=run.id)and r.context and Overview.mode_of(r.context)==Overview.mode_of(c)and Overview.accepted(r)and Overview.mode_diff(r.context)==Overview.mode_diff(c)then before[#before+1]=r end end
 -- By Enemy Type: your kills against your average at this difficulty
 local total=kills(src);local cur=typed(src);local sum=0;for i=1,4 do cur[i]=cur[i]or 0;sum=sum+cur[i]end
 local tot,held,n={0,0,0,0,0},{0,0,0,0,0},0 -- each kind over the matches that know it, No Type over those that know every kind
 for _,r in ipairs(before)do if r.kill_categories and kills(r)then n=n+1;local t=typed(r);local left=r.kills
  for i=1,4 do local v=t[i];if v then tot[i],held[i]=tot[i]+v,held[i]+1;left=left and left-v else left=nil end end
  if left then tot[5],held[5]=tot[5]+math.max(0,left),held[5]+1 end end end
 local rows={};for i,l in ipairs({"Horde","Elites","Specials","Bosses"})do rows[i]={l,cur[i],held[i]>0 and tot[i]/held[i]or nil}end
 local none=total and math.max(0,total-sum)or 0;if none>0 then rows[5]={"No Type",none,held[5]>0 and tot[5]/held[5]or nil}end
 M.kills={total=total or sum,rows=rows,n=n}
 -- Against Your Average: each figure with the mean of the matches before it that kept one, and how many; the card words the rows
 -- Damage is useful damage, as the card's armour list is; damage and kills also a minute, over the matches with a length timed as the
 -- card's is. One joined part way or rejoined holds only part of that length's damage: it counts over the time its roster kept for the
 -- player, which is in its line, and is left out when saved before that, as its file is not read for its time
 local sums,rates={}, {};local function add(t,i,v,n)if type(v)=="number"then local s=t[i]or {0,0};s[1]=s[1]+v;s[2]=s[2]+n;t[i]=s end end
 for _,r in ipairs(before)do local u,k=Records.run_useful(r),kills(r);add(sums,1,u,1);add(sums,2,k,1)
  -- a count the match never held, as a match from another mod's save lacks its deaths and disables, is left out of its average
  local p=personal(r);if p then add(sums,3,Records.incident_count(r,p,"downs"),1);add(sums,4,Records.incident_count(r,p,"deaths"),1)
   if Records.incident_count(r,p,"pounces")or Records.incident_count(r,p,"nets")or Records.incident_count(r,p,"mutant_charges")then add(sums,5,disabled(p),1)end end
  local secs=Times.card_seconds(r,basis);if r.full==false then secs=Times.roster_present(r,secs,basis)end;if type(secs)=="number"and secs>0 then add(rates,1,u,secs/60);add(rates,2,k,secs/60)end
 end
 local p=personal(src);local function count(k)return p and Records.incident_count(src,p,k)end;local now={Records.run_useful(src),total,count("downs"),count("deaths"),(count("pounces")or count("nets")or count("mutant_charges"))and disabled(p)}
 M.avg={}
 for i,l in ipairs({"Damage","Kills","Downs","Deaths","Disabled"})do local v,s=now[i],sums[i]
  if type(v)=="number"then local had=s and s[2]>0;local q=rates[i];M.avg[#M.avg+1]={l=l,v=v,mean=had and s[1]/s[2]or nil,n=had and s[2]or nil,rate=q and q[1]/q[2]or nil}end
 end
 M.before=before
 -- Downs And Deaths in the order they were recorded; a down that ended in death is one death, as the counts have it
 local roster,ids=c.operative_roster or {},c.operative_identities or {}
 local function who(id,class)id=tostring(id or "");local q=roster[id]or ids[id]or {};return clean(q.name)or CN[q.class or class]or "Teammate"end
 local ev={};for _,e in ipairs(src.lethality_events or {})do local s=e.sources and e.sources[1]
  ev[#ev+1]={you=e.personal==true,outcome=e.outcome,at=e.died_at or e.at,down_at=e.at,died_at=e.died_at,id=e.victim and tostring(e.victim),what=s and s.label and shown(s.enemy,s.label)or nil,name=e.personal~=true and who(e.victim,e.class)or nil}end
 M.events=ev;M.everyone=placed(src,ev)
 local own=Records.incident_counts(src).personal or {}
 M.you={own.downs or 0,own.deaths or 0}
 return M
end
return B
