-- Rebuildable Steam-account summaries. Match History remains the event source.
local F={}
local I=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/player_identity")
local Private=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/private_games")
local Counting=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/match_counting")
local Tally=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/ally_tally")
local Patch
function F.display_name(id,fallback)
 local sid=I.steam_id(id);if sid and Friends and Friends.name then local name=Friends.name(sid);if type(name)=="string"and name~=""then return name end end
 return fallback or "Steam Name Unavailable"
end
function F.scope(mod)return mod and mod.get and mod:get("friend_stats_scope")or "friends"end
function F.is_friend(id,p)
 local sid=p.steam_id and tostring(p.steam_id)or I.steam_id(id);if sid and Friends and Friends.relationship then return Friends.relationship(sid)==Friends.FRIEND end
 return p.friend_name~=nil or p.friend==true
end
function F.people(data)
 local out={};I.learn(data)
 for _,run in ipairs(data.run_history or {})do
  for _,p in pairs(run.context and run.context.operative_roster or {})do if I.key(p)and not p.personal then local id=I.key(p);out[id]={id=id,name=p.steam_name or p.friend_name or p.name or "Steam Name Unavailable",friend=F.is_friend(id,p)}end end
  for _,p in pairs(run.operative_clutches or {})do if I.key(p)and not p.personal then local id=I.key(p);local row=out[id]or {id=id,name=p.steam_name or p.name or "Steam Name Unavailable",friend=false};row.name=p.steam_name or row.name;out[id]=row end end
 end
 for id,p in pairs(out)do p.name=I.lookup(data.friend_tracking and data.friend_tracking.aliases or {},id)or F.display_name(id,p.name)end
 return out
end
function F.enabled(data,id,p,scope)
 local policy=data.friend_tracking or {}
 return p.friend or scope~="off"and I.lookup(policy.tracked or {},id)~=nil
end
function F.refresh(tracker,cache,scope)
 local people=F.people(tracker.data);cache=cache or {};local changed=false
 for id,p in pairs(people)do if F.enabled(tracker.data,id,p,scope)then
  local file=cache[id];if file and (file.source_version~=5 or file.policy_revision~=(tracker.data.history_policy_revision or 0))then file=nil;changed=true end;file=file or {source_version=5,name=p.name,patches={},matches={},policy_revision=tracker.data.history_policy_revision or 0};cache[id]=file
  if file.name~=p.name then file.name=p.name;changed=true end
  for _,run in ipairs(tracker.data.run_history or {})do local c=run.context
   if Counting.counted(run)and not file.matches[tostring(run.id)]then
    local roster,candidate={},nil
    for key,row in pairs(c.operative_roster or {})do if I.matches(row,id) then roster[key]=true;candidate=row end end
    for _,row in pairs(run.operative_clutches or {})do if I.matches(row,id) then candidate=row;if row.character_id then roster[row.character_id]=true end end end
    for _,row in pairs(I.team_accounts(tracker.data,c))do if I.matches(row,id)then candidate=candidate or row end end
    if candidate then
     local mode=Private.mode(c);file.patches[c.patch]=file.patches[c.patch]or {};local tally=file.patches[c.patch][mode]or {};file.patches[c.patch][mode]=tally
     -- credited under the friend's own key, the one the Friends page reads
     local summary=Tally(tally,id,candidate,run.victory);summary.enemies=summary.enemies or {};summary.matches=summary.matches or {};summary.matches[#summary.matches+1]=run.id
     for _,event in ipairs(run.lethality_events or {})do if roster[event.victim]then
      for _,source in ipairs(event.sources or {})do if source.group~="environment"and source.group~="unknown"and source.enemy then
       local e=summary.enemies[source.enemy]or {label=source.label,count=0};summary.enemies[source.enemy]=e;e.count=e.count+1
       if event.outcome=="down"or event.outcome=="down_to_death"or event.outcome=="direct_death"then
        e.downs=e.downs or 0;e.deaths=e.deaths or 0
        if event.outcome=="down"then e.downs=e.downs+1 else e.deaths=e.deaths+1 end
       end;break
      end end
     end end
     file.matches[tostring(run.id)]={patch=c.patch,mode=mode};changed=true
    end
   end
  end
 end end
 return cache,people,changed
end
local BESTS={{"clutch_episodes","clutch_record_class"},{"full_clutch_episodes","full_clutch_record_class"},{"semi_clutch_episodes","semi_clutch_record_class"},{"failed_clutches_game","failed_clutch_record_class"}}
-- every patch's summary of one player added up: counts summed, each best the highest, kept with the oldest patch that reached it
local function every_patch(f,id,mode)
 local ps={};for p in pairs(f and f.patches or {})do ps[#ps+1]=p end;Patch=Patch or get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/game_patch");table.sort(ps,Patch.older);local out
 for _,p in ipairs(ps)do local t=f.patches[p][mode];local r=t and t.allies and t.allies[id]
  if r then out=out or {name=r.name,games=0,wins=0,classes={},clutch_wins=0,clutch_episodes=0,failed_clutches_game=0,enemies={}};out.name=r.name or out.name;out.personal=out.personal or r.personal
   for _,k in ipairs({"games","wins","clutch_wins","full_clutch_wins","semi_clutch_wins"})do if r[k]then out[k]=(out[k]or 0)+r[k]end end
   for cid,c in pairs(r.classes or {})do local o=out.classes[cid]or {games=0,wins=0};out.classes[cid]=o;o.games=o.games+(c.games or 0);o.wins=o.wins+(c.wins or 0);if c.clutch_wins then o.clutch_wins=(o.clutch_wins or 0)+c.clutch_wins end end
   for _,b in ipairs(BESTS)do if (r[b[1]]or 0)>(out[b[1]]or 0)then out[b[1]]=r[b[1]];out[b[2]]=r[b[2]];out[b[1].."_patch"]=p end end
   for eid,e in pairs(r.enemies or {})do local o=out.enemies[eid]or {label=e.label,count=0};out.enemies[eid]=o;o.count=o.count+(e.count or 0)
    for _,k in ipairs({"downs","deaths"})do if e[k]then o[k]=(o[k]or 0)+e[k]end end end
  end
 end
 return out
end
-- no patch is All Patches
function F.rows(tracker,cache,patch,mode,scope)
 local rows={};local people=F.people(tracker.data)
 for id,p in pairs(people)do if F.enabled(tracker.data,id,p,scope)then local f=cache[id];local row
  if patch==nil then row=every_patch(f,id,mode)else local t=f and f.patches[patch]and f.patches[patch][mode];row=t and t.allies and t.allies[id]end
  if row then rows[#rows+1]={id=id,name=p.name,stats=row,patch=patch,mode=mode}end end end
 table.sort(rows,function(a,b)return a.name<b.name end);return rows
end
return F
