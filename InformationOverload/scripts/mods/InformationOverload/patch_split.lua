-- Split Patch Records: for a player who answered the new patch popup No and so kept the new patch's matches under the old one.
-- Every match from the day the patch came out moves to the new patch, and a carry placed just before the first of them gives the new
-- patch its own records from there, as a Yes on the day would have.
local S={}
local DATE="^%d%d%d%d%-%d%d%-%d%d"
local function when(run)local s=run.started_at;return type(s)=="string"and s:match(DATE)and s or nil end
local function placed(run)return type(run.imported)=="table"or run.import_added==true end
local function clone(v)if type(v)~="table"then return v end;local t={};for k,x in pairs(v)do t[clone(k)]=clone(x)end;return t end
-- every copy of the patch a match's contributions name: context values, packed shared values and columns, the patch keys in increment paths and the patch part of row keys
local function swap(v,old,new,seg_old,seg_new)
 if type(v)=="string"then if v==old then return new end;local a,b=v:find(seg_old,1,true);if a then return v:sub(1,a-1)..seg_new..v:sub(b+1)end;return v end
 if type(v)~="table"then return v end
 local t={};for k,x in pairs(v)do t[swap(k,old,new,seg_old,seg_new)]=swap(x,old,new,seg_old,seg_new)end;return t
