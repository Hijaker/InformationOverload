-- Information Overload: one mission's page, also shown as Last Mission.
-- the clear time of a match another mod saved is the mission length it saved
local RUN_SOURCE={scores="The mission length Scores saved, as no clock timed this match.",dopamine="The mission length DOPAMINE saved, as no clock timed this match."}
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local D=mod:io_dofile(base.."io_view_definitions")
local Overview=mod:io_dofile(base.."io_overview")
local Labels=mod:io_dofile(base.."saved_labels")
local Private=mod:io_dofile(base.."private_games")
local Data=mod:io_dofile(base.."io_data_missions")
local People=mod:io_dofile(base.."mission_presentation")
local Team=mod:io_dofile(base.."team_damage")
local H=mod:io_dofile(base.."history_presentation");local Catalog=mod:io_dofile(base.."enemy_catalog")
local Times=mod:io_dofile(base.."mission_times")
local Patch=mod:io_dofile(base.."game_patch")
local Faction=mod:io_dofile(base.."havoc_faction")
local Friends=mod:io_dofile(base.."friend_stats")
local Identity=mod:io_dofile(base.."player_identity")
local Timeline=mod:io_dofile(base.."combat_timeline")
local Executions=mod:io_dofile(base.."hyper_critical");local SquadBuilds=mod:io_dofile(base.."squad_builds").builds
local KillStreaks=mod:io_dofile(base.."kill_streaks")
local Graph=mod:io_dofile(base.."io_mission_graph")
local Proximity=mod:io_dofile(base.."squad_proximity")
local Clutch=mod:io_dofile(base.."clutch_tracking")
local Nav=mod:io_dofile(base.."dashboard_navigation")
local Build=mod:io_dofile(base.."io_build_page")
local Leave=mod:io_dofile(base.."io_data_people")
local ARMOUR_NAME=Leave.ARMOUR_NAME
local Trials=mod:io_dofile(base.."mortis_trials")
local HitStreak,HealthStreak=KillStreaks.hit,KillStreaks.health
-- who can be tracked on the Friends page: anyone known by id who isn't already a Steam friend
local function trackable(tracker,c,actor)
 local idn=c.operative_identities and c.operative_identities[actor]or {};local roster=c.operative_roster and c.operative_roster[actor]or {}
 local key=Identity.key(roster)or Identity.key(idn);if not key or Friends.is_friend(key,roster)then return nil end
 local t=tracker.data.friend_tracking;return {id=key,on=t and t.tracked and Identity.lookup(t.tracked,key)and true or false,name=idn.steam_name or roster.steam_name or idn.friend_name or roster.friend_name or idn.name or roster.name}
