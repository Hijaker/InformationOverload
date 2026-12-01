-- SoloPlay's matches, kept in a history of their own that nothing counts. Match History lists them under Private alone, each by a key
-- of its own, as SoloPlay's numbers are not the main history's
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
local function whole(v)if type(v)~="table"then return v end;local mt=getmetatable(v);if mt and mt.io_materialize then v=mt.io_materialize(v)end;local t={};for k,x in pairs(v)do t[k]=whole(x)end;return t end
local function same(a,b)local x,y=a.context or {},b.context or {};return tostring(a.started_at)==tostring(b.started_at)and x.mission_name==y.mission_name and x.character==y.character end
-- a run begun as SoloPlay handed the next mission on, inside a SoloPlay match on the same map by the same character that began before it
-- with no other begun between and at most an hour and a half before, is that match seen twice, and only leaves the main history
local function secs(t)local y,m,d,h,mi,s=tostring(t):match("^(%d+)-(%d+)-(%d+) (%d+):(%d+):(%d+)");if not y then return 0 end;y,m=tonumber(y),tonumber(m);if m<3 then y,m=y-1,m+12 end
 return ((365*y+math.floor(y/4)-math.floor(y/100)+math.floor(y/400)+math.floor((153*(m-3)+2)/5)+tonumber(d))*24+tonumber(h))*3600+tonumber(mi)*60+tonumber(s)end
local function inside(list,run)local c=run.context or {};local at=tostring(run.started_at or "");if at==""then return false end;local best
 for _,s in ipairs(list)do local t=tostring(s.started_at or "");if t~=""and t<=at and (not best or t>tostring(best.started_at))then best=s end end
 local x=best and best.context or {};return best~=nil and x.mission_name==c.mission_name and x.character==c.character and secs(at)-secs(best.started_at)<=5400 end
-- SoloPlay matches an older build saved in the main history as public Havoc move to SoloPlay's history, as data only, as a SoloPlay match
-- left part way is saved; one already there, from a backup restored, only leaves the main history. How many left it
function S.repair(main,solo)
 local hist=type(main)=="table"and main.run_history;if type(hist)~="table"or type(solo)~="table"then return 0 end
 local picked={};for i,run in ipairs(hist)do if S.alone(run)then picked[#picked+1]=i end end
 if not picked[1]then return 0 end
 solo.run_history=solo.run_history or {}
 for _,i in ipairs(picked)do local run=hist[i];local there=false
  for _,s in ipairs(solo.run_history)do if same(s,run)then there=true;break end end
  if not there and inside(solo.run_history,run)then there=true end
  if not there then local copy=whole(run);copy.context.solo=true;copy.data_only=true;copy.stats_excluded=nil;copy.private_counted=nil
   if copy.victory~=true then copy.interrupted=true end
   solo.run_sequence=(solo.run_sequence or 0)+1;copy.id=solo.run_sequence;solo.run_history[#solo.run_history+1]=copy end
 end
 for k=#picked,1,-1 do table.remove(hist,picked[k])end
 return #picked
end
return S
