local D={end_window=60}
local function wall()return os and os.time and os.time()or nil end
local incapacitated={knocked_down=true,dead=true,hogtied=true}
-- the clock starts again at 0 on a reload, so a stamp from before it, now ahead of the clock, is in no window
local function within(at,t,s,strict)local d=t and at-t;return d~=nil and d>=0 and (d<s or not strict and d==s)end
local function who(p)return {player=p.key,name=p.name,class=p.class,personal=p.personal,steam_id=p.steam_id,steam_name=p.steam_name}end
-- a Havoc leave made netted, or within 2 seconds of a hit that could kill, as an event; nil for any other leave
local function attempt(m,p,at,mt)
 local hit=m.leave_hits and m.leave_hits[p.id];if hit and not within(at,hit.at,2)then hit=nil end
 if p.state~="netted"and not hit then return nil end
 local e=who(p);e.at=at;e.mission_at=mt;e.wall_at=wall();e.cause=p.state=="netted"and "Trapper net"or hit.cause;e.failed=hit and hit.failed==true or false;return e
end
local function linked(m,bot)for _,c in ipairs(m.bot_candidates or {})do if c.bot==bot then return c end end end
function D.hit(m,id,at,cause)
 if m and m.context.mode=="havoc"and id then m.leave_hits=m.leave_hits or {};m.leave_hits[id]={at=at,cause=cause}end
end
-- the hit it marked, for a fall only assumed
function D.fall_death(m,id,at)
 local hit=m and m.leave_hits and m.leave_hits[id];if hit and not hit.failed and within(at,hit.at,2)then hit.failed=true;return hit end