end
local C,DASH,fmt=D.c,Overview.dash,Data.fmt
local function armour(k)return ARMOUR_NAME[k]or "Unknown"end
local TABS={{"endscreen","Debrief"},{"build","Build"},{"overview","Overview"},{"damage","Damage"},{"ff","Friendly Fire"},{"deaths","Deaths"},{"atk","Attacks"}}
local CATS={{"total","All Damage","Total Damage"},{"melee","Melee","Melee Damage"},{"ranged","Ranged","Ranged Damage"},{"companion","Companion","Companion Damage"},{"dot","Damage Over Time","Damage Over Time"},{"dot_bleed","Bleed","Bleed"},{"dot_burn","Burn","Burn"},{"dot_soulblaze","Soulblaze","Soulblaze"},{"dot_toxin","Toxin","Toxin"},{"dot_sanctification","Sanctification","Sanctification"},{"other","Other","Other Damage"}}
local DOTS={{"dot_bleed","Bleed"},{"dot_burn","Burn"},{"dot_soulblaze","Soulblaze"},{"dot_toxin","Toxin"},{"dot_sanctification","Sanctification"},{"dot_other","Other DoT"}}
local function pct(n,d)if not d or d<=0 then return DASH end;return string.format("%.1f%%",100*n/d)end
local find=Overview.run_by_id
local function stamp(run,n)return type(n)=="number"and Times.format(Times.marker(run,n))or nil end
local function plain(s)return (tostring(s):gsub("{#[^}]*}",""))end
local function you_first(a,b)if a.you~=b.you then return a.you==true end;return a.label<b.label end
local function enemy(s)
 if type(s)~="string"or s==""then return DASH end
 local function one(k)
  if k:find("loc_breed_display_name_",1,true)==1 then local l=Localize(k);return type(l)=="string"and l~=""and not l:find("<unlocalized",1,true)and l or "Unknown Enemy"end
  if k:find("_",1,true)and k:match("^[%w_]+$")then local key="loc_breed_display_name_"..k;local l=Localize(key);return type(l)=="string"and l~=""and l~=key and not l:find("<unlocalized",1,true)and l or "Unknown Enemy"end
  return k
 end
 local out={};for part in (s..", "):gmatch("(.-), ")do out[#out+1]=one(part)end;return table.concat(out,", ")
end
-- a weapon by its name; a best hit saves the readable name already, which stands as it is if the lookup knows nothing of it
local function weapon(id)local n=Labels.weapon(id);if n then return n end
 if type(id)=="string"and id:find("[%s%u]")then return id end end
-- the first matches saved the game's placeholder for a modifier it could not name, so the game is asked again and one it still cannot name is left off
local function modifier(id,name)
 if type(name)~="string"or not name:find("<unlocalized",1,true)then return name end
 local ok,label=pcall(function()
  local m=require("scripts/settings/mutator/mutator_templates")[id];local s=require("scripts/settings/circumstance/circumstance_templates")[id]
  local key=type(m)=="table"and m.display_name or type(s)=="table"and (s.display_name or type(s.ui)=="table"and s.ui.display_name)
  if type(key)=="string"then local l=Localize(key);if l~=key then return l end end
 end)
 if ok and type(label)=="string"and label~=""and not label:find("<unlocalized",1,true)then return label end
end
-- an entry that is the player: the character's own, or one kept under its unit before the character was known
local function is_me(id,p,me)return id~="unknown_operative"and (p.personal==true or tostring(id)==me)end
local function mine(data,c)local me,ids=tostring(c.character),{};for id,p in pairs(data and data.members or {})do if is_me(id,p,me)then ids[id]=true end end;return ids end
local function damage_types(data,player)
 local rows={}
 -- another mod's save sorts no damage by kind and keeps no overkill on bosses; its useful damage or overkill can be unknown too
 local mods=data.basis=="other_mods";local useful,over=Team.known(data,player,"useful"),Team.known(data,player,"overkill")
 for _,e in ipairs({{"total","All Damage"},{"melee","Melee"},{"ranged","Ranged"},{"companion","Companion"},{"dot","Damage Over Time"},{"other","Other"},{"boss","Boss Damage"}})do
  local b=Team.summary(data,player,e[1]);local boss=e[1]=="boss"
  if b.reported>0 and not (mods and e[1]=="other")then rows[#rows+1]={e[2],not (useful or boss)and DASH or fmt(b.useful)..((mods and boss or not over)and ""or " · "..pct(b.overkill,b.reported).." Overkill")}end
 end
 return rows
end
local function shape(tracker,run)
 local c=run.context;local m={map=tracker:run_mission_name(c),faction=c.mode=="havoc"and Faction.label(c.havoc_faction)or nil}
 m.scope={{"Mode:",Overview.mode_names[Private.mode(c)]or DASH},{"Difficulty:",(Private.mode(c)=="private"and Overview.private_label(c)or Overview.diff_label(c))},{"Patch:",c.patch and Patch.name(c.patch)or DASH}}
 local info={{"Date",run.started_at and H.timestamp(run.started_at)or DASH},{"Match","#"..tostring(run.id and Overview.number(tracker,run.id)or DASH)},{"Result",(run.victory and "Victory"or "Defeat")..((run.full==false or run.interrupted==true) and ", Partial Mission"or "")..(type(run.imported)=="table"and ", Imported"or "")},
  {"Difficulty",Overview.diff_label(c)},{"Your Class",Overview.class_names[c.class]or DASH}}
 local mods={};for id,name in pairs(c.modifiers or {})do name=modifier(id,name);if id~="mutator_increased_difficulty"and id~="mutator_highest_difficulty"and type(name)=="string"and name~=""then mods[#mods+1]=name end end;table.sort(mods)
 if #mods>0 then info[#info+1]={"Modifiers",table.concat(mods,", ")}end
 if c.mode=="mortis"then for _,r in ipairs(Trials.info(run.trial,run.victory))do info[#info+1]=r end;m.boons=Trials.boons(run.trial)end
 local opts=mod.io_display_options and mod.io_display_options()or {}
 local completion=Times.completion(run)
 if Times.estimate(run)then
  info[#info+1]={"Clear Time",Times.estimate_text(Times.estimate(run)),tip={"Clear Time, Estimated",RUN_SOURCE[type(run.imported)=="table"and run.imported.from]or "Estimated from Power DI's data, where its record of the match stops, as no clock timed this match.",
   Times.counts(run,run.completion_time)and "Imported Matches Count For Records is on, so it counts as a clear time."or "This estimate counts for no best clear, record or average."}}
 elseif run.victory and completion and type(completion.seconds)=="number"then
  local t=completion;local chosen=t.source=="mission_clock"and Times.clock_marker(run,opts.boss_map_timing and "boss"or "victory")
  local tip=t.source=="backend"and {"Clear Time","The mission's completion time, as the server reports it.","Every server time is worked out this way, so results stay consistent across hardware, latency and each map's win conditions."}
   or t.source=="manual"and {"Clear Time","This time was typed in with Set Mission Time.","A Havoc 40 win not played from the start has no clock of its own."}
   or {"Clear Time","This match has no server time, so its time comes from the mission's own clock."}
  info[#info+1]={"Clear Time",chosen and stamp(run,chosen)or t.source=="mission_clock"and DASH or Times.format(t.seconds),tip=tip}
 end
 -- older matches kept no combat timeline; the match file is the one Team.from_run reads below
 if type(run.collector_faults)=="table"and next(run.collector_faults)then
  info[#info+1]={"Data","Partly Recorded",tip={"Partly Recorded","Part of what Information Overload records failed during this match, as a game patch can cause.","Some of its figures may be missing or low.",run.part_lost and "It counts in no record, streak or average."or nil}}
 end
 local health=Timeline.best_health_streak(run);info[#info+1]={HealthStreak.title,health and tostring(health)or "Not Recorded",tip=HealthStreak.tip}
 local streak=Timeline.best_streak(run);info[#info+1]={HitStreak.title,streak and tostring(streak)or "Not Recorded",tip=HitStreak.tip}
 m.info=info
 -- a count another mod's save never held is not known, nil
 local function count(n,f)if tracker.incident_count then return tracker.incident_count(run,n,f)end;return n[f]or 0 end
 local people=People.people(run,tracker);m.people={};local shared=Nav.shared_support(run)
 for _,p in ipairs(people)do local n=p.counts or {};local id=p.personal and tostring(c.character)or p.id
  local kept=run.support and run.support[id]
  m.people[#m.people+1]={kept=kept~=nil,hp_lost=kept and kept.hp_lost,revives=shared and shared[id]and tonumber(shared[id].revives)or 0,saves=shared and shared[id]and tonumber(shared[id].saves)or 0,name=p.name,me=p.personal==true,id=id,downs=count(n,"downs"),deaths=count(n,"deaths"),pickups=n.pickups or 0,track=not p.personal and p.id and trackable(tracker,c,p.id)or nil}
 end
 local data=Team.from_run(run)
 if data then
  -- the player's own damage as the Damage tab gives it, for the graph's All Damage; every entry that is the player, as one keyed by its unit before its character was known
  local you=mine(data,c);local yours=Team.summary(data,you,"total").reported;if yours>0 then m.you_reported=yours end
  local total=Team.summary(data,nil,"total");m.team={}
  m.team=damage_types(data,nil)
  if total.unknown>0 then m.team[#m.team+1]={"Uncertainty",100*total.unknown/total.reported<0.1 and "<0.1%"or pct(total.unknown,total.reported)}end
  m.share={};if not Team.no_share(data,you)then for _,p in ipairs(m.people)do local u=Team.summary(data,p.me and you or p.id,"total").useful;if u>0 then m.share[#m.share+1]={name=p.me and "You"or p.name,me=p.me,v=u}end end end
  table.sort(m.share,function(a,b)if a.me~=b.me then return a.me end;return a.v>b.v end);m.useful=total.useful
  m.armour={};for key in pairs(Team.armours(data))do local u=Team.summary(data,nil,"total",key).useful;if u>0 then m.armour[#m.armour+1]={armour(key),u}end end
  table.sort(m.armour,function(a,b)return a[2]>b[2]end)
 end
 return m
end
local function available(run)
 local pr=run.party_records;local own=run.incidents and run.incidents.personal
 return {overview=true,endscreen=run.context~=nil and not run.context.psykhanium_log,damage=Team.from_run(run)~=nil,ff=run.friendly_fire_pairs~=nil or run.incidents~=nil and not (Team.other_mod(run)and (own==nil or own.friendly_fire==nil)),
  build=true,deaths=run.incidents~=nil or run.lethality_events~=nil or run.pickup_pairs~=nil,atk=pr~=nil and type(pr.members)=="table"and next(pr.members)~=nil}
end
-- Damage: one total, its parts and the armour split, for the team or one operative
local function damage_shape(tracker,run,operative,category)
 local data=Team.from_run(run);if not data then return nil end
 local c=run.context;local me=tostring(c.character)
 local d={operatives={},categories={},snap=data.basis=="local_attack_snapshots"}
 local members,people={},{}
 for id,p in pairs(data.members or {})do members[id]=p end
 if not d.snap then
  for id,p in pairs(c.operative_roster or {})do members[id]=members[id]or p end
  for id,p in pairs(c.operative_identities or {})do members[id]=members[id]or p end
  if c.character~=nil then members[me]=members[me]or {class=c.class}end
  d.operatives[1]={value="overall",label="Overall"}
 end
 -- the player is one operative, however many entries the match keeps for them
 local you,class=mine(data,c),nil
 for id,p in pairs(members)do
  if id~="unknown_operative"then
   if is_me(id,p,me)then you[id]=true;class=class or p.class
   else people[#people+1]={value="p:"..tostring(id),id=id,label=People.name(c,id,tracker,p.class),you=false}end
  end
 end
 if next(you)then people[#people+1]={value="p:"..me,id=you,label=People.name(c,me,tracker,class),you=true}end
 table.sort(people,you_first)
 for _,p in ipairs(people)do d.operatives[#d.operatives+1]=p end
 d.cur=d.operatives[1]
 for _,o in ipairs(d.operatives)do if o.value==operative then d.cur=o;break end end
 if not d.cur then return d end
 for _,e in ipairs(CATS)do
  if e[1]=="total"or not (e[1]=="other"and data.basis=="other_mods")and Team.summary(data,d.cur.id,e[1]).reported>0 then
   local option={value=e[1],label=e[2],title=e[3]}
   d.categories[#d.categories+1]=option
   if e[1]==category then d.kind=option end
  end
 end
 d.kind=d.kind or d.categories[1]
 local player,cat=d.cur.id,d.kind.value
 local b=Team.summary(data,player,cat);d.title=d.kind.title
 local function is(id)return Team.picks(player,id)end
 local held=false;for id in pairs(data.members or {})do if player~=nil and is(id)then held=true end end
 d.missing=player~=nil and not held
 -- the team's view: each operative's useful damage of the kind picked, biggest first, each row opening that operative's view
 if not player then d.ops={};local all,part=0,Team.no_share(data,you)
  for _,p in ipairs(people)do local s=Team.summary(data,p.id,cat);local u=s.useful;if not Team.known(data,p.id,"useful")or part and s.unknown>=s.reported then u=nil end
   if u and u>0 or not u and s.reported>0 then d.ops[#d.ops+1]={label=p.label,value=p.value,you=p.you,u=u};all=all+(u or 0)end end
  -- one whose useful damage is unknown goes last, and leaves everyone without a share
  table.sort(d.ops,function(x,y)return (x.u or -1)>(y.u or -1)end);if not part then for _,o in ipairs(d.ops)do o.share=all>0 and o.u/all or 0 end end
 end
 if player and cat=="total"then
  d.types={}
  for _,row in ipairs(damage_types(data,player))do d.types[#d.types+1]={l=row[1],v=row[2]}end
 end
 local useful,over=Team.known(data,player,"useful"),Team.known(data,player,"overkill")
 d.total={{l="Damage",v=fmt(b.reported)},{l="Useful Damage",v=useful and fmt(b.useful)or DASH},{l="Overkill",v=over and fmt(b.overkill)or DASH},{l="Overkill %",v=over and pct(b.overkill,b.reported)or DASH}}
 if (b.capped or 0)>0 then d.total[#d.total+1]={l="Prevented By Hit Cap",v=fmt(b.capped)}end
 if b.unknown>0 then d.total[#d.total+1]={l="Uncertainty",v=100*b.unknown/b.reported<0.1 and "<0.1%"or pct(b.unknown,b.reported)}end
 local recorded,keys={},{}
 for id,mem in pairs(data.members or {})do if id~="unknown_operative"and is(id)then for _,g in pairs(mem.groups or {})do for key,bk in pairs(g)do if key~="void_shield"and (bk.reported or 0)>0 then recorded[key]=true end end end end end
 for key in pairs(recorded)do local a=Team.summary(data,player,cat,key);if a.reported>0 then keys[#keys+1]={key=key,b=a}end end
 table.sort(keys,function(x,y)if x.b.useful~=y.b.useful then return x.b.useful>y.b.useful end;return x.b.reported>y.b.reported end)
 d.armour={};for _,k in ipairs(keys)do local a=k.b;local split=a.unknown<a.reported;if not split then d.unsplit=true end
  d.armour[#d.armour+1]={{armour(k.key),sub=not split and "No Armour Split"or nil},split and useful and pct(a.useful,b.useful)or nil,fmt(a.reported),split and useful and fmt(a.useful)or nil,split and over and fmt(a.overkill)or nil,split and over and pct(a.overkill,a.reported)or nil}
 end
 if cat=="dot"then d.parts={};for _,e in ipairs(DOTS)do local x=Team.summary(data,player,e[1]);if x.reported>0 then d.parts[#d.parts+1]={e[2],pct(x.reported,b.reported),fmt(x.reported),fmt(x.overkill).." · "..pct(x.overkill,x.reported),n=x.reported,kind=e[1]}end end
  table.sort(d.parts,function(x,y)return x.n>y.n end)
  -- only your own hits are counted one by one, so the tick figures are yours alone: the squad's totals keep no count
  if d.cur.you then d.ticks={};for _,p in ipairs(d.parts)do local g=(run.damage or {})[p.kind];local a=g and g.all
   if a and (a.hits or 0)>0 then d.ticks[#d.ticks+1]={p[1],a.tick_low and fmt(math.floor(a.tick_low+.5))or DASH,fmt(math.floor(a.total/a.hits+.5)),a.tick_high and fmt(math.floor(a.tick_high+.5))or DASH}end end end
 end
 return d
end
-- Friendly Fire, as the match keeps it
local function ff_shape(tracker,index)
 local f=People.friendly_fire_data(tracker,index)
 for _,p in ipairs(f.people)do p.name=plain(p.name);for _,r in ipairs(p.rows)do r.name=plain(r.name)end end
 return f
end
-- deaths and pickups, as the match keeps them, each enemy by its name
local function deaths_shape(tracker,index)
 local d=People.deaths_data(tracker,index)
 for _,k in ipairs({"deaths","pickups","unknown"})do for _,p in ipairs(d[k])do p.name=plain(p.name);for _,r in ipairs(p.rows)do if r.label then r.name=enemy(r.label)elseif r.name then r.name=plain(r.name)end end end end
 return d
end
-- Attacks: kill types and the biggest hits for one operative
local BEST={{"single_hit","Biggest Single-Target Hit"},{"melee_cleave","Biggest Melee Cleave"},{"explosive_single_hit","Biggest Single Target Explosion"}}
local function attack_shape(tracker,run,sel)
 local members=run.party_records and run.party_records.members or {};local c=run.context;local me=tostring(c.character)
 -- the player is one operative: kills added up over every entry that is them, and each biggest hit the biggest of theirs
 local a={opts={}};local you
 for id,p in pairs(members)do
  if is_me(id,p,me)then you=you or {kills={},best={}}
   for f,v in pairs(p.kills or {})do if type(v)=="number"then you.kills[f]=(you.kills[f]or 0)+v end end
   for _,e in ipairs(BEST)do local r=p.best and p.best[e[1]];local was=you.best[e[1]]
    if r and type(r.value)=="number"and not (e[1]=="single_hit"and (r.category=="explosion"or Executions.saved_execution(run,id,true,r,Timeline)))and not (e[1]=="melee_cleave"and r.targets==1)and (not was or r.value>was.value)then you.best[e[1]]=r end end
   you.class=you.class or p.class;you.id=you.id or id
  else a.opts[#a.opts+1]={value=tostring(id),key=id,label=People.name(c,id,tracker,p.class),you=false}end
 end
 if you then a.opts[#a.opts+1]={value=me,member=you,label=People.name(c,c.character~=nil and me or you.id,tracker,you.class),you=true}end
 table.sort(a.opts,you_first);for _,o in ipairs(a.opts)do if o.value==sel then a.cur=o end end;a.cur=a.cur or a.opts[1]
 if not a.cur then return a end
 local p=a.cur.member or members[a.cur.key]or {};local k=p.kills or {}
 -- a DOPAMINE match keeps the player's horde count on the match alone, with no melee and ranged split; one whose save lacked a kind has none, shown as a dash
 local own=a.cur.you and k.horde_melee==nil and k.horde_ranged==nil
 local horde=own and run.kill_categories and run.kill_categories.horde or nil
 local dopamine=own and type(run.imported)=="table"and run.imported.from=="dopamine"
 local kinds=(horde or dopamine)and {{"horde","Horde"},{"elite","Elites"},{"special","Specials"},{"boss","Bosses"}}or {{"horde_melee","Melee Horde"},{"horde_ranged","Ranged Horde"},{"elite","Elites"},{"special","Specials"},{"boss","Bosses"}}
 local function n(f)if f=="horde"then return horde or 0 end;return k[f]or 0 end
 -- a kind another mod's save did not count
 local cats=own and run.kill_categories or not own and k or {};local function lacks(f)if f=="horde"then return not horde end;return Team.other_mod(run)and (k[f]==nil or dopamine and cats[f]==nil)end
 local typed=0;for _,e in ipairs(kinds)do typed=typed+n(e[1])end
 local kills=a.cur.you and type(run.kills)=="number"and run.kills or k.total or typed
 -- nor is a teammate's total known where the save kept no kills at all
 local lost=run.part_lost=="damage"or not a.cur.you and Team.other_mod(run)and k.total==nil and typed==0
 a.kills={{l="Kills",v=lost and DASH or Overview.commas(kills)}}
 for _,e in ipairs(kinds)do a.kills[#a.kills+1]={l=e[2],v=not lost and not lacks(e[1])and Overview.commas(n(e[1]))or DASH,ind=true}end
 if kills>typed then a.kills[#a.kills+1]={l="No Type",v=Overview.commas(kills-typed),ind=true}end
 a.best={};for _,e in ipairs(BEST)do local r=p.best and p.best[e[1]]
  -- a match saved before explosions were kept apart holds its biggest explosion as its single-target hit too
  if r and e[1]=="single_hit"and (r.category=="explosion"or not a.cur.you and Executions.saved_execution(run,a.cur.key,false,r,Timeline,SquadBuilds))then r=nil end
  -- a match saved before a cleave had to be two enemies can hold a swing at one as its biggest
  if r and e[1]=="melee_cleave"and r.targets==1 then r=nil end
  if r and type(r.value)=="number"then local rows={{l="Damage",v=fmt(r.value)}}
   local named=weapon(r.weapon);if named then rows[#rows+1]={l="Weapon",v=named}end
   if r.enemy then rows[#rows+1]={l="Enemy",v=enemy(r.enemy)}end
   if r.armour then rows[#rows+1]={l="Armour",v=armour(r.armour)}end
   if e[1]=="melee_cleave"and r.hits then rows[#rows+1]={l="Hits",v=tostring(r.hits)};rows[#rows+1]={l="Targets",v=tostring(r.targets or DASH)}end
   a.best[#a.best+1]={title=e[2],rows=rows}
  end
 end
 return a
end
local function card_h(n)return 52+n*26 end
-- a value wider than its 300 goes on as many rows as it needs, broken between words, so a long list of modifiers never runs into the next row
local function wrapped(view,rows)
 local out={}
 for _,r in ipairs(rows)do local s=tostring(r[2])
  if view:_w(s,16)<=300 then out[#out+1]=r else
   local line,first="",true
   for word in s:gmatch("%S+")do local try=line==""and word or line.." "..word
    if line~=""and view:_w(try,16)>300 then out[#out+1]=first and {r[1],line,tip=r.tip}or {"",line,more=true};first=false;line=word else line=try end
   end
   if line~=""then out[#out+1]=first and {r[1],line,tip=r.tip}or {"",line,more=true}end
  end
 end
 return out
end
local function lead(view,cv,text,h)return {wide=true,h=h or 24,gap=6,draw=function(x,y,w)cv:text(text,x,y,w,24,14,C.muted,"left",D.font.medium)end}end
local function kv_card(view,cv,title,rows,sub,col)return {col=col,h=card_h(#rows),draw=function(x,y,w)view:_card(cv,x,y,w,card_h(#rows),title,sub);Data.kv(view,cv,x,y+45,w,rows)end}end
local function squad_proximity(view,cv,tracker,run)
 local total=Proximity.summary(run.measurements)
 -- a late join's or a rejoin's coherency is a share of the time it was there for
 local elapsed=Times.elapsed(run);local duration=Times.rate_seconds(run,elapsed)
 -- with a teammate, a share of the time they were there for too; a dash when that is not known
 local function share(row,id)
  local d=duration;if id then d=Times.operative_seconds(run,id,elapsed)end
  return row.observed_seconds>0 and d and pct(math.min(row.coherent_seconds,d),d)or DASH
 end
 local rows={}
 for id,member in pairs(total.members)do
  if member.observed_seconds>0 or member.distance_seconds>0 then
   local owner=Proximity.mastiff_owner(id)
   local name=People.name(run.context or {},owner or id,tracker)
   if owner then name=name=="You" and "Your Cyber-Mastiff" or name.."’s Cyber-Mastiff" end
   local distance=member.distance_seconds>0 and string.format("%.1f m",member.metre_seconds/member.distance_seconds)or DASH
   rows[#rows+1]={name,share(member,owner or id),distance,id=id}
  end
 end
 if total.observed_seconds==0 and total.mastiff.observed_seconds==0 and #rows==0 then return end
 table.sort(rows,function(a,b)if a[1]==b[1]then return a.id<b.id end;return a[1]<b[1]end)
 table.insert(rows,1,{"Your Time Near Team",share(total),DASH})
 local dog=total.mastiff
 if dog.observed_seconds>0 then rows[#rows+1]={"Your Cyber-Mastiff",share(dog),DASH}end
 local h=76+Data.table_h(#rows)
 return {h=h,draw=function(x,y,w)view:_card(cv,x,y,w,h,"Squad Proximity");Data.table(view,cv,x,y+64,w,{{"Operative"},{"Coherency",w-140},{"Distance",w-30}},rows)end}
end
-- each operative's revives and saves, only those with any, in a match played with someone else
local function revives_saves(view,cv,m)
 local with={};for _,p in ipairs(m.people)do if p.revives>0 or p.saves>0 then with[#with+1]=p end end
 if #with==0 then return end
 local h=86+#with*32
 return {h=h,draw=function(x,y,w)view:_card(cv,x,y,w,h,"Revives And Saves")
  local hy=y+46;cv:text("Operative",x+35,hy,200,30,14,C.muted);cv:text("Revives",x+w-200,hy,80,30,14,C.muted,"right")
  cv:text("Saves",x+w-120,hy,94,30,14,C.muted,"right");cv:rect(x+25,hy+29,w-50,1,C.frame,true)
  for i,p in ipairs(with)do local ry=hy+30+(i-1)*32;cv:text(p.name,x+35,ry,320,32,16,C.label);cv:text(tostring(p.revives),x+w-200,ry,80,32,16,C.value,"right");cv:text(tostring(p.saves),x+w-120,ry,94,32,16,C.value,"right");cv:rect(x+25,ry+31,w-50,1,C.line,true)end
 end}
end
-- each operative's clutches, one row each, only those with any
local function clutches(view,cv,m,run)
 local by,rows=Clutch.shown(run),{}
 for _,p in ipairs(m.people)do local t=Clutch.text(by[p.me and "me"or tostring(p.id)]);if t then rows[#rows+1]={p.name,t}end end
 if #rows==0 then return end
 local h=card_h(#rows)+24
 return {h=h,draw=function(x,y,w)view:_card(cv,x,y,w,h,"Clutches");cv:text("Last one standing until a teammate was back up.",x+36,y+42,w-60,20,14,C.muted,"left",D.font.medium);view:_rows(cv,x,y+68,w,rows)end}
end
-- the causes a Havoc leave counted as Leave Abuse was made to escape, as departure_events keeps them
local function causes(run,player)
 local out,seen={},{}
 for _,e in ipairs(type(run.departure_events)=="table"and run.departure_events or {})do
  if e.player==player and type(e.cause)=="string"and not e.failed and e.eligible~=false and not seen[e.cause]then seen[e.cause]=true;out[#out+1]=Catalog.label(e.cause)end
 end
 return #out>0 and table.concat(out,", ")or nil
end
local function departed_id(run,player)for _,e in ipairs(type(run.all_departures)=="table"and run.all_departures or {})do if e.player==player and e.character_id~=nil then return e.character_id end end end
-- Leave Abuse: each operative's leaves and their cause, or only how many while Name Leave Abusers is off
local function leave_abuse(view,cv,tracker,run)
 local rows,n={},0
 for key,e in pairs(type(run.leave_abuse)=="table"and run.leave_abuse or {})do local k=type(e)=="table"and tonumber(e.count)or 0
  if k>0 then n=n+k;local cause=causes(run,key);rows[#rows+1]={People.name(run.context or {},departed_id(run,key)or key,tracker,e.class,e.name),Leave.left_times(k)..(cause and " · "..cause or "")}end
 end
 if n==0 then return end
 table.sort(rows,function(a,b)return a[1]<b[1]end)
 local named=Nav.show_leave_abuse();if not named then rows={{"Leaves To Escape",tostring(n)}}end
 local h=card_h(#rows)+24+(named and 0 or 24)
 return {h=h,draw=function(x,y,w)view:_card(cv,x,y,w,h,"Leave Abuse");cv:text(Leave.LEAVE_NOTE,x+36,y+42,w-60,20,14,C.muted,"left",D.font.medium);view:_rows(cv,x,y+68,w,rows)
  if not named then cv:text("Names are hidden while Name Leave Abusers is off in Settings › Display.",x+36,y+68+#rows*26,w-60,20,14,C.muted,"left",D.font.medium)end end}
end
-- a leave's mission time: its gameplay-clock stamp, or on an older single-part match the mission's end less how long before the end it was;
-- at and returned_at are the collector's own clock, good only for the gap between them
local function left_at(run,e)
 if type(e.mission_at)=="number"then return Times.marker(run,e.mission_at)end
 local marks=run.completion_markers or {};local stop=marks.end_conditions or marks.left
 if run.resumed or type(run.timing_origin)~="number"or type(stop)~="number"or type(e.seconds_before_end)~="number"then return end
 return math.max(0,stop-run.timing_origin-e.seconds_before_end)
end
local function back_at(run,e)
 if type(e.returned_mission_at)=="number"then return Times.marker(run,e.returned_mission_at)end
 local t=left_at(run,e);if t and type(e.at)=="number"and type(e.returned_at)=="number"and e.returned_at>=e.at then return t+e.returned_at-e.at end
end
-- who left: the mission time they left and came back, as all_departures keeps them, and a Havoc leave's cause from departure_events
local function left_mission(view,cv,tracker,run)
 local list=type(run.all_departures)=="table"and run.all_departures or {}
 local events=type(run.departure_events)=="table"and run.departure_events or {}
 local function mss(t)return t and Leave.mss(t)or DASH end
 local rows,any={},false
 for _,e in ipairs(list)do if type(e)=="table"then
  local cause;for _,ev in ipairs(events)do if ev.player==e.player and type(ev.cause)=="string"and type(ev.at)=="number"and type(e.at)=="number"and math.abs(ev.at-e.at)<=1 then cause=Catalog.label(ev.cause);break end end
  any=any or cause~=nil
  local back=e.returned and back_at(run,e)
  rows[#rows+1]={People.name(run.context or {},e.character_id or e.player,tracker,e.class,e.name),mss(left_at(run,e)),not e.returned and "No"or back and mss(back)or "Yes",cause}
 end end
 if #rows==0 then return end
 local h=76+Data.table_h(#rows)
 return {h=h,draw=function(x,y,w)view:_card(cv,x,y,w,h,"Left The Mission")
  local cols=any and {{"Operative"},{"Left",w-280},{"Came Back",w-160},{"Cause",w-30}}or {{"Operative"},{"Left",w-160},{"Came Back",w-30}}
  Data.table(view,cv,x,y+64,w,cols,rows)end}
end
local function overview(view,cv,tracker,m,run)
 view:_sheet(cv,D.sheet)
 local L,R,W=D.left,D.col2,D.col
 -- the damage graph spans the top, and both columns start under it
 local top=D.sheet;local gh=Graph.overview(view,cv,run,L,top,D.width,m.you_reported);if gh then top=top+gh+10 end
 local y=top
 local info=wrapped(view,m.info);local h=card_h(#info);view:_card(cv,L,y,W,h,m.map,m.faction);view:_rows(cv,L,y+45,W,info)
 if view._tip then for i,r in ipairs(info)do if r.tip then view:_tip("base",L+25,y+45+(i-1)*26,W-50,26,r.tip)end end end;y=y+h+10
 if m.boons and #m.boons>0 then local boons=wrapped(view,m.boons);h=card_h(#boons);view:_card(cv,L,y,W,h,"Boons","By Wave");view:_rows(cv,L,y+45,W,boons);y=y+h+10 end
 if m.armour and #m.armour>0 then
  h=card_h(#m.armour)+24;view:_card(cv,L,y,W,h,"Armour Breakdown");cv:text("Useful damage only, without overkill.",L+36,y+42,W-60,20,14,C.muted,"left",D.font.medium)
  local top=m.armour[1][2]
  for i,a in ipairs(m.armour)do local ry=y+68+(i-1)*26
   cv:text(a[1],L+36,ry,200,26,16,C.label)
   cv:rect(L+385,ry+9,120,8,C.fill);cv:rect(L+385,ry+9,math.max(2,120*a[2]/top),8,i==1 and C.gold or C.hover)
   cv:text(pct(a[2],m.useful),L+W-313,ry,300,26,16,C.value,"right")
  end
  y=y+h+10
 end
 local with={};for _,p in ipairs(m.people)do if p.pickups>0 then with[#with+1]=p end end
 if #with>0 then
  h=86+#with*32;view:_card(cv,L,y,W,h,"Pickups")
  local hy=y+46;cv:text("Operative",L+35,hy,200,30,14,C.muted);cv:text("Pickups",L+W-313,hy,300,30,14,C.muted,"right");cv:rect(L+25,hy+29,W-50,1,C.frame,true)
  for i,p in ipairs(with)do local ry=hy+30+(i-1)*32;cv:text(p.name,L+35,ry,380,32,16,C.label);cv:text(tostring(p.pickups),L+W-313,ry,300,32,16,C.value,"right");cv:rect(L+25,ry+31,W-50,1,C.line,true)end
  y=y+h+10
 end
 local left_end=y
 y=top
 h=card_h(#m.people);view:_card(cv,R,y,W,h,"Operatives")
 for i,p in ipairs(m.people)do local ry=y+45+(i-1)*26;cv:text(p.name,R+36,ry,400,26,16,C.value)
  if not p.me and p.track then local tr=p.track;local lab=tr.on and "Tracked"or "Track";local tw=view:_w(lab,14)+16
   view:_ctl(cv,"base",R+W-26-tw,ry+3,tw,20,function()mod.io_friend_action(tr.id,tr.on and "untrack"or "track",tr.name);view:_refresh()end,{sel=tr.on});cv:text(lab,R+W-26-tw,ry+3,tw,20,14,tr.on and C.gold_hi or C.value,"center")end
 end
 y=y+h+10
 -- only a match that recorded it: a player the match kept no figures for, as a bot, is left out
 local lost,any={},false;for _,p in ipairs(m.people)do if p.kept then lost[#lost+1]={p.name,p.hp_lost and Overview.commas(math.floor(p.hp_lost+.5))or "Not Recorded"};any=any or p.hp_lost~=nil end end
 if any then h=card_h(#lost);view:_card(cv,R,y,W,h,"Health Lost","While Standing");view:_rows(cv,R,y+45,W,lost);y=y+h+10 end
 if m.team then
  local shares=#m.share;h=card_h(#m.team)+(shares>0 and 50+shares*20 or 0);view:_card(cv,R,y,W,h,"Team Damage");view:_rows(cv,R,y+45,W,m.team)
  if shares>0 then local sy=y+45+#m.team*26+8
   cv:text("Share Of Useful Team Damage",R+36,sy,300,20,14,C.muted,"left",D.font.medium)
   local bx,bw=R+36,W-72;local cx=bx
   for i,s in ipairs(m.share)do local w=bw*s.v/m.useful;cv:rect(cx,sy+24,math.max(1,w-2),14,s.me and C.gold or C.frame);cx=cx+w end
   for i,s in ipairs(m.share)do local ly=sy+44+(i-1)*20;cv:rect(bx,ly+5,10,10,s.me and C.gold or C.frame);cv:text(s.name,bx+18,ly,320,20,14,s.me and C.value or C.label);cv:text(fmt(s.v).." ("..pct(s.v,m.useful)..")",R+W-313,ly,300,20,14,C.value,"right")end
  end
  y=y+h+10
 end
 local hit={};for _,p in ipairs(m.people)do if (p.downs or 0)>0 or (p.deaths or 0)>0 then hit[#hit+1]=p end end
 if #hit>0 then
  h=86+#hit*32;view:_card(cv,R,y,W,h,"Deaths And Downs")
  local hy=y+46;cv:text("Operative",R+35,hy,200,30,14,C.muted);cv:text("Downs",R+W-200,hy,80,30,14,C.muted,"right")
  cv:text("Deaths",R+W-120,hy,94,30,14,C.muted,"right");cv:rect(R+25,hy+29,W-50,1,C.frame,true)
  for i,p in ipairs(hit)do local ry=hy+30+(i-1)*32;cv:text(p.name,R+35,ry,320,32,16,C.label);cv:text(tostring(p.downs or DASH),R+W-200,ry,80,32,16,C.value,"right");cv:text(tostring(p.deaths or DASH),R+W-120,ry,94,32,16,C.value,"right");cv:rect(R+25,ry+31,W-50,1,C.line,true)end
  y=y+h+10
 end
 -- below these each card goes, half width, under whichever column ends higher
 local ends={left_end,y}
 local function loose(c)if not c then return end;local s=ends[1]<=ends[2]and 1 or 2;c.draw(s==1 and L or R,ends[s],W);ends[s]=ends[s]+c.h+10 end
 loose(leave_abuse(view,cv,tracker,run))
 loose(revives_saves(view,cv,m))
 loose(clutches(view,cv,m,run))
 loose(left_mission(view,cv,tracker,run))
 loose(squad_proximity(view,cv,tracker,run))
 view:_sheet_end(cv)
end
local function damage(view,cv,popup,d,st,run)
 local graph
 local cur=d and d.cur
 if not cur or not cur.id or cur.you then
  local kind=d and d.kind
  local cat=kind and kind.value or "total"
  graph=Graph.damage(view,cv,run,st,cat,cat~="total"and kind.label or nil)
 end
 if not d or not d.cur then
  if not graph then view:_card(cv,D.left,D.sheet,D.width,92,"No Damage Breakdown");return end
  view:_sheet(cv,D.sheet);Data.layout(view,{graph,{wide=true,h=92,draw=function(x,y,w)view:_card(cv,x,y,w,92,"No Damage Breakdown")end}},D.sheet);view:_sheet_end(cv);return
 end
 st.damage_type=d.kind.value
 for _,o in ipairs(d.operatives)do o.current=d.cur.value end
 for _,o in ipairs(d.categories)do o.current=d.kind.value end
 Data.dropdown(view,cv,popup,"io_run_operative",D.left,D.sheet,270,"Operative:",d.cur.label,d.operatives,function(v)st.operative=v end)
 Data.dropdown(view,cv,popup,"io_run_damage_type",D.left+280,D.sheet,310,"Damage Type:",d.kind.label,d.categories,function(v)st.damage_type=v end)
 local sheet=D.sheet+46
 view:_sheet(cv,sheet)
 local sub=d.snap and "Weapon Hits Only"or nil
 local cards={}
 if d.missing then
  cards[1]={wide=true,h=92,draw=function(x,y,w)view:_card(cv,x,y,w,92,"No Damage Recorded For This Operative")end}
 else
  cards[1]=kv_card(view,cv,d.title,d.total,sub,1)
 end
 if d.types and #d.types>0 then cards[#cards+1]=kv_card(view,cv,"Damage By Type",d.types,sub,2)end
 if d.ops and #d.ops>0 then local n=#d.ops;local h=card_h(math.max(n,#d.total))
  cards[#cards+1]={col=2,h=h,draw=function(x,y,w)view:_card(cv,x,y,w,h,"By Operative",sub)
   for i,o in ipairs(d.ops)do local ry=y+45+(i-1)*26;local bx,bw=x+250,w-250-180
    view:_hit("base",x+15,ry,w-30,26,function()st.operative=o.value end,{bg=C.fill_h})
    cv:text(view:_fit(o.label,16,bx-x-40),x+25,ry,bx-x-35,26,16,C.label)
    cv:rect(bx,ry+9,bw,8,C.fill,true);if o.share then cv:rect(bx,ry+9,math.max(1,bw*o.share),8,o.you and C.gold or C.value,true)end
    cv:text(o.u and fmt(o.u)or DASH,x+w-170,ry,80,26,16,C.value,"right");cv:text(o.share and pct(o.share,1)or DASH,x+w-85,ry,60,26,16,C.muted,"right")
   end end}
 end
 if graph then table.insert(cards,1,graph)end
 if d.parts and #d.parts>0 then local n=#d.parts
  cards[#cards+1]={col=2,h=46+Data.table_h(n)+12,draw=function(x,y,w)view:_card(cv,x,y,w,46+Data.table_h(n)+12,"By Kind");Data.table(view,cv,x,y+46,w,{{"Kind"},{"Share",250},{"Damage",390},{"Overkill",w-35}},d.parts)end}
 end
 if d.ticks and #d.ticks>0 then local n=#d.ticks
  cards[#cards+1]={col=2,h=46+Data.table_h(n)+12,draw=function(x,y,w)view:_card(cv,x,y,w,46+Data.table_h(n)+12,"Damage Per Tick");Data.table(view,cv,x,y+46,w,{{"Kind"},{"Lowest",250},{"Average",390},{"Highest",w-35}},d.ticks)end}
 end
 if #d.armour>0 then local n=#d.armour;local h=46+Data.table_h(n)+(d.unsplit and 28 or 0)+12
  cards[#cards+1]={wide=true,h=h,draw=function(x,y,w)view:_card(cv,x,y,w,h,"By Armour",sub)
   local th=Data.table(view,cv,x,y+46,w,{{"Armour"},{"Useful Share",580},{"Damage",721},{"Useful",862},{"Overkill",1003},{"Overkill %",w-35}},d.armour)
   if d.unsplit then cv:text("Unknown is damage the game reported without an armour type, so useful damage and overkill cannot be split.",x+35,y+50+th,w-70,24,14,C.muted,"left",D.font.medium)end end}
 end
 Data.layout(view,cards,sheet);view:_sheet_end(cv)
end
local function friendly(view,cv,f)
 view:_sheet(cv,D.sheet)
 local cards={};for _,n in ipairs(f.notes)do cards[#cards+1]=lead(view,cv,n)end
 local quiet,loud={},0
 for _,p in ipairs(f.people)do
  if p.ff<=0 and #p.rows==0 and p.murders<=0 and p.suicides<=0 then quiet[#quiet+1]=p.name
  else loud=loud+1;local head={{l="Friendly Fire",v=Overview.commas(p.ff)}}
   if #p.rows==0 then if p.murders>0 then head[#head+1]={l="Murders",v=tostring(p.murders)}end;if p.suicides>0 then head[#head+1]={l="Suicides",v=tostring(p.suicides)}end end
   local fields,m,s={"Damage"},false,false;for _,r in ipairs(p.rows)do m=m or (r.Murders or 0)>0;s=s or (r.Suicides or 0)>0 end
   if m then fields[#fields+1]="Murders"end;if s then fields[#fields+1]="Suicides"end
   local cols={{"Who They Hit"}};for i,k in ipairs(fields)do cols[#cols+1]={k,D.col-35-(#fields-i)*100}end
   local rows={};for _,r in ipairs(p.rows)do local row={r.name};for i,k in ipairs(fields)do row[i+1]=Overview.commas(r[k]or 0)end;rows[#rows+1]=row end
   local h=card_h(#head)+(#rows>0 and Data.table_h(#rows)+6 or 0)
   cards[#cards+1]={h=h,draw=function(x,y,w)view:_card(cv,x,y,w,h,p.name);Data.kv(view,cv,x,y+45,w,head);if #rows>0 then Data.table(view,cv,x,y+45+#head*26+4,w,cols,rows)end end}
  end
 end
 if loud==0 then cards[#cards+1]={wide=true,h=92,draw=function(x,y,w)view:_card(cv,x,y,w,92,"No Friendly Fire")end}
 elseif #quiet>0 then cards[#cards+1]=lead(view,cv,"No friendly fire from "..table.concat(quiet,", ")..".")end
 Data.layout(view,cards,D.sheet);view:_sheet_end(cv)
end
local function deaths(view,cv,d)
 view:_sheet(cv,D.sheet)
 local cards={};for _,n in ipairs(d.notes)do cards[#cards+1]=lead(view,cv,n)end
 local function group(title,text,list,right,cols,fields)
  if #list==0 and not right then return end
  cards[#cards+1]={wide=true,h=40,gap=8,draw=function(x,y,w)Data.section(view,cv,x,y,w,title,text,right)end}
  for _,p in ipairs(list)do
   if cols then local rows={};for _,r in ipairs(p.rows)do local row={r.name};for i,k in ipairs(fields)do row[i+1]=tostring(r[k]or 0)end;rows[#rows+1]=row end
    local h=46+Data.table_h(#rows)+12;cards[#cards+1]={h=h,draw=function(x,y,w)view:_card(cv,x,y,w,h,p.name);Data.table(view,cv,x,y+46,w,cols,rows)end}
   else cards[#cards+1]=kv_card(view,cv,p.name,p.rows)end
  end
 end
 group("Deaths And Downs","What downed or killed each operative.",d.deaths,nil,{{"Enemy"},{"Downs",387},{"Deaths",D.col-35}},{"Downs","Deaths"})
 local plain_pick=false;for _,p in ipairs(d.pickups)do for _,r in ipairs(p.rows)do if r.Pickups then plain_pick=true end end end
 local pcols,pf={{"Picked Up"},{"From Down",387},{"From Hogtie",D.col-35}},{"Down Pickups","Hogtie Pickups"}
 if plain_pick then pcols={{"Picked Up"},{"From Down",287},{"From Hogtie",420},{"Pickups",D.col-35}};pf={"Down Pickups","Hogtie Pickups","Pickups"}end
 group("Pickups","Who picked up whom.",d.pickups,d.total and d.total~="0"and {"Team Pickups",d.total}or nil,pcols,pf)
 group("Unknown Deaths And Pickups","Downs and deaths with no known cause, and pickups with no known teammate.",d.unknown)
 local none=d.unsaved and "Not Recorded"or d.no_pickups and "No Downs Or Deaths"or "No Deaths Or Pickups"
 if #cards==0 then cards[1]={wide=true,h=92,draw=function(x,y,w)view:_card(cv,x,y,w,92,none)end}end
 Data.layout(view,cards,D.sheet);view:_sheet_end(cv)
end
local function attacks(view,cv,popup,a,st)
 if not a or not a.cur then view:_card(cv,D.left,D.sheet,D.width,92,"No Attack Records");return end
 local opts={};for _,o in ipairs(a.opts)do opts[#opts+1]={value=o.value,current=a.cur.value,label=o.label}end
 Data.dropdown(view,cv,popup,"io_run_atk",1010,D.row2,280,"Operative:",a.cur.label,opts,function(v)st.atk=v end)
 view:_sheet(cv,D.sheet)
 local cards={kv_card(view,cv,"Kills By Type",a.kills)}
 for _,b in ipairs(a.best)do cards[#cards+1]=kv_card(view,cv,b.title,b.rows)end
 Data.layout(view,cards,D.sheet);view:_sheet_end(cv)
end
-- End Screen: the match's End Screen card as it was, scaled from its 1800 wide frame to the page; a click on a plate shows that operative's card
local Saved
local function endscreen(view,cv,run,tracker,st)
 local ok,err=pcall(function()
  Saved=Saved or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/endscreen_saved")
  local M=Saved.model(tracker,run)
  if M.left_alone then return "left"end
  -- a card with no plate has no operative to draw, so the match has no End Screen
  if not M.squad[1]then return "none"end
  -- drawn again each frame until Boss Damage's average is in
  if not Saved.boss_step(M)then view.redraw_at=math.min(view.redraw_at or math.huge,view.now or 0)end
  local k=D.width/1800;local ox,oy=D.left-60*k,D.sheet-24*k
  local lay,ground=Saved.layout(M,st.es,function(t,size,font)return view:_w(t,size*k,font)/k end);Saved.icons_redraw(view)
  local list={};for _,o in ipairs(ground)do list[#list+1]=o end;for _,o in ipairs(lay.ops)do list[#list+1]=o end
  for i,o in ipairs(list)do o.n=i end;table.sort(list,function(a,b)if (a.l or 0)~=(b.l or 0)then return (a.l or 0)<(b.l or 0)end;return a.n<b.n end)
  for _,o in ipairs(list)do
   if o.t=="r"then cv:rect(ox+o.x*k,oy+o.y*k,o.w*k,o.h*k,o.c)
   elseif o.t=="t"then cv:text(o.s,ox+o.x*k,oy+o.y*k,o.w*k,o.h*k,o.size*k,o.c,o.align,o.font)
   elseif o.t=="o"then cv:circle(ox+o.x*k,oy+o.y*k,o.r*k,o.c)
   elseif o.t=="i"then cv:texture(o.mat,ox+o.x*k,oy+o.y*k,o.w*k,o.h*k,o.c)
   elseif o.t=="q"then local a=o.w*k;local cx,cy=ox+(o.x+o.w/2)*k,oy+(o.y+o.h/2)*k;local d=a*.3536;cv:line(cx-d,cy-d,cx+d,cy+d,a,o.c)end
  end
  for _,h in ipairs(lay.hot)do if h.id=="plate"then local i=h.i;view:_hit("base",ox+h.x*k,oy+h.y*k,h.w*k,h.h*k,function()st.es=i end)
   elseif h.id=="avgswitch"then view:_hit("base",ox+h.x*k,oy+h.y*k,h.w*k,h.h*k,function()mod:set("endscreen_squad_average",mod:get("endscreen_squad_average")~=true)end)end end
 end)
 if ok and err=="left"then view:_card(cv,D.left,D.sheet,D.width,92,"No End Screen For Matches You Left")
 elseif not ok or err=="none"then view:_card(cv,D.left,D.sheet,D.width,92,"No End Screen For This Match")end
 if not ok and D.once(view,"endscreen|"..tostring(err))then mod:error("I/O mission End Screen: %s",tostring(err))end
end
-- whether the End Screen has a card to draw: a match you left, or one with no plate, has only the card saying why
local function drawable(tracker,run)
 local ok,yes=pcall(function()Saved=Saved or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/endscreen_saved");local M=Saved.model(tracker,run);return not M.left_alone and M.squad[1]~=nil end)
 return ok and yes
end
-- Delete Match, as Match History deletes, with a backup first; drawn before the match is read, so a match whose file is gone can still go
local function delete_button(view,cv,key,solo)
 if not mod.io_delete_matches then return end
 -- greyed while a Power DI import runs, as a delete would change the history it is adding to
 local held=mod.io_powerdi_busy and mod.io_powerdi_busy()or false
 -- drawn again while greyed, so the buttons come back the moment the import ends
 if held then view.redraw_at=math.min(view.redraw_at or math.huge,(view.now or 0)+.5)end
 view:_ctl(cv,"base",D.right-150,D.top,150,34,not held and function()
  local title,said,button=view:_delete_said(1,solo and 1 or 0)
  Leave.confirm(title,said,button,function()
    local function answer(ok,reason)
    if not ok then mod:echo("%s",reason or "The match could not be deleted.");return end
    if view._gone then return end
    -- the answer can come once the player has gone on to another page, which stays
    if view.page~="last"and not (view.page=="run"and view.io_params and view.io_params.run==key)then view:_forget_runs({[key]=true},true);return view:_refresh()end
    -- Last Mission now shows another mission, so it stays behind Match History as the rail leaves it
    if view.page=="last"then local was=view:_snap();view:_forget_runs({[key]=true},true);view:_go("history");view:_came_from(was)
    else view:_forget_runs({[key]=true},"history");view.page="history"end
    -- the click that opened the mission from Match History left a step to the very place this lands on
    local st=view.io_steps;if st and st[#st]and st[#st].page=="history"then st[#st]=nil end;view:_refresh()
    end
    local ok,reason=mod.io_delete_matches({key},answer);if ok~=nil then answer(ok,reason)end
   end)
 end or nil,{dis=held,hv={bg=C.fill_h,edge=C.bad}})
 cv:text("Delete Match",D.right-150,D.top,150,34,16,held and C.muted or C.bad,"center")
end
return function(view,cv,popup)
 local tracker=view:_tracker();local model=view.model
 local last=view.page=="last";local id;if last then id=model and model.last and model.last.id else id=view.io_params and view.io_params.run end
 -- a SoloPlay match listed under Private is read from SoloPlay's history, and deleted from it by its key
 local key,solo=id,nil;tracker,id,solo=Overview.owner(tracker,id)
 local run,index
 if tracker and id then run,index=find(tracker,id)end
 if not run then local pt,pid=Overview.owner(view:_tracker(),key);local h=pt and pt.data and pt.data.run_history or {};local gone=pid~=nil and #h>0 and not Overview.run_by_id(pt,pid)
  view:_card(cv,D.left,D.row2,D.width,92,gone and "This Match Is No Longer In Match History" or "No Missions Recorded Yet");return end
 delete_button(view,cv,key,solo)
 local okm,m,avail=pcall(function()return shape(tracker,run),available(run)end)
 if not okm then view:_card(cv,D.left,D.row2,D.width,92,"This Match File Could Not Be Read");if D.once(view,view.page.."|"..tostring(m))then mod:error("I/O %s: %s",view.page,tostring(m))end;return end
 local st=view.io_run_sel;if not st or st.id~=key then st={id=key};view.io_run_sel=st end
 -- a match opens on its first tab, Debrief where it has an End Screen to draw, else Overview; the Debrief tab stays to say why it has none
 if not (view.io_tab and avail[view.io_tab])then view.io_tab=nil;for _,t in ipairs(TABS)do if avail[t[1]]then view.io_tab=t[1];break end end;view.io_tab=view.io_tab or "overview"
  if view.io_tab=="endscreen"and not drawable(tracker,run)then view.io_tab="overview"end end
 local label="Overview";for _,t in ipairs(TABS)do if t[1]==view.io_tab then label=t[2]end end
 local function reset()if view.scroll then view.scroll[view.page]=0 end end
 local first=last and {"Last Mission",function()view.io_tab=nil;reset()end}or {"Match History",function()view:_go("history")end}
 view.io_crumbs={first,{m.map,function()view.io_tab=nil;reset()end},{label}}
 local x=100;for _,s in ipairs(m.scope)do local lw=view:_w(s[1],16);cv:text(s[1],x,D.top,lw+4,34,16,C.label);local vw=view:_w(s[2],16);cv:text(s[2],x+lw+8,D.top,vw+6,34,16,C.value);x=x+lw+vw+40 end
 -- a Havoc 40 win merged from a rejoin has no clock of its own; its time can be typed in here
 if mod.io_manual_time_allowed and mod.io_manual_time_allowed(run)then
  local label=run.completion_time and run.completion_time.source=="manual"and "Change Mission Time"or "Set Mission Time";local bx=D.right-150-16-190
  view:_ctl(cv,"base",bx,D.top,190,34,function()mod.io_offer_manual_time(run.id,function()view:_refresh()end)end,{hv={bg=C.fill_h}})
  cv:text(label,bx,D.top,190,34,16,C.value,"center")
 end
 local tx=100;for _,t in ipairs(TABS)do if avail[t[1]]then local w=view:_w(t[2],16)+30;local sel=view.io_tab==t[1]
  view:_ctl(cv,"base",tx,D.row2,w,34,function()if view.io_tab~=t[1]then view.io_tab=t[1];reset()end end,{sel=sel,tab=true});cv:text(t[2],tx,D.row2,w,34,16,sel and C.gold_hi or C.value,"center");tx=tx+w+8 end end
 local tab=view.io_tab
 if tab=="overview"then return overview(view,cv,tracker,m,run)end
 if tab=="build"then return Build(view,cv,popup,run,tracker,st)end
 if tab=="endscreen"then return endscreen(view,cv,run,tracker,st)end
 local okT,data
 if tab=="damage"then okT,data=pcall(damage_shape,tracker,run,st.operative,st.damage_type)
 elseif tab=="ff"then okT,data=pcall(ff_shape,tracker,index)
 elseif tab=="deaths"then okT,data=pcall(deaths_shape,tracker,index)
 else okT,data=pcall(attack_shape,tracker,run,st.atk)end
 if not okT then view:_card(cv,D.left,D.sheet,D.width,92,"No Data Recorded");if D.once(view,tab.."|"..tostring(data))then mod:error("I/O mission %s: %s",tab,tostring(data))end;return end
 if tab=="damage"then damage(view,cv,popup,data,st,run)elseif tab=="ff"then friendly(view,cv,data)elseif tab=="deaths"then deaths(view,cv,data)else attacks(view,cv,popup,data,st)end
end
