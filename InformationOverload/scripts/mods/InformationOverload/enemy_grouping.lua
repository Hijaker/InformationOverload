local mod=type(get_mod)=="function"and get_mod("information_overload")
if mod and mod.io_enemy_grouping then return mod.io_enemy_grouping end
-- an operative's kills by enemy, as the mission keeps them or as a saved match packs them
local Party;local function enemy_kills(p,counts)if not Party and mod and mod.io_dofile then Party=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/party_records")end;return Party and Party.kills(p,counts)or p.enemy_kills or {}end
local G={}
local Private;local function counting(c)if Private==nil then Private=mod and mod.io_dofile and mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/private_games")or false end;if Private then return Private.mode(c)end;return c.mode end
G.groups={{id="normal",label="Trash Enemies"},{id="elite",label="Elites"},{id="special",label="Specials"},{id="boss",label="Bosses"},{id="environment",label="Environment"}}
G.subgroups={normal={{id="ranged",label="Ranged"},{id="bruiser",label="Bruiser"},{id="horde",label="Horde"}},elite={{id="ranged",label="Ranged"},{id="melee",label="Melee"}},boss={{id="monstrosity",label="Monstrosities"},{id="captain",label="Captains"},{id="daemonhost",label="Daemonhosts"}}}
local ranged={cultist_assault=true,renegade_assault=true,renegade_rifleman=true}
local horde={chaos_poxwalker=true,chaos_newly_infected=true}
-- a breed the game tags horde is horde wherever it is sorted, saved and imported kills too, so the Armoured Infected and mutated
-- Poxwalkers go with the Poxwalkers; the two listed are horde whatever the breed says
local Breeds
local function horde_breed(id)
 if Breeds==nil then local ok,b=pcall(require,"scripts/settings/breed/breeds");Breeds=ok and type(b)=="table"and b or false end
 local b=Breeds and type(id)=="string"and Breeds[id];return type(b)=="table"and type(b.tags)=="table"and b.tags.horde==true
end
local captains={hammer_captain=true,sword_captain=true,captain=true,renegade_captain=true,cultist_captain=true,renegade_twin_captain=true,renegade_twin_captain_two=true}
-- horde_tag is the game's own horde tag off the breed, true or false, for callers that hold the breed; with none it is read off the id
function G.classify(id,group,is_ranged,attack,horde_tag)
 if group=="boss"then return tostring(id):find("daemonhost",1,true)and "daemonhost"or captains[id]and "captain"or "monstrosity"end
 if group=="elite"then return is_ranged and "ranged"or "melee"end
 if group=="normal"then
  if ranged[id]then return attack=="melee"and "bruiser"or "ranged"end
  if horde_tag==nil then horde_tag=horde_breed(id)end
  return (horde_tag or horde[id])and "horde"or "bruiser"
 end
 return group
end
function G.trash_ranged(id,default,observed)if ranged[id]then return observed~="melee"end;return default end
-- how a kill is sorted, live and imported alike: its kind, its fixed role and its subgroup
function G.kill_kinds(id,group,is_ranged,attack,horde_tag)
 local kind=group=="normal"and (G.trash_ranged(id,is_ranged,attack)and "horde_ranged"or "horde_melee")or group
 local fixed=group=="normal"and (is_ranged and "trash_fixed_ranged"or "trash_fixed_melee")or group=="elite"and (is_ranged and "elite_ranged"or "elite_melee")or nil
 return kind,fixed,G.classify(id,group,is_ranged,attack,horde_tag)
end
function G.label(group,sub)
 for _,g in ipairs(G.groups)do if g.id==group then if sub then for _,s in ipairs(G.subgroups[group]or {})do if s.id==sub then return g.label.." / "..s.label end end end;return g.label end end
 return "Unknown Cause"
