local mod=get_mod("information_overload")
local Private;local function counting(c)if not Private then local P="InformationOverload/scripts/mods/InformationOverload/private_games";Private=mod and mod.io_dofile and mod:io_dofile(P)or dofile(P..".lua")end;return Private.mode(c)end
local Counting;local function counted(run,left_out)if not Counting then local P="InformationOverload/scripts/mods/InformationOverload/match_counting";Counting=mod and mod.io_dofile and mod:io_dofile(P)or dofile(P..".lua")end;return Counting.counted(run,left_out)end
local A={CACHE_VERSION="history-projections-6"}
local FIELDS={"downs","deaths","pickups"}
-- defense_n is how many matches gave each figure, which its average is over: a match from another mod's save gives only what that save held
local function bucket()return {games=0,wins=0,damage=0,damage_games=0,team_damage=0,defense={downs=0,deaths=0,pickups=0},defense_n={downs=0,deaths=0,pickups=0},defense_games=0}end
-- a match converted from a Scores, Scoreboard or DOPAMINE save: a figure its save did not hold is not known, where a match I/O or Power DI
-- recorded reads it as 0
local function other_mod(run)local i=run.imported;return type(i)=="table"and i.from~=nil and i.from~="power_di"end
-- adds each figure of row that is known to sums, and one match to counts for it; true when any was
local function add_known(sums,counts,row,partial)
 local any=false
 for _,k in ipairs(FIELDS)do local v=row and row[k];if not partial or v~=nil then sums[k]=sums[k]+(v or 0);if counts then counts[k]=counts[k]+1 end;any=true end end
 return any
end
-- whether every operative's kills are sorted by kind: another mod's save can hold only their totals, or leave the horde unknown
local function kinds_known(run)
 if not other_mod(run)then return true end
 local any=false
 for _,p in pairs(run.party_records.members or {})do local k=p.kills or {};any=true
  if k.horde_melee==nil and k.horde_ranged==nil and not (p.personal and run.kill_categories and run.kill_categories.horde~=nil)then return false end
  if k.elite==nil or k.special==nil or k.boss==nil then return false end
 end
 return any
end
local function merge_numbers(target,source)
 for k,v in pairs(source)do if type(v)=="number"then target[k]=(target[k]or 0)+v elseif type(v)=="table"then target[k]=target[k]or {};merge_numbers(target[k],v)end end
