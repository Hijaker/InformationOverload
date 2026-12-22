-- SoloPlay's own matches, from before they counted as private games, move into the main history once, where they count as newer ones do.
-- Planned here; the main file saves the move a batch a commit, the first with its backup. Nothing here reads a match file.
-- KEY marks it done, after the last batch; MOVING names the backup the first batch made while batches are left; WAITS counts the
-- launches each SoloPlay match file was missing on.
local M={KEY="solo_moved_v1",MOVING="solo_moving_v1",WAITS="solo_move_waits_v1",BATCH=50}
local function when(run)local s=run.started_at;return type(s)=="string"and s:match("^%d%d%d%d%-%d%d%-%d%d")and s or nil end
-- the numbers a mark lists as staying in SoloPlay's own history, as a set, when a Restore brought back others still to move; nil when all stay
local stays=setmetatable({},{__mode="k"})
function M.stays(marker)
 if type(marker)~="table"or type(marker.stay)~="table"then return nil end
 local set=stays[marker];if not set then set={};for _,id in ipairs(marker.stay)do set[id]=true end;stays[marker]=set end;return set
end
-- SoloPlay's own history holds a match and the move was never made, or one an older backup brought back since
function M.due(solo,marker)
 if type(solo)~="table"or type(solo.run_history)~="table"or solo.run_history[1]==nil then return false end
 if marker==nil then return true end;local stay=M.stays(marker);if not stay then return false end
 for _,run in ipairs(solo.run_history)do if not stay[run.id]then return true end end;return false
end
-- the next batch, oldest first and leaving out those in skip, each match and the number it takes after top, its merged parts numbered
-- after them; every number taken; and whether it is the last
function M.plan(solo,top,skip,batch)
 local list={};for _,run in ipairs(solo.run_history)do if not (skip and skip[run])then list[#list+1]=run end end
 table.sort(list,function(a,b)local x,y=when(a)or "~",when(b)or "~";if x~=y then return x<y end;return (tonumber(a.id)or 0)<(tonumber(b.id)or 0)end)
 local last=#list<=(batch or M.BATCH);for i=#list,(batch or M.BATCH)+1,-1 do list[i]=nil end
 local n=tonumber(top)or 0;local to,parts,ids={},{},{}
 for _,run in ipairs(list)do n=n+1;to[run]=n;ids[#ids+1]=n end
 for _,run in ipairs(list)do if type(run.merged_segment_ids)=="table"then local p={}
  for i,id in ipairs(run.merged_segment_ids)do if id==run.id then p[i]=to[run]else n=n+1;p[i]=n;ids[#ids+1]=n end end;parts[run]=p end end
 return {runs=list,to=to,parts=parts,ids=ids,top=n,last=last}
end
-- a match SoloPlay's history kept as data only, left part way or saved by an older build, counts, one left part way as an early-leave loss
local function counts(run)return run.data_only and not run.discarded and not run.hidden_contributions and (type(run.victory)=="boolean"or run.victory==nil and run.interrupted==true)end
local FIELDS={"id","import_added","merged_segment_ids","data_only","victory"}
-- numbers the matches and places them by date as an import's are; gives what puts them back as they were
function M.apply(plan)
 local was={}
 for _,run in ipairs(plan.runs)do local w={};for _,k in ipairs(FIELDS)do w[k]=rawget(run,k)end;was[run]=w
  run.id=plan.to[run];run.import_added=true;if plan.parts[run]then run.merged_segment_ids=plan.parts[run]end
  if counts(run)then run.data_only=nil;if run.victory==nil then run.victory=false end end
 end
 return function()for run,w in pairs(was)do for _,k in ipairs(FIELDS)do rawset(run,k,w[k])end end end
end
-- the main history with them among its own, in the order an import's go
function M.history(main,plan,order)
 local out={};for _,run in ipairs(main.run_history or {})do out[#out+1]=run end;for _,run in ipairs(plan.runs)do out[#out+1]=run end
 return order(out)
end
return M
