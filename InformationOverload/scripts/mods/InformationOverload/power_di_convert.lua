-- A finished Power DI mission as an I/O match. Power DI keeps the game's own reports (attack results, spawns, player states, interactions),
-- so they go through I/O's own reducers in the order Power DI stored them: the squad tally, party kills, kill credit, downs and pickups.
-- What Power DI never saw (attack grouping, hit zones, the server's clear time, account ids) is left out; a win's clear time is only estimated.
-- It never saw a captain's weapon either, so one is a plain Captain,
-- and it kept no melee dodge, so dodges are left unset and the Support page shows a dash.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local Team=mod:io_dofile(base.."team_damage")
local Party=mod:io_dofile(base.."party_records")
local Grouping=mod:io_dofile(base.."enemy_grouping")
local Catalog=mod:io_dofile(base.."enemy_catalog")
local Times=mod:io_dofile(base.."mission_times")
local BossIdentity=mod:io_dofile(base.."boss_identity")
local Names=mod:io_dofile(base.."import_names")
local Blitz,Executions=mod:io_dofile(base.."blitz_sources"),mod:io_dofile(base.."hyper_critical")
local Records=mod:io_dofile(base.."records")
local Convert={}

local load,localized,danger_name,modifiers,MODES=Names.load,Names.localized,Names.danger_name,Names.modifiers,Names.MODES
local function copy(v)if type(v)~="table"then return v end;local t={};for k,x in pairs(v)do t[k]=copy(x)end;return t end

function Convert.file_name(session_id)return (tostring(session_id):lower():gsub("[%p%c%s]","_"))end

local FINISHED={won=true,lost=true}
function Convert.scan(index)
 local list=type(index)=="table"and index.sessions_index
 if type(list)~="table"then return {ids={},incomplete=0,missing=true}end
 local sessions=type(index.sessions)=="table"and index.sessions or {}
 local ids,unfinished,incomplete,seen,danger={},{},0,{},{}
 for _,id in ipairs(list)do if type(id)=="string"and id~="local"and not seen[id]then seen[id]=true
  -- Expeditions, Survival and the shooting range are no missions I/O records, so they count in neither number
  local s=sessions[id];local m=type(s)=="table"and type(s.mission)=="table"and s.mission.game_mode_name
  if m and not MODES[m]then elseif type(s)=="table"and FINISHED[s.outcome]then ids[#ids+1]=id
   local md=type(s.mission_data)=="table"and s.mission_data;if md and tonumber(md.resistance)then danger[id]={challenge=tonumber(md.challenge),resistance=tonumber(md.resistance)}end
  else incomplete=incomplete+1;unfinished[#unfinished+1]=id end
 end end
 return {ids=ids,unfinished=unfinished,incomplete=incomplete,danger=danger}
end

function Convert.drop_heavy(data)
 if type(data)~="table"then return end
 data.datasets,data.reports,data.dataset_template_hash_lookup,data.report_template_hash_lookup=nil,nil,nil,nil
end

local DOT={bleeding="Bleed",burning="Burn",phosphor_burning="Burn",warpfire="Soulblaze",toxin_variant_1="Toxin",toxin_variant_2="Toxin",toxin_variant_3="Toxin",dauntless_holy_damage="Sanctification"}
local STATE_EVENT={knocked_down="knocked_down",pounced="dog_pounced",netted="trapper_netted",mutant_charged="mutant_charged",dead="died",hogtied="died"}
local INCIDENT={knocked_down="downs",dog_pounced="pounces",trapper_netted="nets",mutant_charged="mutant_charges",died="deaths",pickup="pickups",suicides="suicides",murders="murders"}
local UP={walking=true,jumping=true,falling=true,dodging=true,sliding=true,sprinting=true,idle=true}
local DOWNED={knocked_down=true,dead=true,hogtied=true}
local BLAST={barrel_explosion=true,barrel_explosion_close=true,fire_barrel_explosion=true,fire_barrel_explosion_close=true,
 poxwalker_explosion=true,poxwalker_explosion_close=true,poxwalker_explosion_mild=true,poxwalker_explosion_close_mild=true}
local BARREL={barrel_explosion=true,barrel_explosion_close=true,fire_barrel_explosion=true,fire_barrel_explosion_close=true,liquid_area_fire_burning_barrel=true}
local Hazards=mod:io_dofile(base.."hazard_sources")
local HAZARD={fire={enemy="fire",label="Fire"},gas={enemy="toxic_gas",label="Toxic Gas"},lightning={enemy="lightning",label="Lightning"}}
local SAVES={revive="revives",pull_up="saves",remove_net="saves",rescue="saves"}
local CAPTAINS=BossIdentity.captains
-- the enemies that pin a player and the state each puts them in, from the game's behaviour trees; a net is no pin a kill saves from
local PINNER={chaos_hound="pounced",chaos_hound_mutator="pounced",chaos_armored_hound="pounced",cultist_mutant="mutant_charged",cultist_mutant_mutator="mutant_charged",chaos_spawn="grabbed",
 chaos_beast_of_nurgle="consumed",chaos_daemonhost="warp_grabbed",chaos_daemonhost_torment="warp_grabbed",chaos_mutator_daemonhost="warp_grabbed"}
local PINNED={pounced=true,mutant_charged=true,grabbed=true,consumed=true,warp_grabbed=true}
-- the enemies that hold a player, an assist when someone goes down or dies in their grip
local HOLDERS={pounced="chaos_hound",netted="renegade_netgunner",mutant_charged="cultist_mutant"}
local function daemonhost(name)return type(name)=="string"and name:find("daemonhost",1,true)~=nil end
local function group_of(b)return Catalog.group(b)end
local function kind_of(b)local g=Catalog.group(b);return g=="normal"and "horde"or g end
local function ms(t)return type(t)=="number"and math.floor(t*1000+.5)or nil end
local function list(v)return type(v)=="table"and v or {}end
-- the classes with a blitz whose uses are not its charges spent: a Psyker's Brain Burst and Smite spend none and a Hive Scum's launcher spends
-- them by the shot, so theirs is counted only where the talents name one that spends a charge a use. A Sister's Acts of Faith, in either slot,
-- spend one shared pool and no charges, so neither her blitzes nor her abilities can be counted
local BY_CHARGE={dauntless={},psyker={psyker_grenade_throwing_knives=true},broker={broker_blitz_flash_grenade=true,broker_blitz_flash_grenade_improved=true,broker_blitz_tox_grenade=true}}
local NOT_BY_CHARGE={psyker_grenade_chain_lightning=true,broker_blitz_missile_launcher=true}
local function blitz_by_charge(class,talents,captured)
 local list_=BY_CHARGE[class];if not list_ then return true end
 local found=false
 local function see(id)if NOT_BY_CHARGE[id]then found=nil elseif found==false and list_[id]then found=true end end
 for id,v in pairs(list(talents))do if type(v)=="table"then v=v.tier end;if v and v~=0 then see(id)end end
 for _,t in ipairs(list(captured))do see(t.id)end
 return found==true
end
-- a profile's class, from the archetype table or its name
local function arch(a)return type(a)=="table"and type(a.name)=="string"and a.name or type(a)=="string"and a or nil end
-- a datasource's rows in order, one that is no table skipped, so a malformed row costs itself and not the mission
local function rows(v)local t,i=list(v),0;return function()while true do i=i+1;local e=t[i];if e==nil then return nil end;if type(e)=="table"then return i,e end end end end
-- Power DI's rows run on the gameplay clock until the result reaches the client, which I/O's own matches put 7 seconds after the victory on most maps
-- and longer where the outro is; I/O's clock starts when the intro ends, 6.5 seconds in. A late join's clock still runs from the mission's start.
local RESULT_AFTER={km_heresy=8,fm_cargo=8.5,fm_resurgence=8.5,spillway=9.4}
local INTRO=6.5
-- the longest a mission goes with no row of any kind while the player is in it
local AWAY=30
-- the fields a row names a player's unit in, for the first and last row of each unit
local UNIT_FIELDS={"player_unit_uuid","attacking_unit_uuid","attacked_unit_uuid","interactor_unit_uuid","interactee_unit_uuid","unit_uuid","coherency_player_unit_uuid"}

-- each operative's rise in a count numbered, so a tie goes to whoever reached it first
local mark_reached=Records.mark_reached

-- a stored profile's item, read as the live item reads, its traits and perks from the gear it was rolled with
local function item(slot)
 if type(slot)~="table"then return nil end
 local master=type(slot.__master_item)=="table"and slot.__master_item or slot
 local gear=type(slot.__gear)=="table"and type(slot.__gear.masterDataInstance)=="table"and slot.__gear.masterDataInstance.overrides or {}
 return setmetatable({traits=gear.traits or master.traits,perks=gear.perks or master.perks,gear_id=slot.__gear_id},{__index=master})
end
local function loadout(profile,Loadouts)
 local slots=type(profile.loadout)=="table"and profile.loadout or {}
 local primary,secondary=item(slots.slot_primary),item(slots.slot_secondary)
 local out
 if Loadouts and type(Loadouts.capture)=="function"then
  local proxy={loadout={slot_primary=primary,slot_secondary=secondary,slot_attachment_1=item(slots.slot_attachment_1),slot_attachment_2=item(slots.slot_attachment_2),slot_attachment_3=item(slots.slot_attachment_3)},
   archetype=profile.archetype,talents=profile.talents,selected_nodes=profile.selected_nodes}
  local ok,v=pcall(Loadouts.capture,proxy);if ok and type(v)=="table"then out=v end
 end
 out=out or {}
 out.melee_template=out.melee_template or primary and type(primary.weapon_template)=="string"and primary.weapon_template or nil
 out.ranged_template=out.ranged_template or secondary and type(secondary.weapon_template)=="string"and secondary.weapon_template or nil
 out.melee=out.melee or primary and localized(primary.display_name)or nil
 out.ranged=out.ranged or secondary and localized(secondary.display_name)or nil
 out.archetype=out.archetype or arch(profile.archetype)
 return out
end

-- opts: patch_group, a function giving the patch group a game version goes under, nil where the player has none for it; patch_fallback, the patch for a mission whose game version is unreadable; danger, the challenge and resistance Power DI's list holds
-- for the session; pause, called every thousand rows, outside any pcall
function Convert.run(data,opts,pause)
 opts=opts or {}
 local info=type(data)=="table"and data.info
 if type(info)~="table"then return nil,"no info"end
 if not FINISHED[info.outcome]then return nil,"unfinished"end
 if type(info.session_id)~="string"or info.session_id==""or info.session_id=="local"then return nil,"no session"end
 local ds=type(data.datasources)=="table"and data.datasources
 if not ds then return nil,"no datasources"end
 local mission=type(info.mission)=="table"and info.mission or {}
 local md=type(info.mission_data)=="table"and info.mission_data or {}
 local game_mode=mission.game_mode_name
 if game_mode and not MODES[game_mode]then return nil,"not a mission"end
 local mission_name=mission.name or md.map
 if type(mission_name)~="string"or mission_name:find("prologue",1,true)then return nil,"no mission"end
 local dated,started_at=pcall(os.date,"%Y-%m-%d %H:%M:%S",info.start_time)
 if type(info.start_time)~="number"or not dated or type(started_at)~="string"then return nil,"no start time"end

 local Breeds=load("scripts/settings/breed/breeds")or {}
 local spawns=list(ds.UnitSpawnerManager);local profiles=list(ds.PlayerProfiles)
 local n=0;local function step()n=n+1;if pause and n%1000==0 then pause()end end

 -- the player's own units are the ones whose weapons were wielded locally; a respawn is the same character
 local mine={}
 for _,e in rows(ds.VisualLoadoutSystem)do if type(e.event)=="string"and e.event:sub(-6)=="_local"and e.player_unit_uuid then mine[e.player_unit_uuid]=true end end
 local own_profile
 for u in pairs(mine)do if type(profiles[u])=="table"then own_profile=profiles[u];break end end
 if not own_profile then return nil,"no local player"end
 local own_id=tostring(own_profile.character_id)
 local function member(u)
  local p=u and profiles[u];if type(p)~="table"or p.character_id==nil then return nil end
  return tostring(p.character_id),arch(p.archetype),tostring(p.character_id)==own_id
 end
 local function is_player(u)local s=u and spawns[u];return type(s)=="table"and s.unit_template_name=="player_character"end
 -- an enemy is a minion with a breed; a report naming no unit is an enemy unknown, as I/O treats one, but a unit Power DI never saw spawn is a barrel or prop ("lu_"), no enemy
 local function enemy(u)
  local s=u and spawns[u];if type(s)~="table"then return nil,nil,u==nil end
  if s.unit_template_name~="minion"then return nil,nil,false end
  local b=Breeds[s.unit_name];if type(b)~="table"or b.breed_type~="minion"then return nil,nil,true end
  return s,b,false
 end
 local function label(id)local l=Catalog.name(id);if l=="Unknown enemy"then local b=Breeds[id];l=b and localized(b.display_name)or l end;return l end
 -- a monster spawned well under the health the game gives its kind at the mission's challenge, or under the strongest of its kind seen,
 -- is weakened, as Maelstrom's are
 local health=(load("scripts/settings/difficulty/minion_difficulty_settings")or {}).health
 -- a save whose mission_data never arrived takes the pair from Power DI's list, which keeps the same session's info
 local listed=type(opts.danger)=="table"and opts.danger or {}
 local challenge=tonumber(md.challenge)or tonumber(listed.challenge)or tonumber(info.difficulty)
 local function monster(name)local b=Breeds[name];return name~="chaos_mutator_daemonhost"and (BossIdentity.monsters[name]or type(b)=="table"and type(b.tags)=="table"and b.tags.monster)and true or false end
 local strongest={}
 for _,s in pairs(spawns)do step()
  if type(s)=="table"and s.unit_template_name=="minion"and monster(s.unit_name)and type(s.max_health)=="number"and s.max_health>(strongest[s.unit_name]or 0)then strongest[s.unit_name]=s.max_health end
 end
 local function weakened(s,b)
  if not (s and b and monster(b.name))or b.ignore_weakened_boss_name or type(s.max_health)~="number"then return false end
  local steps=type(health)=="table"and health[b.name];local full=type(steps)=="table"and challenge and steps[math.min(#steps,math.max(1,challenge))]
  return s.max_health<.7*math.max(type(full)=="number"and full or 0,strongest[b.name]or 0)
 end

 local victory=info.outcome=="won"
 local spawn_at
 for u in pairs(mine)do local s=spawns[u];if type(s)=="table"and type(s.time)=="number"then spawn_at=math.min(spawn_at or s.time,s.time)end end
 local from_start=spawn_at==nil or spawn_at<=5
 -- a mission crashed out of and rejoined: Power DI brings back the rows from before the crash and marks the session resumed, but keeps
 -- nothing while the game is closed, so a stretch with no rows at all that the player's own unit spawns again at the end of is a rejoin.
 -- Power DI also marks a session resumed with no gap, so the flag alone is none.
 local away={}
 if info.resumed==true and spawn_at then
  local times={}
  for _,source in pairs(ds)do if type(source)=="table"then for _,e in pairs(source)do step()
   local t=type(e)=="table"and e.time;if type(t)=="number"and t>=spawn_at and t<=86400 then times[#times+1]=t end
  end end end
  table.sort(times)
  for i=2,#times do local a,b=times[i-1],times[i]
   if b-a>AWAY then for u in pairs(mine)do local s=spawns[u];if type(s)=="table"and type(s.time)=="number"and s.time>=a and s.time<=b+AWAY then away[#away+1]={a,b};break end end end
  end
 end
 local rejoined=#away>0
 local full=from_start and not rejoined
 -- how much of a span the player was away for
 local function gone(a,b)local n=0;for _,g in ipairs(away)do n=n+math.max(0,math.min(b,g[2])-math.max(a,g[1]))end;return n end

 local havoc,rank,faction=game_mode=="havoc",nil,nil
 local chosen={};if type(md.circumstance)=="string"and md.circumstance~=""then chosen[1]=md.circumstance end
 for key,on in pairs(list(md.flags))do if type(key)=="string"and on then
  local circ=key:match("^havoc%-circ%-(.+)$");if circ then chosen[#chosen+1]=(circ:gsub("maelstrom_plus","havoc"))end
  local r=key:match("^havoc%-rank%-(%d+)$");if r then rank=r;havoc=true end
  local f=key:match("^havoc%-faction%-(.+)$");if f then faction=f;havoc=true end
  if key:find("^havoc%-")then havoc=true end
 end end
 local difficulty=havoc and (rank or "havoc-rank-unverified")or danger_name(challenge,tonumber(md.resistance)or tonumber(listed.resistance))or tostring(info.difficulty or "unknown-difficulty")
 -- the match goes under the patch group the player's own matches of that game version went under, where opts.patch_group knows one
 local game_version=type(info.game_version)=="string"and info.game_version:match("^(%d+%.%d+%.%d+)")or nil
 local patch=game_version and (type(opts.patch_group)=="function"and opts.patch_group(game_version)or game_version)or opts.patch_fallback
 if type(patch)~="string"then return nil,"no patch"end
 local mods,maelstrom=modifiers(chosen)

 local own_class=arch(own_profile.archetype)or "unknown-class"
 local Loadouts;do local ok,v=pcall(mod.io_dofile,mod,base.."operative_loadout");if ok and type(v)=="table"then Loadouts=v end end
 local context={mission_instance=info.session_id,mission_name=mission_name,
  mission_display_name=localized(mission.mission_name)or mission_name,
  mode=havoc and "havoc"or "non-havoc",patch=patch,difficulty=tostring(difficulty),class=own_class,
  character=own_id,character_name=own_profile.name,solo=false,grenade=false,explosive=false,category="melee",
  circumstance=type(md.circumstance)=="string"and md.circumstance or nil,modifiers=mods,maelstrom=maelstrom or nil,havoc_faction=faction,
  combat_tracking_v56=true,detail_capture={pickups=true,friendly_fire=true,friendly_fire_sources=1,team_damage=true},
  teammates={},operative_roster={},operative_identities={},operative_loadouts={}}
 local first_spawn={}
 for u,p in pairs(profiles)do if type(p)=="table"and p.character_id~=nil then
  local id,class,personal=member(u);local s=spawns[u];local t=type(s)=="table"and s.time or nil
  if t and (first_spawn[id]==nil or t<first_spawn[id])then first_spawn[id]=t end
  if type(p.name)=="string"then context.teammates[p.name]=class or true end
  context.operative_identities[id]={name=p.name,class=class,human=true,personal=personal}
  local row=context.operative_roster[id]or {name=p.name,class=class,level=p.current_level,personal=personal,present=true};context.operative_roster[id]=row
  if not context.operative_loadouts[id]or personal and mine[u]then context.operative_loadouts[id]=loadout(p,Loadouts)end
 end end
 for id,row in pairs(context.operative_roster)do row.late_join=first_spawn[id]~=nil and first_spawn[id]>5 or nil end
 if not context.operative_roster[own_id]then context.operative_roster[own_id]={name=own_profile.name,class=own_class,personal=true,present=true}end
 local own_loadout=context.operative_loadouts[own_id]or {}
 context.weapon=own_loadout.melee_template or own_loadout.ranged_template or "unknown-weapon"
 if not own_loadout.melee_template and own_loadout.ranged_template then context.category="ranged"end
 step()

 local run={started_at=started_at,started_unix=math.floor(info.start_time),victory=victory,full=full,resumed=rejoined or nil,segments=rejoined and #away+1 or nil,
  run_kind=rejoined and "rejoined"or full and "full"or (havoc and "partial_unknown"or "late_join"),
  imported={from="power_di",session=info.session_id,version=info.power_di_version},game_version=game_version,
  kills=0,exploded=false,failed={},players_left=0,context=context,
  incidents={personal={},team={},members={}}}
 if from_start then run.timing_origin=INTRO end
 -- a win's clear time, estimated: from I/O's 0:00 to the victory, found back from the last row Power DI kept
 if victory then
  local stop=0
  for _,source in pairs(ds)do if type(source)=="table"then for _,e in pairs(source)do step()
   local t=type(e)=="table"and e.time;if type(t)=="number"and t>stop and t<=86400 then stop=t end
  end end end
  local s=stop-(RESULT_AFTER[mission_name]or 7)-INTRO
  if s>0 then run.completion_time={seconds=math.floor(s*1000+.5)/1000,source=Times.ESTIMATE}end
 end

 -- the squad tally, party kills and the player's own kill credit, report by report in stored order
 -- minute 0 starts as the intro ends, as live I/O counts it, where the start was seen
 local team=Team.new();team.data.minutes.origin_ms=from_start and ms(INTRO)or 0
 local party=Party.new();for id,p in pairs(context.operative_roster)do Party.register(party,id,p.class,p.personal)end
 local seeded,credited,last_attack,boss_credit={},{},{},{}
 local damage={dot_version=1}
 local function add_damage(group,armour,amount,budget,tick)
  for _,key in ipairs({"all",armour})do local s=group[key]or {total=0,useful=0,overkill=0,hits=0};group[key]=s
   s.total=s.total+amount;if not tick then s.hits=s.hits+1 end
   if type(budget)=="number"and budget>0 then local u=math.min(amount,budget);s.useful=s.useful+u;s.overkill=s.overkill+amount-u end end
 end
 local boss_kills,boss_operatives,boss_blow={},{},{}
 local function boss_id(b,profile)
  if CAPTAINS[b.name]then return "captain"end
  return (BossIdentity.hexbound(b.name,profile))or b.name
 end
 local function boss_label(id)
  return BossIdentity.hexbound_labels[id]or label(id)
 end
 local function personal_boss(id,token,weak)
  if id=="hexbound_ritual"or boss_credit[token]then return end;boss_credit[token]=true
  local e=boss_kills[id]or {label=boss_label(id),count=0};boss_kills[id]=e;e.personal=(e.personal or 0)+1
  if weak then e.personal_weakened=(e.personal_weakened or 0)+1 end
 end
 -- the server leaves the enemy out of some killing reports: one is settled, as live I/O settles it, on an enemy that died with the same
 -- profile in the second before and has no report of its own. An enemy whose killing report named it waits for nothing
 local named,deaths={},{}
 -- a hit on the Karnak Twins is reported as the kill whenever it is past the health they have left, though the cap on one hit can leave them
 -- standing: the kill is the report by which the squad's capped damage had taken all their health, or, where that never adds up, the last,
 -- and then only of a Twin whose death was seen or that nothing hurt after it. blows[unit] is that report, or false
 local blows,taken={},{}
 for _,e in rows(ds.AttackReportManager)do step();local u=e.attacked_unit_uuid;if e.attack_result=="died"and u~=nil and not named[u]then named[u]=true end
  local s,b=enemy(u);local cap=s and b and b.clamp_health_percent_damage
  if cap and taken[u]~=true then local most,amount=s.max_health,e.damage;local died=e.attack_result=="died"
   if e.attack_result~="toughness_absorbed"and type(most)=="number"and type(amount)=="number"and amount==amount and amount>0 then taken[u]=(taken[u]or 0)+math.min(amount,most*cap)
    blows[u]=died and e or false;if died and taken[u]>=most-.5 then taken[u]=true end end
  end
 end
 if next(blows)then local last={}
  for _,e in rows(ds.MinionDeathManager)do step();if e.unit_uuid~=nil and blows[e.unit_uuid]==false then last[e.unit_uuid]=true end end
  if next(last)then for _,e in rows(ds.AttackReportManager)do step();if e.attack_result=="died"and last[e.attacked_unit_uuid]then blows[e.attacked_unit_uuid]=e end end end
 end
 do local seen={}
  for _,e in rows(ds.MinionDeathManager)do step()
   local u=e.unit_uuid;local s,b=enemy(u)
   if s and b and not seen[u]and type(e.time)=="number"then seen[u]=true
    local profile=not named[u]and e.damage_profile_name or nil
    if profile~=nil then local by=deaths[profile]or {};deaths[profile]=by;local sec=math.floor(e.time);by[sec]=by[sec]or {}
     by[sec][#by[sec]+1]={unit=u,at=e.time,s=s,b=b} end
   end
  end
 end
 -- the enemy with the most health left that the damage could have taken, else the one with the least; none where a boss is one of several
 local function settle(profile,amount,t)
  local by=profile~=nil and type(t)=="number"and deaths[profile];if not by then return nil end
  local fit,over={n=0},{n=0}
  for sec=math.floor(t)-1,math.floor(t)do for _,d in ipairs(by[sec]or {})do
   if not d.used and d.at<=t and t-d.at<=1 then
    local hp=not d.b.clamp_health_percent_damage and (team.health[d.unit]or d.s.max_health);hp=type(hp)=="number"and hp or 0
    local g=hp<=amount+.5 and fit or over;g.n=g.n+1;g.boss=g.boss or kind_of(d.b)=="boss"
    if not g.pick or g==fit and hp>g.hp or g==over and hp<g.hp then g.pick,g.hp=d,hp end
   end
  end end
  local g=fit.pick and fit or over
  if not g.pick or g.boss and g.n>1 then return nil end
  g.pick.used=true;return g.pick.unit
 end
 local asked={}
 for _,e in rows(ds.AttackReportManager)do step()
  local target,attacker=e.attacked_unit_uuid,e.attacking_unit_uuid
  local result,amount,attack,profile=e.attack_result,e.damage,e.attack_type,e.damage_profile_name
  local at=ms(e.time)
  local settled=target==nil and result=="died"and type(amount)=="number"and amount>0 and amount<math.huge and settle(profile,amount,e.time)or nil
  target=settled or target
  local _,ab=enemy(attacker)
  if ab and (attack=="melee"or attack=="ranged")and kind_of(ab)~="boss"then last_attack[attacker]=attack end
  local s,b,unknown=enemy(target)
  local unit=s and target or nil
  if result=="died"and unit and not settled and blows[unit]~=nil and blows[unit]~=e then result="damaged"end
  local id,class,personal=member(attacker)
  local group,sort_kind,fixed_kind,subgroup;if result=="died"and b then group=group_of(b);sort_kind,fixed_kind,subgroup=Grouping.kill_kinds(b.name,group,b.ranged,last_attack[unit])end
  -- the player's own kill credit: every kill reported, damage or not, once a target
  if result=="died"and mine[attacker]and (s or unknown)and not (unit and credited[unit])then
   if unit then credited[unit]=true end
   run.kills=run.kills+1
   if b then run.kill_categories=run.kill_categories or {};run.kill_categories[sort_kind]=(run.kill_categories[sort_kind]or 0)+1
    if group=="boss"then local bid=boss_id(b,profile);if bid then personal_boss(bid,unit,weakened(s,b))end end
   end
   Team.kill(team,own_id,at)
  end
  if (s or unknown)and type(amount)=="number"and amount==amount and amount>0 and amount<math.huge then
   local armour=b and b.armor_type or "unknown"
   if b and result=="toughness_absorbed"then armour="void_shield"end
   if unit and not seeded[unit]then seeded[unit]=true;Team.seed(team,unit,nil,s.max_health)end
   local category=DOT[profile]or attack or "unknown"
   -- a grenade's fire pool is its thrower's blitz, counted where the grenade's blast is, as live; without the talent it is a fire trap's
   local pool=attack==nil and id and Blitz.pools[profile];pool=pool and list(profiles[attacker].talents)[pool.talent]~=nil
   if pool then category="explosion"end
   -- an execution is reported as a hit for all the enemy's health: a kill, and nobody's biggest hit or weapon damage, as live
   asked.name,asked.profile,asked.category=profile,profile,category
   local executed=e.attack_result=="died"and (profile=="killing_blow"or Executions.signature(asked,"died",attack,e.is_critical_strike))
   -- a Brain Burst picks its own hit zone: it is no weakspot hit and no critical hit
   local aimed=unit~=nil and Blitz.profiles[profile]~="brain_burst"
   local kind=b and kind_of(b)
   if id then
    if result=="died"then
     if not unit then
      if Party.kill(party,{actor=id,class=class,personal=personal,target={}})and not personal then Team.kill(team,id,at)end
     elseif b then
      if Party.kill(party,{actor=id,class=class,personal=personal,target=unit,kind=sort_kind,fixed_kind=fixed_kind,
       enemy=b.name,label=label(b.name),group=group,subgroup=subgroup})and not personal then Team.kill(team,id,at)end
     end
    end
    if not executed then Party.hit(party,{actor=id,class=class,personal=personal,target=unit,damage=amount,category=pool and "pool"or Team.category(asked)=="companion"and "companion"or category,armour=armour,enemy=b and label(b.name)or "Unknown Enemy"})end
   end
   local r=Team.hit(team,{target=unit,actor=id,class=class,personal=personal,boss=kind=="boss",kind=kind,profile=profile or "unknown",
    enemy=b and label(b.name)or "Unknown Enemy",armour=armour,category=category,damage=amount,result=result,maximum=s and s.max_health,
    weakspot=aimed and e.hit_weakspot==true,critical=aimed and e.is_critical_strike==true,at=at,health_cap=b and b.clamp_health_percent_damage})
   -- the player's own hits as their weapon tally keeps them, reported damage against the health the squad tally had left
   if personal and not executed and armour~="void_shield"then
    -- the player's own weapon figures still read a settled kill as a report with no enemy, as live
    local budget=not settled and r and r.health_before
    if settled then armour="unknown"end
    local dot=DOT[profile];local groups={"total",dot and "dot"or attack=="melee"and "melee"or "ranged"}
    if dot then groups[#groups+1]="dot_"..dot:lower()end
    for _,g in ipairs(groups)do damage[g]=damage[g]or {};add_damage(damage[g],armour,amount,budget)end
    -- Brain Burst and Smite go under their own names, any other blitz under no weapon, and held lightning's ticks are no hits, as live
    local blitz=Blitz.profiles[profile];local own=(profile=="psyker_smite_kill"or blitz=="smite")and blitz
    if own or not dot and (attack=="melee"or attack=="ranged")then
     damage.weapons=damage.weapons or {}
     if own or not blitz then local slot,mode=own or attack,own and "regular"or "unknown"
      local w=damage.weapons[slot]or {};damage.weapons[slot]=w;w[mode]=w[mode]or {}
      add_damage(w[mode],armour,amount,budget,Blitz.ticks[profile])
     end
    end
   end
  end
  -- who dealt a boss its killing blow
  if result=="died"and id and b and kind_of(b)=="boss"and unit and not boss_blow[unit]then
   local bid=boss_id(b,profile)
   if bid and bid~="hexbound_ritual"then
    boss_blow[unit]=true
    local weak=weakened(s,b);local kind=weak and "weakened"or "real"
    local row=boss_operatives[id]or {class=class,personal=personal,total=0,real=0,weakened=0};boss_operatives[id]=row
    row.total=row.total+1;row[kind]=row[kind]+1
    mark_reached(boss_operatives,row,"total");mark_reached(boss_operatives,row,kind)
    if personal then personal_boss(bid,unit,weak)end
   end
  end
 end
 -- every boss the client saw die, from the deaths Power DI kept
 local dead={}
 for _,e in rows(ds.MinionDeathManager)do step()
  local u=e.unit_uuid;local s,b=enemy(u)
  if s and b and kind_of(b)=="boss"and not dead[u]then dead[u]=true
   local bid=boss_id(b,e.damage_profile_name)
   if bid then local entry=boss_kills[bid]or {label=boss_label(bid),count=0};boss_kills[bid]=entry;entry.count=entry.count+1
    if weakened(s,b)then entry.weakened=(entry.weakened or 0)+1 end end
  end
 end
 local operatives=boss_operatives
 if next(boss_kills)then run.boss_kills=boss_kills end
 if next(operatives)then run.boss_operatives=operatives end
 run.team_damage=Team.results(team)
 run.party_records,run.enemy_kill_counts=Party.export(party)
 if damage.total then run.damage=damage end
 team,party=nil,nil

 -- downs, deaths, pickups and friendly fire: player states, interactions and the hits on players, in time order
 local events={}
 for i,e in rows(ds.PlayerUnitStatus)do step();if type(e.time)=="number"then events[#events+1]={e.time,0,i,e}end end
 local function pinner(u)local s=u and spawns[u];return type(s)=="table"and s.unit_template_name=="minion"and PINNER[s.unit_name]or nil end
 for i,e in rows(ds.AttackReportManager)do step();local t=e.attacked_unit_uuid
  if type(e.time)=="number"and (profiles[t]or e.attack_result=="died"and (t==nil or pinner(t)))then events[#events+1]={e.time,1,i,e}end
 end
 for i,e in rows(ds.InteracteeSystem)do step();if type(e.time)=="number"and (e.event=="interaction_started"or e.event=="interaction_stopped")then events[#events+1]={e.time,2,i,e}end end
 for i,e in rows(ds.MinionDeathManager)do step();if type(e.time)=="number"and pinner(e.unit_uuid)then events[#events+1]={e.time,3,i,e}end end
 table.sort(events,function(a,b)if a[1]~=b[1]then return a[1]<b[1]end;if a[2]~=b[2]then return a[2]<b[2]end;return a[3]<b[3]end)
 local stats=run.incidents
 local states,transitions,sources,env,fatal_hits,helpers,picked,assumed,was_down={},{},{},{},{},{},{},{},{}
 local lethality,active,warp_grabs,pins={},{},{},{}
 local ff_pairs,pickup_pairs,pickup_states,support={},{},{},{}
 local clock=0
 local function incident(event,personal,id,class)
  local field=INCIDENT[event];stats.team[field]=(stats.team[field]or 0)+1
  if event=="pickup"and not personal and not id then stats.unattributed_pickups=(stats.unattributed_pickups or 0)+1 end
  if personal then stats.personal[field]=(stats.personal[field]or 0)+1;if event=="died"then run.failed.died=true;run.failed.knocked_down=true end
  elseif id then local p=stats.members[id]or {class=class,counts={}};stats.members[id]=p;p.counts[field]=(p.counts[field]or 0)+1;p.class=class or p.class;mark_reached(stats.members,p,field)end
 end
 local function lethality_state(victim,class,personal,state,list_,replace,at)
  local index=active[victim];local e=index and lethality[index]
  if not e then e={victim=victim,class=class,personal=personal,outcome=state=="knocked_down"and "down"or "direct_death",sources=copy(list_ or {})};lethality[#lethality+1]=e;active[victim]=#lethality
  elseif state~="knocked_down"and e.outcome=="down"then e.outcome="down_to_death"end
  e.class=class or e.class
  if type(at)=="number"then e.at=e.at or at;if state~="knocked_down"then e.died_at=e.died_at or at end end
  if replace then for i=#e.sources,1,-1 do if e.sources[i].group~="environment"then table.remove(e.sources,i)end end end
  if #e.sources==0 and list_ and #list_>0 then e.sources=copy(list_)end
  if list_ and #list_>0 and list_[1].enemy~="unknown_cause"then for i=#e.sources,1,-1 do if e.sources[i].enemy=="unknown_cause"then table.remove(e.sources,i)end end end
  for _,source in ipairs(list_ or {})do local found=source.enemy=="unknown_cause"and #e.sources>0;for _,old in ipairs(e.sources)do if old.enemy==source.enemy then found=true end end;if not found then e.sources[#e.sources+1]=copy(source)end end
 end
 local function incapacitated(id,class,personal,state)
  local source=sources[id];local out={}
  if source and (source.counted or source.deadline>=clock)then source.counted=true
   out[#out+1]={enemy=source.enemy,label=source.label,group=source.group,horde_type=source.horde_type,attack_type=source.attack_type,subgroup=source.subgroup,attack_inferred=source.attack_inferred}end
  local en=env[id];if en and (en.counted or en.deadline>=clock)then en.counted=true;out[#out+1]={enemy=en.enemy,label=en.label,group="environment"}end
  if #out==0 then out={{enemy="unknown_cause",label="Unknown Cause",group="unknown"}}end
  lethality_state(id,class,personal,state or "knocked_down",out,false,ms(clock))
  -- a Daemonhost that downed, killed or Warp Grabbed them takes it alone; an enemy holding them as they went is an assist
  local e=lethality[active[id]]
  local sole=state=="dead"and warp_grabs[id]or daemonhost(out[1].enemy)and out[1].enemy
  if sole then e.sources={{enemy=sole,label=label(sole),group="boss"}};e.assists=nil;return end
  local held=transitions[id];local holder=held and clock-held.at<=2 and HOLDERS[held.previous]and (held.holder or HOLDERS[held.previous])
  if not holder then return end
  local name=label(holder)
  for _,x in ipairs(e.sources)do if x.enemy==holder or x.label==name then return end end
  for _,x in ipairs(e.assists or {})do if x.enemy==holder then return end end
  e.assists=e.assists or {};e.assists[#e.assists+1]={enemy=holder,label=name,group="special"}
 end
 -- the kind of enemy seen hitting them as it held them, nil where none or two kinds were
 local function holder_of(id,state)
  local p=pins[id];if not (p and p.state==state)then return nil end
  local kind;for unit in pairs(p.units)do local n=spawns[unit].unit_name;if kind and kind~=n then return nil end;kind=n end;return kind
 end
 local function just_down(id)
  local t,st=transitions[id],states[id]
  return t and clock-t.at<=.25 and t.previous~="dead"and (st=="knocked_down"or st=="dead")and st or nil
 end
 local blitz_unknown,faith={},{}
 for u,p in pairs(profiles)do local id,class=member(u);if id then local l=context.operative_loadouts[id]
  if not blitz_by_charge(class,p.talents,l and l.talents)then blitz_unknown[id]=true end;if class=="dauntless"then faith[id]=true end end end
 local function supporter(id)
  local r=support[id];if not r then r={revives=0,saves=0,blocked=0,coherency=0,tracked=0,blitzes=not blitz_unknown[id]and 0 or nil,abilities=not faith[id]and 0 or nil};support[id]=r end
  return r
 end
 local function bump(u,field)local id=member(u);if id then local r=supporter(id);if r[field]then r[field]=r[field]+1 end end end
 -- a kill of the enemy pinning a teammate, while it pins or just after, is a save for the killer, as live I/O counts it. The enemy is the one
 -- of the pinning kind seen hitting that teammate as the pin began or during it, or any of that kind where none was seen.
 local hits,saved,fallen,blind={},{},{},{}
 local function pin_of(unit)
  local state=pinner(unit);if not state or saved[unit]then return end
  local guess,gid
  for vid,p in pairs(pins)do if p.state==state and not p.done and (not p.stop or clock-p.stop<=1.5)then
   if p.units[unit]then return p,vid end
   if not next(p.units)and (not guess or p.start<guess.start)then guess,gid=p,vid end
  end end
  return guess,gid
 end
 -- a kill naming no enemy is kept for a pinning enemy that dies with no report of its own
 local function pin_kill(unit,attacker)
  if unit==nil then if attacker then blind[#blind+1]={attacker=attacker,at=clock}end;return end
  local p,vid=pin_of(unit);if not p then return end
  p.done=true;saved[unit]=true
  if attacker and member(attacker)~=vid then bump(attacker,"saves")end
 end
 -- a blast a player set off whose own hit downs or kills, seen within a second of it: their own is a suicide, a teammate's that kills is a
 -- murder, however long the bleed-out takes
 local blasts={}
 local function blast_outcome(victim,state)
  local b=blasts[victim];if not b or b.counted or not b.caused and b.deadline<clock then return end
  if b.fatal and DOWNED[state]and clock-b.at<=1 then b.caused=true end
  if not b.caused then return end
  local outcome=b.self and DOWNED[state]and "suicides"or not b.self and (state=="dead"or state=="hogtied")and "murders"
  if not outcome then return end
  b.counted=true;incident(outcome,b.personal,not b.personal and b.id or nil,b.class)
  ff_pairs[b.id]=ff_pairs[b.id]or {};local row=ff_pairs[b.id][victim]or {damage=0,murders=0,suicides=0};ff_pairs[b.id][victim]=row;row[outcome]=row[outcome]+1
 end
 for _,ev in ipairs(events)do step()
  local kind,e=ev[2],ev[4];clock=ev[1]
  if kind==1 then
   local victim=member(e.attacked_unit_uuid)
   if not victim then pin_kill(e.attacked_unit_uuid,e.attacking_unit_uuid)
   else
    local attacker=e.attacking_unit_uuid;local id,class,personal=member(attacker)
    local amount=e.damage;local result=e.attack_result;local name=e.damage_profile_name or ""
    local _,b=enemy(attacker);local s=attacker and spawns[attacker]
    if not (type(s)=="table"and s.unit_template_name=="minion")then b=nil end
    if b and PINNER[b.name]then hits[victim]=hits[victim]or {};hits[victim][attacker]=clock;local p=pins[victim];if p and not p.stop and p.state==PINNER[b.name]then p.units[attacker]=true end end
    local fatal=result=="knock_down"or result=="died"
    local landed=result=="toughness_absorbed"or result=="toughness_absorbed_melee"or result=="toughness_broken"
    local fall=name:find("fall",1,true)or name:find("kill_volume",1,true)or name=="default"and not id and fatal
    if result=="blocked"then bump(e.attacked_unit_uuid,"blocked")end
    -- a death in mid-air taken for a fall, until the killing hit's report comes a moment later
    if fatal and not fall then fatal_hits[victim]=clock
     local a=assumed[victim];assumed[victim]=nil
     if a and clock-a.at<=.25 and env[victim]==a.source then env[victim]=nil;local e=active[victim]and lethality[active[victim]]
      if e then for i=#e.sources,1,-1 do if e.sources[i].enemy=="falls"then table.remove(e.sources,i)end end;if #e.sources==0 then e.sources[1]={enemy="unknown_cause",label="Unknown Cause",group="unknown"}end end
     end
    elseif fall then assumed[victim]=nil end
    if b and (type(amount)=="number"and amount>0 or fatal or landed)then
     if fatal then fatal_hits[victim]=clock end
     if daemonhost(b.name)and name=="daemonhost_grab"then warp_grabs[victim]=b.name end
     local previous=sources[victim]
     if not (previous and previous.counted)then
      do
       local who=CAPTAINS[b.name]and "captain"or b.name
       local group=group_of(b);local saved={enemy=who,label=label(who),group=group,horde_type=b.ranged and "ranged"or "melee",deadline=clock+10}
       if group~="boss"and group~="elite"then saved.attack_type=(e.attack_type=="melee"or e.attack_type=="ranged")and e.attack_type or nil end
       saved.subgroup=Grouping.classify(who,group,b.ranged,saved.attack_type)
       saved.attack_inferred=group=="normal"and (b.name=="cultist_assault"or b.name=="renegade_assault"or b.name=="renegade_rifleman")and not saved.attack_type or nil
       sources[victim]=saved
      end
     end
    elseif fatal and not fall and (id or name~="knocked_down_tick")then
     sources[victim]=id and id~=victim and not BLAST[name]and not BARREL[name]and {enemy="teammate",label="Teammate",group="environment",deadline=clock+10}or nil
    end
    if BARREL[name]then env[victim]={enemy="barrels",label="Barrels",deadline=clock+10}end
    local from=not b and not id and Hazards.source(name)
    if from and HAZARD[from]and (fatal or (landed or type(amount)=="number"and amount>0)and just_down(victim))then env[victim]={enemy=HAZARD[from].enemy,label=HAZARD[from].label,deadline=clock+2}
    elseif from and not HAZARD[from]and (fatal or landed or type(amount)=="number"and amount>0)then local previous=sources[victim]
     if not (previous and previous.counted)then local group=from=="renegade_wizard"and "boss"or "special"
      sources[victim]={enemy=from,label=label(from),group=group,subgroup=Grouping.classify(from,group,from=="renegade_netgunner",nil),deadline=clock+10}end
    end
    if (name:find("kill_volume",1,true)or name:find("damage_volume_instakill",1,true)or name:find("fall",1,true))and not b and (fatal or just_down(victim))and not (env[victim]and env[victim].deadline>=clock)then env[victim]={enemy="falls",label="Falls",deadline=clock+10}end
    if name:find("poxwalker_explosion",1,true)and not (sources[victim]and sources[victim].counted)then sources[victim]={enemy="chaos_poxwalker_bomber",label=label("chaos_poxwalker_bomber"),group="special",deadline=clock+10}end
    local _,vclass,vpersonal=member(e.attacked_unit_uuid)
    -- the hit that downs arrives a moment after the down; a cause that soon names a down still unknown
    if fatal or b or from then local st=just_down(victim);local i=st and active[victim];local le=i and lethality[i]
     if le then for _,src in ipairs(le.sources)do if src.enemy=="unknown_cause"then incapacitated(victim,vclass,vpersonal,st);break end end end end
    if result=="died"then incapacitated(victim,vclass,vpersonal,"dead")end
    local self_barrel=id and id==victim and BARREL[name]
    if id and type(amount)=="number"and amount>0 and (id~=victim or self_barrel)then
     local source=name=="liquid_area_fire_burning_barrel"and "barrel_fire"or BARREL[name]and "barrel_explosion"or "other"
     stats.team.friendly_fire=(stats.team.friendly_fire or 0)+amount
     if personal then stats.personal.friendly_fire=(stats.personal.friendly_fire or 0)+amount
     else local p=stats.members[id]or {class=class,counts={}};stats.members[id]=p;p.class=class or p.class;p.counts.friendly_fire=(p.counts.friendly_fire or 0)+amount;mark_reached(stats.members,p,"friendly_fire")end
     ff_pairs[id]=ff_pairs[id]or {};local row=ff_pairs[id][victim]or {damage=0,murders=0,suicides=0};ff_pairs[id][victim]=row
     row.damage=row.damage+amount;row.damage_sources=row.damage_sources or {version=1};row.damage_sources[source]=(row.damage_sources[source]or 0)+amount
    end
    if id and (BLAST[name]or name=="liquid_area_fire_burning_barrel")and (id~=victim or self_barrel)then
     local old=blasts[victim]
     if not (old and (old.counted or old.caused)and DOWNED[states[victim]])then blasts[victim]={id=id,class=class,personal=personal,self=id==victim,fatal=fatal,at=clock,deadline=clock+10}end
    end
    if result=="died"then blast_outcome(victim,"dead")elseif result=="knock_down"then local st=just_down(victim);if st then blast_outcome(victim,st)end end
   end
  elseif kind==3 then
   local p,vid=pin_of(e.unit_uuid);if p then fallen[#fallen+1]={unit=e.unit_uuid,pin=p,victim=vid,at=clock}end
  elseif kind==2 then
   local victim=member(e.interactee_unit_uuid)
   if e.event=="interaction_started"and victim and (e.interaction_type=="revive"or e.interaction_type=="rescue")then
    local actor=e.interactor_unit_uuid;local old=helpers[victim]
    if old and old.deadline>clock and old.actor~=actor then helpers[victim]={ambiguous=true,deadline=clock+4}else helpers[victim]={actor=actor,deadline=clock+4}end
   elseif e.event=="interaction_stopped"and e.result=="success"and SAVES[e.interaction_type]and e.interactor_unit_uuid~=e.interactee_unit_uuid then
    bump(e.interactor_unit_uuid,SAVES[e.interaction_type])
   end
  else
   local u=e.player_unit_uuid;local id,class,personal=member(u);local state=e.state_name
   if id and state and states[id]~=state then
    local previous=states[id];states[id]=state;transitions[id]={previous=previous,at=clock,holder=HOLDERS[previous]and holder_of(id,previous)or nil}
    if previous=="warp_grabbed"and state~="dead"then warp_grabs[id]=nil end
    if state=="warp_grabbed"then warp_grabs[id]=warp_grabs[id]or "chaos_daemonhost"end
    local was=was_down[id];was_down[id]=DOWNED[state]and (state=="knocked_down"and was~="dead"and "knocked_down"or "dead")or not UP[state]and was or nil
    if (was or previous==nil and active[id])and UP[state]then sources[id]=nil;env[id]=nil;active[id]=nil;blasts[id]=nil;warp_grabs[id]=nil end
    if state=="knocked_down"or state=="hogtied"then picked[id]=nil;helpers[id]=nil end
    if PINNED[previous]and pins[id]then pins[id].stop=clock end
    if PINNED[state]then local p={state=state,start=clock,units={}};pins[id]=p
     for unit,t in pairs(hits[id]or {})do if t>=clock-1 and pinner(unit)==state then p.units[unit]=true end end
    end
    blast_outcome(id,state)
    local event=STATE_EVENT[state]
    local seen=previous~=nil or from_start
    if state=="dead"and (previous=="falling"or previous=="ledge_hanging_falling"or previous=="catapulted")and not (fatal_hits[id]and clock-fatal_hits[id]<=1)then
     if not (env[id]and env[id].deadline>=clock)then env[id]={enemy="falls",label="Falls",deadline=clock+10};assumed[id]={at=clock,source=env[id]}end
    end
    if (state=="knocked_down"or state=="dead"or state=="hogtied"and was~="dead")and seen then incapacitated(id,class,personal,state=="hogtied"and "dead"or state)end
    if event and event~=STATE_EVENT[previous]and seen and not (was and (event=="knocked_down"or event=="died"and was=="dead"))then
     if personal and event~="died"then run.failed[event]=true end
     incident(event,personal,not personal and id or nil,class)
    end
    -- a pickup: who revived or rescued them, a bot's crediting nobody
    if (previous=="knocked_down"or previous=="hogtied")and UP[state]then
     local pending=helpers[id];local actor=pending and pending.deadline>=clock and not pending.ambiguous and pending.actor
     local aid,aclass,apersonal=member(actor)
     if not picked[id]then incident("pickup",false,nil);picked[id]=true end
     if aid then active[id]=nil
      stats.unattributed_pickups=math.max(0,(stats.unattributed_pickups or 0)-1)
      if apersonal then stats.personal.pickups=(stats.personal.pickups or 0)+1
      else local p=stats.members[aid]or {class=aclass,counts={}};stats.members[aid]=p;p.counts.pickups=(p.counts.pickups or 0)+1;mark_reached(stats.members,p,"pickups")end
      pickup_pairs[aid]=pickup_pairs[aid]or {};pickup_pairs[aid][id]=(pickup_pairs[aid][id]or 0)+1
      pickup_states[aid]=pickup_states[aid]or {};local row=pickup_states[aid][id]or {};pickup_states[aid][id]=row;row[previous]=(row[previous]or 0)+1
     elseif actor and is_player(actor)then active[id]=nil
      stats.unattributed_pickups=math.max(0,(stats.unattributed_pickups or 0)-1);stats.bot_pickups=(stats.bot_pickups or 0)+1
     end
    end
   end
  end
 end
 events=nil
 -- a pinning enemy that died with no report naming it goes to the one player whose kills named no enemy around then
 for _,f in ipairs(fallen)do if not saved[f.unit]and not f.pin.done then
  local who;for _,k in ipairs(blind)do if not k.used and math.abs(k.at-f.at)<=1 then if who==nil then who=k.attacker elseif who~=k.attacker then who=false end end end
  if who and member(who)~=f.victim then
   for _,k in ipairs(blind)do if not k.used and k.attacker==who and math.abs(k.at-f.at)<=1 then k.used=true;break end end
   f.pin.done=true;saved[f.unit]=true;bump(who,"saves")
  end
 end end
 for _,e in ipairs(lethality)do e.sources=e.sources or {}end
 if #lethality>0 then run.lethality_events=lethality end
 if next(ff_pairs)then run.friendly_fire_pairs=ff_pairs end
 if next(pickup_pairs)then run.pickup_pairs=pickup_pairs;run.pickup_states=pickup_states end

 -- the Support page: blitzes and abilities from charges spent, time alive and in coherency from the coherency reports
 for _,e in rows(ds.PlayerAbilities)do step()
  if type(e.charge_delta)=="number"and e.charge_delta<0 then
   if e.ability_type=="combat_ability"then bump(e.player_unit_uuid,"abilities")elseif e.ability_type=="grenade_ability"then bump(e.player_unit_uuid,"blitzes")end
  end
 end
 local last=0
 for _,e in rows(ds.PlayerUnitStatus)do step();if type(e.time)=="number"and e.time>last then last=e.time end end
 for _,e in rows(ds.AttackReportManager)do step();if type(e.time)=="number"and e.time>last then last=e.time end end
 -- a unit lives from its spawn to its death or the same character's next spawn; Power DI writes no coherency exit for a unit that dies.
 -- On a late join or a rejoin Power DI gives every teammate already there spawn time 0, a unit a rejoin left behind included, so a unit is
 -- counted from its own first row in any datasource, the player's own spawn at the earliest, and one with no rows not at all.
 local alive,born,ends,open,spans={},{},{},{},{}
 local first,final
 local function scan_rows()first,final={},{};local ours={};for u in pairs(profiles)do if member(u)then ours[u]=true end end
  for _,source in pairs(ds)do for _,e in rows(source)do step();local t=e.time
   if type(t)=="number"and t<=86400 then for _,f in ipairs(UNIT_FIELDS)do local u=e[f]
    if u~=nil and ours[u]then if first[u]==nil or t<first[u]then first[u]=t end;if final[u]==nil or t>final[u]then final[u]=t end end
   end end
  end end
 end
 if not full then scan_rows()end
 for u in pairs(profiles)do local s=spawns[u];if member(u)and type(s)=="table"and type(s.time)=="number"then
  if full then born[u]=s.time elseif first[u]then born[u]=math.max(s.time,spawn_at or s.time,first[u])end
 end end
 for _,e in rows(ds.PlayerUnitStatus)do step();local u=e.player_unit_uuid
  if born[u]and e.state_name=="dead"and type(e.time)=="number"and e.time>=born[u]and (ends[u]==nil or e.time<ends[u])then ends[u]=e.time end
 end
 -- two units of one character that still start together: the one whose rows end first ends at its last row
 local function earlier(u,v)local a,b=final[u]or born[u],final[v]or born[v];if a~=b then return a<b end;return tostring(u)<tostring(v)end
 local lives={}
 for u,t in pairs(born)do local id=member(u);local stop=math.min(ends[u]or last,last)
  for v,t2 in pairs(born)do if v~=u and member(v)==id then
   if t2>t and t2<stop then stop=t2
   elseif t2==t then if not final then scan_rows()end;if earlier(u,v)then stop=math.min(stop,final[u]or t)end end
  end end
  ends[u]=math.max(t,stop);lives[id]=lives[id]or {};lives[id][#lives[id]+1]={t,ends[u]}
 end
 -- a character's time alive is the union of its units' lives, less the time the player was away
 local function covered(list_)table.sort(list_,function(x,y)return x[1]<y[1]end)
  local total,a,b=0,nil,nil
  for _,s in ipairs(list_)do if a==nil or s[1]>b then if a then total=total+b-a-gone(a,b)end;a,b=s[1],s[2]else b=math.max(b,s[2])end end
  if a then total=total+b-a-gone(a,b)end;return total
 end
 for id,list_ in pairs(lives)do alive[id]=covered(list_)end
 local function close(u,o,t)local a=open[u]and open[u][o];if not a then return end;open[u][o]=nil
  local b=math.min(t,ends[u]or last,ends[o]or last);if b>a then local id=member(u);spans[id]=spans[id]or {};spans[id][#spans[id]+1]={a,b}end
 end
 for _,e in rows(ds.HuskCoherencyExtension)do step()
  local u,o=e.player_unit_uuid,e.coherency_player_unit_uuid
  if member(u)and o and o~=u and type(e.time)=="number"then
   if e.event=="enter"then open[u]=open[u]or {};open[u][o]=open[u][o]or e.time elseif e.event=="exit"then close(u,o,e.time)end
  end
 end
 for u,partners in pairs(open)do for o in pairs(partners)do close(u,o,last)end end
 -- a character's time in coherency is the union of its units' spans, so two partners at once count once, less the time the player was away
 for id,list_ in pairs(spans)do supporter(id).coherency=covered(list_)end
 for id,r in pairs(support)do r.tracked=alive[id]or 0;r.coherency=math.min(r.coherency,r.tracked)end
 if next(support)then run.support=support end
 return run
end

return Convert