end
-- a match loaded from disk keeps its details in its file, copied across as it saves, so moving many holds none of them in memory
function S.relabel(run,old,new)
 local mt=getmetatable(run);local r=mt and mt.io_twin and mt.io_twin(run)
 if not r then if mt and mt.io_materialize then run=mt.io_materialize(run)end;r={};for k,v in pairs(run)do r[k]=v end end
 r.context=clone(run.context);r.context.patch=new
 if type(run.contributions)=="table"then r.contributions=swap(run.contributions,old,new,"|"..#old..":"..old.."|","|"..#new..":"..new.."|")end
 return r
end
-- the days patches came out, for a patch I/O did not see arrive; one it saw arrive keeps the moment it did
-- keyed by patch, x.y, as a hotfix comes out on another day than its patch
S.RELEASED={["1.14"]="2026-12-07 00:00:00"}
function S.released(new)local xy=tostring(new or ""):match("^(%d+%.%d+)");return xy and S.RELEASED[xy]or nil end
-- 7 Dec 2026, from a stored moment
local MONTHS={"Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"}
function S.day(at)local y,m,d=tostring(at or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)");if not y then return nil end;return tonumber(d).." "..MONTHS[tonumber(m)].." "..y end
-- a copy of data with the new patch's matches moved and the carry added, and how many moved. A match that kept its game version is
-- the new patch's when it was played on it; one from before matches kept it goes by its start against from, the moment the patch came out
-- ("YYYY-MM-DD HH:MM:SS"), and with no such moment only matches from now on go to the new patch.
-- This PC's own matches move from the first of the new patch's, with every later one; a match brought in moves on its own.
-- older(a,b): whether patch a came before patch b; a match played on the new patch or a later one moves
local function xy(v)return tostring(v or ""):match("^(%d+%.%d+)")end
local function newer_of(old,new,from,older)return function(run)if run.game_version then return xy(run.game_version)~=xy(old)and (xy(run.game_version)==xy(new)or not older(run.game_version,new))end;return from~=nil and when(run)~=nil and when(run)>=from end end
-- where a split's carry goes: before the first match its new patch holds, a match placed by date included, so before any own match played
-- after that one. A copy with an earlier place, or e as it is.
function S.place(e,history)
 local cut,first=e.cut,nil
 for _,run in ipairs(history or {})do local c=type(run.context)=="table"and run.context
  if c and c.patch==e.new then if placed(run)then local at=when(run);if at and (not first or at<first)then first=at end elseif not cut or (run.id or 0)<cut then cut=run.id or 0 end end end
 local after=e.after_run or 0;if cut then after=math.min(after,cut-1)end
 if first then local k=0;for _,run in ipairs(history)do if not placed(run)and when(run)and when(run)<first then k=math.max(k,run.id or 0)end end;after=math.min(after,k)end
 if after==(e.after_run or 0)and cut==e.cut then return e end
 local out={};for k,v in pairs(e)do out[k]=v end;out.after_run,out.cut=after,cut;return out
end
-- a history whose split's carry a Restore left after a match it brought back has it put before it; true when one moved
function S.settle(data)
 local moved=false;local list=type(data)=="table"and type(data.history_patch_carries)=="table"and data.history_patch_carries or {}
 for i,e in ipairs(list)do if type(e)=="table"and e.split then local to=S.place(e,data.run_history);if to~=e then list[i]=to;moved=true end end end
 return moved
end
-- a match a split's carry e says belongs to the new patch, moved there; any other as it is. For a match a Restore brings back from before the split.
-- With any, a carry a Yes made counts too, by the game version alone, as it holds no moment
function S.again(run,e,older,any)
 local c=type(run)=="table"and type(run.context)=="table"and run.context
 if not (c and type(e)=="table"and (e.split or any)and c.patch==e.old)then return run end
 local newer=newer_of(e.old,e.new,e.from,older)
 if placed(run)and newer(run)or not placed(run)and (e.cut and (run.id or 0)>=e.cut or newer(run))then return S.relabel(run,e.old,e.new)end
 return run
end
-- the matches an import adds to data, by number, go under the name this PC has for their patch, as each PC names one after the hotfix it first
-- saw: that of its own latest matches, else of the patch its statistics are on now or a Split Patch Records would start, else of any match here or added before it
function S.join(data,ids,now,pause)
 local mine,own,any,moved={},{},{},false;for _,id in ipairs(ids)do mine[id]=true end
 for _,run in ipairs(data.run_history)do local p=type(run.context)=="table"and run.context.patch;local k=xy(p)
  if k and not mine[run.id]then if placed(run)then any[k]=any[k]or p else own[k]=p;own[p]=p end end end
 for _,p in ipairs(now)do local k=xy(p);if k and not own[k]then own[k]=p end end
 for i,run in ipairs(data.run_history)do if mine[run.id]then local p=run.context.patch;local k=xy(p)
  if k then local to=own[p]or own[k]or any[k];if not to then any[k]=p elseif to~=p then
   local ok,x=pcall(S.relabel,run,p,to);if ok then data.run_history[i]=x;moved=true end;if pause then pause()end end end end end
 if moved and type(data.history_patch_carries)=="table"then local list={};for i,e in ipairs(data.history_patch_carries)do list[i]=e end;data.history_patch_carries=list;S.settle(data)end
end
-- the matches an import adds to data, by number, that were played on a newer patch than they are kept under go where this PC's own of that patch are,
-- as its carries have them or, with no carry, under the patch its own matches of that x.y, or its statistics now (group), go by
function S.adopt(data,ids,older,pause,group)
 local carries=type(data.history_patch_carries)=="table"and data.history_patch_carries or {}
 local mine,moved={},false;for _,id in ipairs(ids)do mine[id]=true end
 local own={};for _,run in ipairs(data.run_history)do local p=type(run.context)=="table"and run.context.patch;if xy(p)and not mine[run.id]and not placed(run)then own[xy(p)]=p end end
 if xy(group)then own[xy(group)]=own[xy(group)]or group end
 local function to_own(run)local p,to=run.context.patch,xy(run.game_version)and own[xy(run.game_version)]
  if to and xy(p)and xy(p)~=xy(to)and older(p,to)then return S.relabel(run,p,to)end;return run end
 for i,run in ipairs(data.run_history)do if mine[run.id]then local ok,x=pcall(function()local y=run;for _,e in ipairs(carries)do y=S.again(y,e,older,true)end;return to_own(y)end)
  if ok and x~=run then data.run_history[i]=x;moved=true;if pause then pause()end end end end
 if moved then local list={};for i,e in ipairs(carries)do list[i]=e end;if list[1]then data.history_patch_carries=list end;S.settle(data)end
end
function S.plan(data,from,old,new,policy,older)
 local function newer(run)if run.game_version then return xy(run.game_version)~=xy(old)and (xy(run.game_version)==xy(new)or not older(run.game_version,new))end;return from~=nil and when(run)~=nil and when(run)>=from end
 local cut
 for _,run in ipairs(data.run_history or {})do local c=type(run.context)=="table"and run.context
  if c and c.patch==old and not placed(run)and newer(run)and (not cut or (run.id or 0)<cut)then cut=run.id or 0 end end
 local runs,moved={},0
 for i,run in ipairs(data.run_history or {})do
  local c=type(run.context)=="table"and run.context
  local go=c and c.patch==old and (placed(run)and newer(run)or not placed(run)and cut and (run.id or 0)>=cut)
  if go then runs[i]=S.relabel(run,old,new);moved=moved+1 else runs[i]=run end
 end
 local copy={};for k,v in pairs(data)do copy[k]=v end;copy.run_history=runs
 local carries={};for _,e in ipairs(data.history_patch_carries or {})do if not (e.old==old and e.new==new)then carries[#carries+1]=e end end
 -- the carry goes in before the first moved match, an imported one included: before any own match played after the first imported one moved
 local after=cut and cut-1 or data.run_sequence or 0;local first
 for i,run in ipairs(data.run_history or {})do if runs[i]~=run and placed(run)and when(run)and (not first or when(run)<first)then first=when(run)end end
 if first then local k=0;for _,run in ipairs(data.run_history or {})do if not placed(run)and when(run)and when(run)<first then k=math.max(k,run.id or 0)end end;after=math.min(after,k)end
 carries[#carries+1]={old=old,new=new,policy=clone(policy),after_run=after,split=true,cut=cut,from=from}
 copy.history_patch_carries=carries
 return copy,moved
end
return S
