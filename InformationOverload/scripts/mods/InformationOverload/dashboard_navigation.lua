local MissionRecords=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/records")
local Imported=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/imported_records")
local Private=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/private_games")
local Patch=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/game_patch")
local Counting=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/match_counting")
local N={}
N.counted=Counting.counted
-- a saved map read without making any of it, as the tracker's accessors would: nil where any key along the way is missing
function N.read(data,name,...)local t=data and data[name];for i=1,select("#",...)do if type(t)~="table"then return nil end;t=t[(select(i,...))]end;return t end
function N.show_leave_abuse()
 local mod=type(get_mod)=="function"and get_mod("information_overload")
 return not mod or not mod.get or mod:get("show_leave_abuse")~=false
end
function N.modes()return {"havoc","non-havoc","expedition","mortis","private"}end
N.classes={"veteran","zealot","psyker","ogryn","adamant","broker","cryptic","dauntless"}
N.armours={"unarmored","armored","berserker","super_armor","resistant","disgustingly_resilient","unknown"}
-- every patch with figures saved, oldest first, so a best tied across patches goes to the one it was set in;
-- the unknown patch is no patch to pick, so it is left out unless include_unknown is set: its matches show under All Patches only
function N.patches(tracker,opts)
    local d,seen,list=tracker.data,{},{}
    if not (opts and opts.include_unknown) then seen[Patch.UNKNOWN]=true end
    local function add(p) if p~=nil and not seen[p] then seen[p]=true;list[#list+1]=p end end
    for _,run in ipairs(d.run_history or {}) do add(run.context and run.context.patch) end
    for _,row in pairs(d.rows or {}) do add(row.context and row.context.patch) end
    for _,map in ipairs({"class_overview","class_boss_tallies","class_events","blo_global","blo_weapons"}) do for p in pairs(d[map] or {}) do add(p) end end
    table.sort(list,Patch.older);return list
end
function N.summary(tracker,filters,armour)
    local result={best={},sources={},record_runs={}}
    for _,row in pairs(tracker.data.rows or {}) do
        local c=row.context;local matches=true
        for k,v in pairs(filters or {}) do if v and (k=="mode"and Private.mode(c)or c[k])~=v then matches=false end end
        if matches and ((filters.category or filters.weapon) and not row.aggregate or not filters.category and not filters.weapon and row.aggregate) then
            local bucket=armour and row.armour_best and row.armour_best[armour]
            local values=armour and (bucket and bucket.best or {}) or row.best
            local sources=armour and (bucket and bucket.sources or {}) or row.best_weapons or {}
            for k,v in pairs(values) do if v>(result.best[k] or -1) then
                result.best[k]=v;result.sources[k]=sources[k] or c
                result.record_runs[k]=not armour and row.best_runs and row.best_runs[k]
            end end
        end
    end
    return result
end
-- Most Damage In A Mission is useful damage, overkill left out, read from what a saved match keeps resident: summary navigation must never materialise a match's file-backed details.
local function useful(run)return (MissionRecords.run_useful(run))end
-- a match imported from Power DI counts in games and wins, and holds a record only while Imported Matches Count For Records is on
local function ranked(run)return Imported.ranked(run)end
function N.damage_share(tracker,id)
 for _,run in ipairs(tracker.data.run_history or {})do if run.id==id then
  local own,team=MissionRecords.run_useful(run)
  if own and team and team>0 then return own/team*100 end
  return
 end end
end
-- the patch a stats group copied its figures from when it was made, if it did, and that carry: its counts hold that patch's too
function N.copied_from(tracker,patch,cat,class)
 for _,e in ipairs(tracker.data.history_patch_carries or {})do local p=e.policy or {}
  if e.new==patch and (p.categories or {})[cat]~=false and not (class and (p.classes or {})[class])then return e.old,e end end
end
-- each patch a stats group was copied through, nearest first, as {old, carry}
function N.carry_chain(tracker,patch,cat,class)
 local list,seen,p={},{[patch]=true},patch
 while true do local old,e=N.copied_from(tracker,p,cat,class)
  if old==nil or seen[old]then return list end
  seen[old]=true;list[#list+1]={old,e};p=old
 end
end
-- every patch with figures saved, the unknown one too, oldest first, so a best tied across patches goes to the one it was set in
function N.patch_list(tracker)return N.patches(tracker,{include_unknown=true})end
-- the one All Patches summer: counts kept per patch, added up over every patch, less what each copied from its old patch when it was made
function N.sum_patches(tracker,cat,class,read)
 local out={}
 for _,p in ipairs(N.patch_list(tracker))do local own,old=read(p)or {},N.copied_from(tracker,p,cat,class);old=old and read(old)or {}
  for k,n in pairs(own)do if type(n)=="number"then out[k]=(out[k]or 0)+math.max(0,n-(tonumber(old[k])or 0))end end end
 return out
end
local COUNTS={"games","wins","clutch_wins","full_clutch_wins","semi_clutch_wins"}
-- the bests a saved overview holds beside its counts, damage left to the matches
local BESTS={"kills","clutch_episodes","failed_clutches_game","full_clutch_episodes","semi_clutch_episodes"}
-- one class's counted matches on one patch, or on every patch: counts added up, each best the highest with the match behind it in runs,
-- and each patch's own counts
local function scan(tracker,patch,mode,class)
 local r={games=0,wins=0,kills=0,damage=0,clutch_wins=0,clutch_episodes=0,failed_clutches_game=0,full_clutch_wins=0,semi_clutch_wins=0,full_clutch_episodes=0,semi_clutch_episodes=0,categories={},runs={}}
 local own={}
 local function best(t,k,n,run)if (n or 0)>(t[k]or 0)then t[k]=n;r.runs[k]=run end end
 for _,run in ipairs(tracker.data.run_history or {})do local c=run.context
  if N.counted(run)and (patch==nil or c.patch==patch)and Private.mode(c)==mode and c.class==class then
   local k=run.victory and run.clutches and run.clutches.seen and run.clutches;local top=ranked(run)
   local o=own[c.patch]or {games=0,wins=0,clutch_wins=0,full_clutch_wins=0,semi_clutch_wins=0};own[c.patch]=o
   for _,t in ipairs({r,o})do t.games=t.games+1;if run.victory then t.wins=t.wins+1 end;if k then t.clutch_wins=t.clutch_wins+1 end end
   for _,kind in ipairs({"full","semi"})do local n=k and k[kind.."_episodes"]or 0
    if n>0 then for _,t in ipairs({r,o})do t[kind.."_clutch_wins"]=t[kind.."_clutch_wins"]+1 end;if top then best(r,kind.."_clutch_episodes",n,run)end end end
   if top then best(r,"kills",run.kills,run);best(r,"damage",(useful(run)),run)
    for kind,n in pairs(run.kill_categories or {})do best(r.categories,kind,n,run)end
    if k then best(r,"clutch_episodes",k.episodes,run)end
    if not run.victory then best(r,"failed_clutches_game",run.clutches and (run.clutches.failed_stands or math.max(0,(run.clutches.attempts or 0)-(run.clutches.episodes or 0))),run)end
   end
  end
 end
 return r,own
end
-- one class's figures on a patch, or with patch nil on every patch
function N.class_missions(tracker,patch,mode,class)
 local groups=tracker.data.class_overview
 if patch==nil then
  -- every counted match, and the part of each patch's saved overview its matches do not hold, as an overview older than the history
  -- keeps; an overview copied from an older patch holds only that patch's, counted there. a saved best higher than the matches'
  -- has no match to link, so patches names the patch it was set in
  local r,own=scan(tracker,nil,mode,class);r.patches={}
  local function lift(t,k,n,p)n=tonumber(n)or 0;if n>(t[k]or 0)then t[k]=n;r.runs[k]=nil;r.patches[k]=p end end
  local list={};for p in pairs(groups or {})do list[#list+1]=p end;table.sort(list,Patch.older)
  for _,p in ipairs(list)do local modes=groups[p];local s=type(modes)=="table"and modes[mode]and modes[mode][class]
   if type(s)=="table"and not N.copied_from(tracker,p,"class",class)then local o=own[p]or {}
    for _,k in ipairs(COUNTS)do r[k]=r[k]+math.max(0,(tonumber(s[k])or 0)-(o[k]or 0))end
    for _,k in ipairs(BESTS)do lift(r,k,s[k],p)end
    if type(s.categories)=="table"then for id,n in pairs(s.categories)do lift(r.categories,id,n,p)end end
   end
  end
  return r
 end
 local saved=groups and groups[patch]and groups[patch][mode]and groups[patch][mode][class]
 if not saved then return (scan(tracker,patch,mode,class))end
 -- the best damage comes from the matches alone, and so do the counts of a stats group made from
 -- another, which starts from a copy of that group's overview, while its damage best starts from the matches of the patch it copied
 local copy={};for key,value in pairs(saved)do copy[key]=value end
 local m=scan(tracker,patch,mode,class);copy.damage=m.damage
 if N.copied_from(tracker,patch,"class",class)then for _,k in ipairs(COUNTS)do copy[k]=m[k]end
  for _,link in ipairs(N.carry_chain(tracker,patch,"class",class))do local old,e=link[1],link[2]
   if ((e.policy or {}).categories or {}).damage==false then break end
   copy.damage=math.max(copy.damage,scan(tracker,old,mode,class).damage)
   if not N.read(tracker.data,"class_overview",old,mode,class)then break end
  end
 end
 return copy
end
-- every class the scope's matches and saved overviews name: the game's own, then any other, as the unknown class of an import whose save names none
local function classes_in(tracker,patch,mode)
 local list,seen={},{};for _,class in ipairs(N.classes)do list[#list+1]=class;seen[class]=true end
 local more={}
 local function add(class)if type(class)=="string"and not seen[class]then seen[class]=true;more[#more+1]=class end end
 for _,run in ipairs(tracker.data.run_history or {})do local c=run.context;if type(c)=="table"and (patch==nil or c.patch==patch)then add(c.class)end end
 for p,modes in pairs(tracker.data.class_overview or {})do if (patch==nil or p==patch)and type(modes)=="table"and type(modes[mode])=="table"then for class in pairs(modes[mode])do add(class)end end end
 table.sort(more);for _,class in ipairs(more)do list[#list+1]=class end
 return list
end
function N.overall_missions(tracker,patch,mode)
 local result={games=0,wins=0,kills=0,damage=0,clutch_wins=0,clutch_episodes=0,failed_clutches_game=0,categories={}}
 for _,class in ipairs(classes_in(tracker,patch,mode))do local row=N.class_missions(tracker,patch,mode,class)
  result.games=result.games+row.games;result.wins=result.wins+row.wins
  for _,key in ipairs({"kills","damage","clutch_episodes","failed_clutches_game","full_clutch_episodes","semi_clutch_episodes"})do result[key]=math.max(result[key]or 0,row[key]or 0)end
  for _,key in ipairs({"clutch_wins","full_clutch_wins","semi_clutch_wins"})do result[key]=(result[key]or 0)+(row[key]or 0)end
  for id,n in pairs(row.categories or {})do result.categories[id]=math.max(result.categories[id]or 0,n)end
 end
 return result
end
local function sources_in(tracker,patch,mode,stats,class)
 local sources={};local wins,best=0,0
 for _,run in ipairs(tracker.data.run_history or {})do local c=run.context
  if N.counted(run)and (not patch or c.patch==patch)and Private.mode(c)==mode and (not class or c.class==class)then
   if run.victory then wins=wins+1 else wins=0 end
   if wins>best then best=wins;sources.win=run.id end
   if ranked(run)and run.kills==stats.kills and stats.kills>0 then sources.kills=run.id end
   local d=ranked(run)and useful(run)
   if d==stats.damage and stats.damage>0 then sources.damage=run.id end
   for id,n in pairs(ranked(run)and run.kill_categories or {})do if n>0 and n==stats.categories[id]then sources[id]=run.id end end
  end
 end
 return sources,best
end
function N.mission_sources(tracker,patch,mode,stats,class)
 local sources,best=sources_in(tracker,patch,mode,stats,class)
 -- a best a stats group copied from an older patch was set in that patch's matches
 if patch then for _,link in ipairs(N.carry_chain(tracker,patch,"class",class))do
  for k,id in pairs((sources_in(tracker,link[1],mode,stats,class)))do if k~="win"and sources[k]==nil then sources[k]=id end end
 end end
 sources.win_value=best;return sources
end
-- a match's Support rows, one a player as collector_support.lua keeps them, when someone else played it with you
function N.shared_support(run)
 local c,s=type(run)=="table"and run.context,type(run)=="table"and run.support
 if type(s)~="table"or type(c)~="table"then return nil end
 local n=0;for _,r in pairs(s)do if type(r)=="table"then n=n+1 end end
 return n>1 and s or nil
end
-- carried takes in the bests a patch copied from its old one when it was made, set in that patch's matches
function N.incident_outcome_summary(tracker,patch,mode,outcome,asked,carried)
 local from=patch and {[patch]=true};if from and carried then for _,link in ipairs(N.carry_chain(tracker,patch,"non_damage"))do from[link[1]]=true end end
 local result={best={},sources={},record_runs={}}
 local credits;local function credit(id,name)credits=credits or tracker.record_credits(tracker.data.rows);local c=credits[id];c=c and c[name]
  if asked then asked[#asked+1]={id,name,type(c)=="table"and c.class,type(c)=="table"and c.friend_name,c~=nil}end;return c end
 local order=tracker.reach_order
 local function record(id,value,run,source)
  if type(value)=="number"and value>(result.best[id]or 0)then result.best[id]=value;result.sources[id]=source or {class=run.context.class};result.record_runs[id]=run.id end
 end
 for _,run in ipairs(tracker.data.run_history or {})do local c=run.context
  if N.counted(run)and (not from or from[c.patch])and (not mode or Private.mode(c)==mode)and ranked(run)and (not outcome or run.victory==(outcome=="win"))then
   local stats=tracker.incident_counts and tracker.incident_counts(run)or run.incidents or {}
   for _,field in ipairs({"downs","pounces","nets","mutant_charges","deaths","pickups","friendly_fire","lethal_kicks","murders","suicides"})do
    local own=field=="mutant_charges"and "mutant_charges_mission"or "personal_"..field.."_mission"
    record(own,stats.personal and stats.personal[field],run)
    record("team_"..field.."_mission",stats.team and stats.team[field],run)
    local name,who="teammate_"..field.."_mission",c.operative_identities
    for _,id in ipairs(order(stats.members,field,credit,who,run.id,name))do local p,identity=stats.members[id],who and who[id];record(name,p.counts and p.counts[field],run,{class=p.class,friend_name=identity and identity.friend_name})end
   end
   -- revives and saves, from the match's Support rows: yours, the best teammate's and the team's
   local sup=N.shared_support(run)
   if sup then local me,who,roster=tostring(c.character),c.operative_identities,c.operative_roster
    for _,field in ipairs({"revives","saves"})do local name,team,mates="teammate_"..field.."_mission",0,{}
     for id,r in pairs(sup)do local n=type(r)=="table"and tonumber(r[field])or 0;team=team+n;if tostring(id)~=me then mates[id]={[field]=n}end end
     record("personal_"..field.."_mission",sup[me]and tonumber(sup[me][field]),run)
     record("team_"..field.."_mission",team,run)
     for _,id in ipairs(order(mates,field,credit,who,run.id,name))do local i=who and who[id]or roster and roster[id]or {};record(name,mates[id][field],run,{class=i.class,friend_name=i.friend_name})end
    end
   end
   record("players_left_mission",run.players_left,run)
   for _,kind in ipairs({"total","real","weakened"})do local name="teammate_boss_"..kind.."_mission"
    for _,id in ipairs(order(run.boss_operatives,kind,credit,nil,run.id,name))do local p=run.boss_operatives[id];if not p.personal then record(name,p[kind],run,{class=p.class,friend_name=p.friend_name})end end
   end
   local team,own,weak,own_weak,rituals=0,0,0,0,0
   for id,e in pairs(run.boss_kills or {})do if id=="hexbound_ritual"then rituals=rituals+(e.count or 0)else team=team+(e.count or 0);own=own+(e.personal or 0);weak=weak+(e.weakened or 0);own_weak=own_weak+(e.personal_weakened or 0)end end
   for id,n in pairs({team_boss_total_mission=team,team_boss_real_mission=team-weak,team_boss_weakened_mission=weak,personal_boss_total_mission=own,personal_boss_real_mission=own-own_weak,personal_boss_weakened_mission=own_weak,team_ritual_stops_mission=rituals})do record(id,n,run)end
  end
 end
 return result
end
-- The same summary for a page that draws it again on every redraw: kept by the saved data until a match is saved, the counting rules, a friend's
-- name or either switch that moves a match between modes changes. One built on a saved teammate record's name (asked) is kept only while the
-- rows still name the same operatives, as a mission under way can retake a record. What it returns is shared: read it, never write to it.
local KEPT=setmetatable({},{__mode="k"})
function N.kept_incident_summary(tracker,patch,mode,outcome,carried)
 local d=tracker.data;local h=d.run_history or {};local last=h[#h]
 local stamp=table.concat({tostring(d.run_sequence),tostring(d.history_policy_revision),tostring(d.friend_tracking_revision),#(d.history_patch_carries or {}),#h,tostring(last and last.id),tostring(Private.on()),tostring(Imported.on())},":")
 local per=KEPT[d];if not per or per.stamp~=stamp or per.rows~=d.rows or per.history~=d.run_history then per={stamp=stamp,rows=d.rows,history=d.run_history,by={}};KEPT[d]=per end
 local key=tostring(patch)..":"..tostring(mode)..":"..tostring(outcome)..":"..tostring(carried==true);local e=per.by[key]
 if e and #e.asked>0 then local credits=tracker.record_credits(d.rows)
  for _,a in ipairs(e.asked)do local c=credits[a[1]];c=c and c[a[2]]
   if (c~=nil)~=a[5]or (type(c)=="table"and c.class)~=a[3]or (type(c)=="table"and c.friend_name)~=a[4]then e=nil;break end end
 end
 if not e then e={asked={}};e.result=N.incident_outcome_summary(tracker,patch,mode,outcome,e.asked,carried);per.by[key]=e end
 return e.result
end
return N
