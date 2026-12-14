-- SoloPlay's matches. New ones are saved in the main history and count as private games; those from before that sit in a history of
-- their own until the SoloPlay move takes them across, and Match History lists those under Private by a key of their own
local S={}
function S.key(id)return "solo:"..tostring(id)end
function S.id(key)local n=type(key)=="string"and key:match("^solo:(%d+)$");return n and tonumber(n)or nil end
-- every one but a match set aside, as a private game is
function S.listed(run)
 local c=type(run)=="table"and run.context
 return type(c)=="table"and not run.discarded and not run.hidden_contributions and not c.training_history_test and c.difficulty~="psykhanium"and c.difficulty~="TEST ONLY"
end
local function own(c,id,row)return type(row)=="table"and (row.personal==true or tostring(id)==tostring(c.character))end
-- a Havoc match with no human in it but the player, which public Havoc never starts: no matched session, one operative seen and that the
-- player, and every other name in it a bot. Anything less sure is left where it is
function S.alone(run)
 local c=type(run)=="table"and run.context
 if type(c)~="table"or c.mode~="havoc"or c.solo or type(run.imported)=="table"then return false end
 if c.mission_instance~=nil and c.mission_instance~=""then return false end
 local roster=c.operative_roster;if type(roster)~="table"then return false end
 local mine=0;for id,row in pairs(roster)do if not own(c,id,row)then return false end;mine=mine+1 end
 if mine~=1 then return false end
 for id,row in pairs(type(c.operative_identities)=="table"and c.operative_identities or {})do if not own(c,id,row)and not (type(row)=="table"and row.human==false)then return false end end
 for name in pairs(type(c.teammates)=="table"and c.teammates or {})do if name~=c.character_name and not tostring(name):find("[BOT]",1,true)then return false end end
 return true
end
local function same(a,b)local x,y=a.context or {},b.context or {};return tostring(a.started_at)==tostring(b.started_at)and x.mission_name==y.mission_name and x.character==y.character end
-- a run begun as SoloPlay handed the next mission on, inside a SoloPlay match on the same map by the same character that began before it
-- with no other match begun between and had not ended when it began, is that match seen twice, and only leaves the main history.
-- with no end time kept, at most an hour and a half after it began
local function secs(t)local y,m,d,h,mi,s=tostring(t):match("^(%d+)-(%d+)-(%d+) (%d+):(%d+):(%d+)");if not y then return 0 end;y,m=tonumber(y),tonumber(m);if m<3 then y,m=y-1,m+12 end
 return ((365*y+math.floor(y/4)-math.floor(y/100)+math.floor(y/400)+math.floor((153*(m-3)+2)/5)+tonumber(d))*24+tonumber(h))*3600+tonumber(mi)*60+tonumber(s)end
local function inside(pool,hosts,skip,run)local c=run.context or {};local at=tostring(run.started_at or "");if at==""then return false end;local best
 for _,s in ipairs(pool)do local t=tostring(s.started_at or "");if s~=run and not skip[s]and t~=""and t<=at and (not best or t>tostring(best.started_at))then best=s end end
 if not (best and hosts[best])then return false end
 local x=best.context or {};if x.mission_name~=c.mission_name or x.character~=c.character then return false end
 local ct=type(best.completion_time)=="table"and tonumber(best.completion_time.seconds)
 return secs(at)-secs(best.started_at)<=(ct or 5400)
end
-- SoloPlay matches an older build saved in the main history as public Havoc become SoloPlay matches where they are, counted as private
-- games, one with no result an early-leave loss; one already among SoloPlay's, in either history, only leaves the main history. How many changed
function S.repair(main,solo)
 local hist=type(main)=="table"and main.run_history;if type(hist)~="table"then return 0 end
 local picked={};for i,run in ipairs(hist)do if S.alone(run)then picked[#picked+1]=i end end
 if not picked[1]then return 0 end
 local known,hosts,pool={},{},{}
 for _,s in ipairs(type(solo)=="table"and solo.run_history or {})do known[#known+1]=s;hosts[s]=true;pool[#pool+1]=s end
 for _,run in ipairs(hist)do pool[#pool+1]=run;if type(run.context)=="table"and run.context.solo then known[#known+1]=run;hosts[run]=true end end
 local gone,skip={},{}
 for _,i in ipairs(picked)do local run=hist[i];local there=false
  for _,s in ipairs(known)do if same(s,run)then there=true;break end end
  if not there and inside(pool,hosts,skip,run)then there=true end
  if there then gone[#gone+1]=i;skip[run]=true
  else run.context.solo=true;run.stats_excluded=nil;run.private_counted=nil;run.data_only=nil
   if run.victory==nil then run.victory=false;run.interrupted=true;run.run_kind="early_leave"end end
 end
 for k=#gone,1,-1 do table.remove(hist,gone[k])end
 return #picked
end
return S