end
local cache=setmetatable({},{__mode="k"})
local identity,Counting
local function bucket()return {downs=0,deaths=0,total=0,enemies={}}end
-- the enemy's name now, so matches saved in another language come under one; hazards and the like keep the saved one
local function shown(E,catalog,s)local e=catalog[s.enemy];local label=e and e.label or E.name(s.label or s.enemy);return E.label and E.label(label)or label end
-- counted by name, as a mutator's Pox Hound is another breed under the same name
local function add(b,outcome,id,label)local key=outcome=="down"and "downs"or "deaths";b[key]=b[key]+1;b.total=b.total+1;if id then local e=b.enemies[label]or {label=label,downs=0,deaths=0,total=0};b.enemies[label]=e;e[key]=e[key]+1;e.total=e.total+1 end end
function G.build(tracker,patch,mode,E,player)
 local data=tracker.data;local rev=tostring(data.run_sequence)..":"..tostring(data.history_policy_revision)..":"..tostring(#(data.run_history or {}))
 local c=cache[tracker];if not c or c.rev~=rev or c.data~=data then c={rev=rev,data=data,values={}};cache[tracker]=c end
 local key=tostring(patch)..":"..tostring(mode)..":"..tostring(player or "personal");if c.values[key]then return c.values[key]end
 local result={all=bucket(),groups={},games=0,games_total=0,downs_games=0,deaths_games=0,killed={}};local catalog=E.catalog();identity=identity or get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/player_identity");if player then identity.learn(data)end
 Counting=Counting or get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/match_counting")
 for _,run in ipairs(data.run_history or {})do local ctx=run.context
  if ctx and (patch==nil or ctx.patch==patch)and counting(ctx)==mode and Counting.counted(run)then
   local victims={};if player then for id,p in pairs(ctx.operative_roster or {})do if identity.matches(p,player)then victims[id]=true end end;for _,p in pairs(run.operative_clutches or {})do if identity.matches(p,player)and p.character_id then victims[p.character_id]=true end end end
   local present=not player or next(victims)~=nil
   -- the oldest matches saved no downs and an import may lack either, so a match counts as a game for each per-game figure it holds, and in games when it holds both
   if present and run.incidents then local counts=tracker.incident_counts(run);local got={}
    for _,k in ipairs({"downs","deaths"})do local n
     if player then n=0;for id in pairs(victims)do local p=counts.members and counts.members[id];local v=tracker.incident_count(run,p and p.counts,k);n=n and v and n+v end
     else n=tracker.incident_count(run,counts.personal,k)end
     if n then got[k]=n;result.all[k]=result.all[k]+n;result[k.."_games"]=result[k.."_games"]+1 end
    end
    if got.downs and got.deaths then result.games=result.games+1;result.games_total=result.games_total+got.downs+got.deaths end
   end
   for id,p in pairs(run.enemy_kill_counts and run.enemy_kill_counts.members or {})do if not player and p.personal or player and victims[id]then
    for _,k in pairs(enemy_kills(p,run.enemy_kill_counts))do local key=k.enemy..":"..tostring(k.subgroup);local old=result.killed[key]or {enemy=k.enemy,label=k.label,group=k.group,subgroup=k.subgroup,count=0};result.killed[key]=old;old.count=old.count+k.count end
   end end
   for _,event in ipairs(run.lethality_events or {})do if (not player and event.personal or player and victims[event.victim])and (event.outcome=="down"or event.outcome=="direct_death"or event.outcome=="down_to_death")then
    -- One primary cause per event; environmental overlaps remain in raw history.
    local source;for _,s in ipairs(event.sources or {})do if s.group~="environment"and s.group~="unknown"then source=s;break end end;source=source or (event.sources or {})[1]or {enemy="unknown_cause",group="unknown",label="Unknown Cause"}
    local entry=catalog[source.enemy]or {};local group=source.group or entry.group or "unknown";local sub=source.subgroup or G.classify(source.enemy,group,entry.horde_type=="ranged"or source.horde_type=="ranged",source.attack_type)
    local g=result.groups[group];if not g then g=bucket();g.subgroups={};result.groups[group]=g end
    local s=g.subgroups[sub];if not s then s=bucket();g.subgroups[sub]=s end
    local name=shown(E,catalog,source);add(g,event.outcome,source.enemy,name);add(s,event.outcome,source.enemy,name)
    -- Retain the existing fall/barrel overlap, without counting the event twice in overall totals.
    for _,extra in ipairs(event.sources or {})do if extra.group=="environment"and extra.enemy~=source.enemy then
     local env=result.groups.environment;if not env then env=bucket();env.subgroups={};result.groups.environment=env end
     env.subgroups.environment=env.subgroups.environment or bucket();local label=shown(E,catalog,extra)
     add(env,event.outcome,extra.enemy,label);add(env.subgroups.environment,event.outcome,extra.enemy,label)
    end end
   end end
  end
 end
 result.all.total=result.all.downs+result.all.deaths;if (c.count or 0)>=12 then c.values={};c.count=0 end;c.values[key]=result;c.count=(c.count or 0)+1;return result
end
function G.best(data)
 local best
 local function consider(label,b)if b.total>0 and (not best or b.total>best.total or b.total==best.total and label<best.label)then best={label=label,downs=b.downs,deaths=b.deaths,total=b.total}end end
 for id,g in pairs(data.groups)do if id~="environment"and id~="unknown"then
  if G.subgroups[id]then for sub,b in pairs(g.subgroups)do consider(G.label(id,sub),b)end
  else for _,e in pairs(g.enemies)do consider(e.label,e)end end
 end end
 return best
end
if mod then mod.io_enemy_grouping=G end
return G