end
-- at is the collector's own clock, for gaps; mt the gameplay clock the mission's times are read on, when it can be read
function D.sample(m,people,bots,at,mt)
 if not m or m.context.difficulty=="psykhanium"then return end
 local prev=m.departure_snapshot
 m.all_departures=m.all_departures or {};m.departure_events=m.departure_events or {};m.bot_candidates=m.bot_candidates or {};m.bot_appearances=m.bot_appearances or {}
 if prev then
  local departures={};for id,p in pairs(prev.people)do if not people[id]then departures[#departures+1]=p end end
  if #departures>0 then
   local close=#departures>1 or within(at,m.last_departure,5,true)
   -- a candidate already linked was linked before this leave, so its bot is not this player's
   if close then for _,candidate in pairs(m.bot_candidates)do if not candidate.bot and within(at,candidate.at,5,true)then candidate.ambiguous=true end end end
   for _,p in ipairs(departures)do
    local e=who(p);e.character_id=p.id;e.at=at;e.mission_at=mt;e.wall_at=wall();m.all_departures[#m.all_departures+1]=e
    for _,row in pairs(m.context.operative_roster or {})do if row.account_id==p.key or row.steam_id==p.steam_id and p.steam_id then row.left=true end end
    local clutch=m.operative_clutches and m.operative_clutches[p.key];if clutch and clutch.clutches then clutch.clutches.active=nil;clutch.clutches.standing=false end
    local event=m.context.mode=="havoc"and attempt(m,p,at,mt);if event then m.departure_events[#m.departure_events+1]=event end
    local all_down=true;local teammates=0
    for _,old in pairs(prev.people)do teammates=teammates+1;if not incapacitated[old.state]then all_down=false end end
    if all_down and teammates>=2 then local c=who(p);c.at=at;c.ambiguous=close;m.bot_candidates[#m.bot_candidates+1]=c end
   end
   m.last_departure=at
  end
  local newcomers={};for id in pairs(bots)do if not prev.bots[id]then m.bot_appearances[id]=at end;if not linked(m,id)and within(at,m.bot_appearances[id],5)then newcomers[#newcomers+1]=id end end
  if #newcomers==1 then local candidate
   for _,c in ipairs(m.bot_candidates)do if not c.bot and not c.ambiguous and within(at,c.at,5)then if candidate then candidate.ambiguous=true;c.ambiguous=true;candidate=nil;break end;candidate=c end end
   if candidate then local bot=newcomers[1];candidate.bot=bot;candidate.pickups=(candidate.pickups or 0)+(m.bot_pickup_events and m.bot_pickup_events[bot]or 0);if m.bot_pickup_events then m.bot_pickup_events[bot]=nil end end
  elseif #newcomers>1 then for _,c in ipairs(m.bot_candidates)do if not c.bot and within(at,c.at,5)then c.ambiguous=true end end end
  for _,e in ipairs(m.all_departures)do if people[e.player]and not e.returned then e.returned=true;e.returned_at=at;e.returned_mission_at=mt;e.returned_wall=wall()end end
  for _,e in ipairs(m.departure_events)do if people[e.player]then local p=people[e.player];e.returned=true;e.steam_id=e.steam_id or p.steam_id;e.steam_name=p.steam_name or e.steam_name end end
  for _,c in ipairs(m.bot_candidates)do if people[c.player]then local p=people[c.player];c.returned=true;c.steam_id=c.steam_id or p.steam_id;c.steam_name=p.steam_name or c.steam_name end end
 end
 m.departure_snapshot={people=people,bots=bots};m.last_observed_clock=at
end
function D.bot_pickup(m,bot)
 local c=m and linked(m,bot)
 if c and not c.ambiguous then c.pickups=(c.pickups or 0)+1;return true end
 return false
end
-- a pickup by a bot not yet linked to a player is held until it is
function D.observe_bot_pickup(m,bot)
 if D.bot_pickup(m,bot)then return end
 m.bot_pickup_events=m.bot_pickup_events or {};m.bot_pickup_events[bot]=(m.bot_pickup_events[bot]or 0)+1
end
local function before_end(m,e,at)return m.ended_wall and e.wall_at and math.max(0,m.ended_wall-e.wall_at)or at and math.max(0,at-e.at)or e.seconds_before_end end
function D.finalize(m,at)
 local kept=m.clutches_by_bot;m.leave_abuse={};m.failed_leave_abuse={};m.clutches_by_bot=m.bot_candidates and {}or kept or {}
 if m.all_departures then local absent={};for _,e in ipairs(m.all_departures)do e.seconds_before_end=before_end(m,e,at);if not e.returned and (e.personal or e.seconds_before_end and e.seconds_before_end>D.end_window)then absent[e.player]=true end end
  m.players_left=0;for _ in pairs(absent)do m.players_left=m.players_left+1 end
  m.context.departure_summary={};for _,e in ipairs(m.all_departures)do m.context.departure_summary[e.player]={returned=e.returned==true,seconds_before_end=e.seconds_before_end}end
  -- a character swapped away from has left, though its account is still here on another
  local here={};for id,row in pairs(m.context.operative_roster or {})do if row.present then here[row.account_id or id]=true end end
  for id,row in pairs(m.context.operative_roster or {})do row.left=absent[row.account_id or id]==true or row.present==false and here[row.account_id or id]==true end
 end
 local function add(list,e)local key=e.player;local row=list[key]or {name=e.name,class=e.class,personal=e.personal,count=0};list[key]=row;row.count=row.count+1;row.steam_id=e.steam_id;row.steam_name=e.steam_name;if e.eligible then row.tally_count=(row.tally_count or 0)+1 end end
 for _,e in ipairs(m.departure_events or {})do
  e.seconds_before_end=before_end(m,e,at)
  e.eligible=e.returned or e.seconds_before_end and e.seconds_before_end<=D.end_window or false
  if e.failed then add(m.failed_leave_abuse,e)
  elseif e.eligible then add(m.leave_abuse,e)end
 end
 for _,c in ipairs(m.bot_candidates or {})do if not c.ambiguous and c.returned and (c.pickups or 0)>0 then add(m.clutches_by_bot,c)end end
end
function D.capture_self(m,at)
 if not m or m.context.mode~="havoc"or not m.context.mission_instance then return end
 for _,p in pairs(m.departure_snapshot and m.departure_snapshot.people or {})do if p.personal then
  local e=attempt(m,p,at);if e then return {session=m.context.mission_instance,attempt=e}end
 end end
end
function D.restore_self(tracker,people)
 local pending=tracker.data.self_leave_pending;local m=tracker.mission
 if not pending or not m or not m.context.mission_instance then return false end
 if m.context.mission_instance~=pending.session then tracker.data.self_leave_pending=nil;tracker.dirty=true;return false end
 local p=people[pending.attempt.player]
 if not p or not p.personal then return false end
 local e=pending.attempt;e.steam_id=e.steam_id or p.steam_id;e.steam_name=p.steam_name or e.steam_name;e.returned=true;e.self_rejoin=true;m.departure_events=m.departure_events or {};m.departure_events[#m.departure_events+1]=e
 tracker.data.self_leave_pending=nil;tracker.dirty=true;return true
end
return D