end
-- with cached, a run is summed from its row there, and one with no row yet is passed by
function A.build(history,mode,T,R,cached)
 local out={games=0,damage=0,damage_games=0,defense={downs=0,deaths=0,pickups=0},defense_n={downs=0,deaths=0,pickups=0},defense_games=0,friendly={damage=0,murders=0,suicides=0,games=0},leaves={attempts=0,games=0},kills={horde=0,trash_melee=0,trash_ranged=0,elite_melee=0,elite_ranged=0,special=0,elite=0,boss=0},kill_games=0,role_games=0,armour={},classes={},personal={}}
 if cached then
  for _,run in ipairs(history or {})do if not mode or counting(run.context or {})==mode then local row=cached[tostring(run.id)];if row then merge_numbers(out,row)end end end
  return out
 end
 for _,run in ipairs(history or {})do local c=run.context or {}
  if (not mode or counting(c)==mode)and counted(run,true)then
   out.games=out.games+1
   local capture=c.detail_capture or {};local team=run.incidents and run.incidents.team
   if capture.friendly_fire or team and team.friendly_fire~=nil then
    out.friendly.games=out.friendly.games+1
    for _,field in ipairs({"friendly_fire","murders","suicides"})do local key=field=="friendly_fire"and "damage"or field;out.friendly[key]=out.friendly[key]+(team and team[field]or 0)end
   end
   if run.leave_abuse or run.failed_leave_abuse then
    out.leaves.games=out.leaves.games+1
    for _,list in ipairs({run.leave_abuse or {},run.failed_leave_abuse or {}})do for _,entry in pairs(list)do out.leaves.attempts=out.leaves.attempts+(entry.count or 0)end end
   end
   local roster={};for id,p in pairs(c.operative_roster or {})do roster[tostring(id)]=p end
   roster[tostring(c.character)]=roster[tostring(c.character)]or {class=c.class,personal=true}
   if c.class then local v=out.personal[c.class]or bucket();out.personal[c.class]=v;v.games=v.games+1;if run.victory then v.wins=v.wins+1 end end
   local totals={};local damage=run.team_damage
   -- a match imported from a mod that kept only the damage dealt leaves what landed unknown, so its damage is left out
   if damage then for id in pairs(damage.members or {})do local s=T.summary(damage,id,"total");if s.reported>0 and s.unknown>=s.reported then damage=nil;break end end end
   if damage then
    local team=T.summary(damage,nil,"total").useful;out.damage=out.damage+team;out.damage_games=out.damage_games+1
    for _,key in pairs({"unarmored","armored","super_armor","berserker","resistant","disgustingly_resilient","unknown"})do out.armour[key]=(out.armour[key]or 0)+T.summary(damage,nil,"total",key).useful end
    for id,p in pairs(damage.members or {})do local actor=roster[tostring(id)];local class=p.class or actor and actor.class;if class and id~="unknown_operative"then local n=T.summary(damage,id,"total").useful;totals[class]=(totals[class]or 0)+n end end
    for class,n in pairs(totals)do local v=out.classes[class]or bucket();out.classes[class]=v;v.damage=v.damage+n;v.team_damage=v.team_damage+team;v.damage_games=v.damage_games+1 end
    local mine=damage.members and damage.members[tostring(c.character)]and T.summary(damage,tostring(c.character),"total")
    if mine and c.class then local v=out.personal[c.class]or bucket();out.personal[c.class]=v;v.damage=v.damage+mine.useful;v.damage_games=v.damage_games+1 end
   end
   -- a match whose kills are not sorted by kind is no kill game: its kinds are unknown, not 0
   if run.party_records and kinds_known(run)then
    out.kill_games=out.kill_games+1
    local fixed=run.party_records.fixed_roles
    if fixed then out.role_games=out.role_games+1 end
    for _,p in pairs(run.party_records.members or {})do local k=p.kills or {}
     if fixed then for _,pair in ipairs({{"trash_melee","trash_fixed_melee"},{"trash_ranged","trash_fixed_ranged"},{"elite_melee","elite_melee"},{"elite_ranged","elite_ranged"}})do out.kills[pair[1]]=out.kills[pair[1]]+(k[pair[2]]or 0)end end
     -- a DOPAMINE match keeps the player's horde count on the match alone
     local own=p.personal and k.horde_melee==nil and k.horde_ranged==nil and run.kill_categories and run.kill_categories.horde
     out.kills.horde=out.kills.horde+(own or (k.horde_melee or 0)+(k.horde_ranged or 0))
     for _,key in ipairs({"special","elite","boss"})do out.kills[key]=out.kills[key]+(k[key]or 0)end
    end
   end
   if run.incidents then
    -- partial: only the figures the other mod's save held count, each over the matches that gave it, and the team's only where the save had the team's
    local partial=other_mod(run)
    local incidents=R.incident_counts(run);local team=incidents.team;local byclass={};local summed={downs=0,deaths=0,pickups=0}
    for id,p in pairs(roster)do if p.class then local v=byclass[p.class]or {sums={downs=0,deaths=0,pickups=0},seen={downs=0,deaths=0,pickups=0}};byclass[p.class]=v;local row=p.personal and incidents.personal or incidents.members and incidents.members[id]and incidents.members[id].counts;add_known(v.sums,v.seen,row,partial);add_known(summed,nil,row,partial)end end
    summed.pickups=summed.pickups+(incidents.unattributed_pickups or 0)+(incidents.bot_pickups or 0)
    local whole=partial and (team or {})or {downs=team and team.downs or summed.downs,deaths=team and team.deaths or summed.deaths,pickups=team and team.pickups or summed.pickups}
    if add_known(out.defense,out.defense_n,whole,partial)then out.defense_games=out.defense_games+1 end
    for class,counts in pairs(byclass)do local v=out.classes[class]or bucket();out.classes[class]=v;local any=false
     for _,k in ipairs(FIELDS)do if counts.seen[k]>0 then v.defense[k]=v.defense[k]+counts.sums[k];v.defense_n[k]=v.defense_n[k]+1;any=true end end
     if any then v.defense_games=v.defense_games+1 end
    end
    if c.class then local v=out.personal[c.class]or bucket();out.personal[c.class]=v;if add_known(v.defense,v.defense_n,incidents.personal,partial)then v.defense_games=v.defense_games+1 end end
   end
  end
 end
 return out
end
-- Completed outcomes only: an early leave's synthetic loss is not an extrema sample.
function A.extreme_eligible(run,include_excluded)
 return counted(run,include_excluded)and not run.interrupted and run.run_kind~="early_leave"
