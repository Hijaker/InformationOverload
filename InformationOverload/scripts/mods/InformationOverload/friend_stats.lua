-- Rebuildable Steam-account summaries. Match History remains the event source.
local F={}
local I=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/player_identity")
local Private=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/private_games")
local Counting=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/match_counting")
local Tally=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/ally_tally")
local Name=get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/display_name")
local Patch
function F.display_name(id,fallback)
 local sid=I.steam_id(id);if sid and Friends and Friends.name then local name=Name.shown(Friends.name(sid));if type(name)=="string"then return name end end
 return Name.shown(fallback)or "Steam Name Unavailable"
end
function F.scope(mod)return mod and mod.get and mod:get("friend_stats_scope")or "friends"end
function F.is_friend(id,p)
 local sid=p.steam_id and tostring(p.steam_id)or I.steam_id(id);if sid and Friends and Friends.relationship then return Friends.relationship(sid)==Friends.FRIEND end
 return p.friend_name~=nil or p.friend==true
end
function F.people(data)
 local out={};I.learn(data)
 for _,run in ipairs(data.run_history or {})do if Counting.sound(run)then
  for _,p in pairs(run.context and run.context.operative_roster or {})do local id=not p.personal and I.key(p);if id then local row=out[id]or {id=id};out[id]=row
   row.name=p.steam_name or p.friend_name or p.name or "Steam Name Unavailable";row.on_roster,row.steam_id,row.friend_name,row.friend=true,p.steam_id,p.friend_name,p.friend end end
  for _,p in pairs(run.operative_clutches or {})do local id=not p.personal and I.key(p);if id then local row=out[id]or {id=id,name=p.name or "Steam Name Unavailable",friend=false};row.name=p.steam_name or row.name;out[id]=row end end
 end end
 for id,p in pairs(out)do if p.on_roster then p.friend=F.is_friend(id,p)end;p.name=Name.shown(I.lookup(data.friend_tracking and data.friend_tracking.aliases or {},id))or F.display_name(id,p.name)end
 return out
end
-- whether someone in a kept list became a Steam friend or stopped being one since it was made
function F.friends_moved(people)for id,p in pairs(people or {})do if p.on_roster and F.is_friend(id,p)~=p.friend then return true end end;return false end
function F.enabled(data,id,p,scope)
 local policy=data.friend_tracking or {}
 return p.friend or scope~="off"and I.lookup(policy.tracked or {},id)~=nil
end
-- a saved row of a match taken for the summary kept under id, where there is one that has not counted the match; late gives way to a row before it
local function claim(on,run,hits,id,key,row,late)
 local file=id and on[id];if not file or file.matches[tostring(run.id)]then return hits end
 hits=hits or {};local h=hits[id]or {roster={}};hits[id]=h;if key then h.roster[key]=true end;if not late or not h.row then h.row=row end;return hits
end
local function claims(on,run,hits,key,row,late)
 local a,b,d=I.keys(row);hits=claim(on,run,hits,a,key,row,late);if b~=a then hits=claim(on,run,hits,b,key,row,late)end
 if d~=a and d~=b then hits=claim(on,run,hits,d,key,row,late)end;return hits
end
-- one match added to each summary in on that has someone in it and has not counted it yet
local function count(data,on,run)
 local c,hits=run.context,nil
 for key,row in pairs(c.operative_roster or {})do hits=claims(on,run,hits,key,row)end
 for _,row in pairs(run.operative_clutches or {})do hits=claims(on,run,hits,row.character_id,row)end
 for _,row in pairs(I.team_accounts(data,c))do hits=claims(on,run,hits,nil,row,true)end
 if not hits then return false end
 local mode=Private.mode(c)
 for id,h in pairs(hits)do local file,roster=on[id],h.roster
  file.patches[c.patch]=file.patches[c.patch]or {};local tally=file.patches[c.patch][mode]or {};file.patches[c.patch][mode]=tally
  -- credited under the friend's own key, the one the Friends page reads
  local summary=Tally(tally,id,h.row,run.victory);summary.enemies=summary.enemies or {};summary.matches=summary.matches or {};summary.matches[#summary.matches+1]=run.id
  for _,event in ipairs(run.lethality_events or {})do if roster[event.victim]then
   for _,source in ipairs(event.sources or {})do if source.group~="environment"and source.group~="unknown"and source.enemy then
    local e=summary.enemies[source.enemy]or {label=source.label,count=0};summary.enemies[source.enemy]=e;e.count=e.count+1
    if event.outcome=="down"or event.outcome=="down_to_death"or event.outcome=="direct_death"then
     e.downs=e.downs or 0;e.deaths=e.deaths or 0
     if event.outcome=="down"then e.downs=e.downs+1 else e.deaths=e.deaths+1 end
    end;break
   end end
  end end
  file.matches[tostring(run.id)]={patch=c.patch,mode=mode}
 end
 return true
end
-- the matches are gone through once for everyone, as a pass for each friend grows with both
function F.refresh(tracker,cache,scope)
 local data=tracker.data;local people=F.people(data);cache=cache or {};local changed,on=false,{}
 for id,p in pairs(people)do if F.enabled(data,id,p,scope)then
  local file=cache[id];if file and (file.source_version~=5 or file.policy_revision~=(data.history_policy_revision or 0))then file=nil;changed=true end;file=file or {source_version=5,name=p.name,patches={},matches={},policy_revision=data.history_policy_revision or 0};cache[id]=file
  if file.name~=p.name then file.name=p.name;changed=true end;on[id]=file
 end end
 if next(on)then for _,run in ipairs(data.run_history or {})do if Counting.counted(run)and count(data,on,run)then changed=true end end end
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
-- no patch is All Patches; people is the list the last count gave, named afresh
function F.rows(tracker,cache,patch,mode,scope,people)
 local rows={};local data=tracker.data;I.learn(data);people=people or F.people(data);local aliases=data.friend_tracking and data.friend_tracking.aliases or {}
 for id,p in pairs(people)do if F.enabled(tracker.data,id,p,scope)then local f=cache[id];local row
  if patch==nil then row=every_patch(f,id,mode)else local t=f and f.patches[patch]and f.patches[patch][mode];row=t and t.allies and t.allies[id]end
  if row then rows[#rows+1]={id=id,name=Name.shown(I.lookup(aliases,id))or F.display_name(id,p.name),stats=row,patch=patch,mode=mode}end end end
 table.sort(rows,function(a,b)return a.name<b.name end);return rows
end
return F