end
-- Per-run extrema share the average projection's eligibility rules. Each metric
-- keeps its own source match; missing measurements are not converted to zero.
function A.extreme_row(run,T,R,summary)
 if not A.extreme_eligible(run,true)then return {}end
 local a=summary or A.build({run},nil,T,R);local out={};local c=run.context or {}
 local function put(key,n)
  if type(n)~="number"or n~=n then return end
  local v=out[key]
  if not v then out[key]={low=n,high=n}
  else if n<v.low then v.low=n end;if n>v.high then v.high=n end end
 end
 if (a.games or 0)==0 then return out end
 if (a.damage_games or 0)>0 then
  put("damage",a.damage)
  if a.damage>0 then for k,n in pairs(a.armour)do put("armour."..k,n/a.damage)end end
  -- a class's figure is every operative of that class combined, as Average does
  for class,v in pairs(a.classes)do if (v.damage_games or 0)>0 then
   put("class."..class..".damage",v.damage/v.damage_games)
   if v.team_damage>0 then put("class."..class..".share",v.damage/v.team_damage)end
  end end
 end
 local me=c.class and a.personal[c.class]
 if me and (me.damage_games or 0)>0 then put("personal.damage",me.damage)end
 if (a.kill_games or 0)>0 then for _,k in ipairs({"horde","elite","special","boss"})do put("kills."..k,(a.kills[k]or 0)/a.kill_games)end end
 if (a.role_games or 0)>0 then for _,k in ipairs({"trash_melee","trash_ranged","elite_melee","elite_ranged"})do put("kills."..k,(a.kills[k]or 0)/a.role_games)end end
 do
  -- each figure only where this match gave it
  for k,n in pairs(a.defense)do if a.defense_n[k]>0 then put("defense."..k,n/a.defense_n[k])end end
  if me and (me.defense_games or 0)>0 and (run.incidents or {}).personal then for _,k in ipairs(FIELDS)do if me.defense_n[k]>0 then put("personal.defense."..k,me.defense[k]/me.defense_n[k])end end end
  for class,v in pairs(a.classes)do if (v.defense_games or 0)>0 then for k,n in pairs(v.defense)do if v.defense_n[k]>0 then put("class."..class..".defense."..k,n/v.defense_n[k])end end end end
 end
 if (a.friendly and a.friendly.games or 0)>0 then
  for _,k in ipairs({"damage","murders","suicides"})do put("friendly."..k,(a.friendly[k]or 0)/a.friendly.games)end
 end
 return out
end
function A.extremes(history,mode,rows,selection)
 local out={};local field=selection=="lowest"and "low"or "high"
 for _,run in ipairs(history or {})do if A.extreme_eligible(run)and (not mode or counting(run.context or {})==mode)then
  local values=rows and rows[tostring(run.id)]or {}
  for key,pair in pairs(values)do
   local n=pair[field];local id=run.id
   if n~=nil and (out[key]==nil or (field=="low"and n<out[key])or (field=="high"and n>out[key]))then
    out[key]=n;out[key..".id"]=id
   end
  end
 end end
 return out
end
-- Disposable per-match projections let filtered overviews sum small numbers
-- without reopening every detailed damage/party file during navigation.
-- A prepare runs in slices: each step works until more() says stop, always building at least one row, and returns true once every row is done.
function A.prepare_job(history,T,R,previous,token)return {history=history or {},T=T,R=R,previous=previous,token=token,out={rows={},extremes={},tokens={}},i=0}end
function A.prepare_step(job,more)
 local history,out,previous,built=job.history,job.out,job.previous,false
 while job.i<#history do
  if built and more and not more()then return false end
  job.i=job.i+1;local run=history[job.i]
  if not run.hidden_contributions then
   local id=tostring(run.id);local key=job.token(run)
   local reuse=previous and previous.tokens and previous.tokens[id]==key
   local row=reuse and previous.rows[id]
   local values=reuse and previous.extremes and previous.extremes[id]
   -- A fresh row decodes a whole match file; step the collector after each, or a full rebuild piles up hundreds of MB of dead matches before Lua starts its next cycle. A small step keeps the frame's few milliseconds and a big one is for a heap nearing the game's 1 GB.
   if not row or not values then
    -- a match whose file cannot be read counts nothing and is tried again next time, so one bad file never stops the rest
    local ok;ok,row,values=pcall(function()local r=row or A.build({run},nil,job.T,job.R);return r,A.extreme_row(run,job.T,job.R,r)end)
    if not ok then if not job.told then job.told=true;mod:error("I/O Averages, match %s: %s",id,tostring(row))end;row,values,key={},{},nil end;collectgarbage("step",collectgarbage("count")>600*1024 and 4096 or 400);built=true
   end
   out.rows[id]=row;out.extremes[id]=values;out.tokens[id]=key
  end
 end
 return true
end
-- the whole prepare in one go, for tests
function A.prepare(history,T,R,previous,token)local job=A.prepare_job(history,T,R,previous,token);A.prepare_step(job);return job.out end
return A

