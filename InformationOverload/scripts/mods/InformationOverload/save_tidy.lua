-- Information Overload: saves from before 1.0.4 tidied once, a little at a time on the Mourningstar. Research blocks nothing reads any
-- more leave every saved match first, which reads no file; then each match is cut and packed as a match is when it saves, one match a
-- step, its file read a slice a step. A match held by a line from before the damage figures changed has its file read the same way
-- to work them out again. Each batch goes with the next save, and what is left goes after a relaunch.
-- trackers() gives each history's records by its saved name; a batch marks them changed, so the next save writes them
-- Hits (single_hits.lua) then puts right the biggest hits a match saved too high, each match's file read the same way. recounted() is
-- told once a batch when damage figures were worked out again, so the pages that keep them count again
return function(storage,Saved,trackers,log,Hits,recounted)
 local D={}
 local RETIRED=Saved.RETIRED
 -- the parts the cut changes, and team damage, which it leaves as it is: those a match leaves in its file go into memory as cut, so
 -- the save writes them that way, and until it does the match's damage figures read from them as they did from its line
 local PARTS={"party_records","combat_timeline","damage","team_damage","enemy_kill_counts","contributions","timing_diagnostics","barrel_pops"}
 local IN_FILE={party_records=true,combat_timeline=true,damage=true,team_damage=true,barrel_pops=true}
 local KEYS={"lifetime_records_v1","psykhanium_logs_v1","solo_records_v1"}
 -- a SoloPlay history saves in one go, so its matches go one a save
 local BATCH={lifetime_records_v1=16,psykhanium_logs_v1=16,solo_records_v1=1}
 local held,failed,count={},setmetatable({},{__mode="k"}),{dropped=0,cut=0}
 -- matches whose line cut changed nothing, passed by for the rest of this launch
 local settled=setmetatable({},{__mode="k"})
 local function history(key)local t=trackers()[key];local data=t and t.data;return type(data)=="table"and type(data.run_history)=="table"and data.run_history or {}end
 local function changed(key)local t=trackers()[key];if t then t.dirty=true end end
 -- the fields a saved match left in its file
 local function in_file(run)local mt=getmetatable(run);return mt and mt.io_fields end
 local function same(a,b)
  if a==b then return true end;if type(a)~="table"or type(b)~="table"then return false end
  for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true
 end
 -- What a match needs: one never cut is cut whole, and one cut before the last change in shape is cut again where a changed part is in
 -- its file. One where that part is only in its line is cut in memory, and left as it is, stamp and all, when that changes nothing, so
 -- its file is not written again for the stamp alone; it is then settled until the next launch. One an older build kept unpacked for a
 -- join is cut whole.
 local function need(run)
  local v=tonumber(rawget(run,"trim_version"))or 0
  if v<1 then return "whole"end
  if v<Saved.VERSION then local f=in_file(run)
   for _,k in ipairs(Saved.CHANGED)do if IN_FILE[k]and (f and f[k]or rawget(run,k)~=nil)then return "whole"end end
   return "line"
  end
  if rawget(run,"trim_joinable")then return "whole"end
 end
 -- cut on a copy of its parts, and only a cut that finished goes back on the match, so one that fails leaves it as it was
 local function cut(run)
  local t={};for _,k in ipairs(PARTS)do t[k]=run[k]end
  Saved.trim(t)
  for _,k in ipairs(PARTS)do if IN_FILE[k]then if t[k]~=nil then rawset(run,k,t[k])end elseif run[k]~=t[k]then run[k]=t[k]end end
  run.trim_version=t.trim_version;if run.trim_joinable~=t.trim_joinable then run.trim_joinable=t.trim_joinable end
 end
 -- the changed parts a match keeps in its line, cut in memory; true when that changed any
 local function cut_line(run)
  local t,moved={},false;for _,k in ipairs(Saved.CHANGED)do if not IN_FILE[k]then t[k]=run[k]end end
  Saved.trim(t)
  for _,k in ipairs(Saved.CHANGED)do if not IN_FILE[k]and not same(run[k],t[k])then run[k]=t[k];moved=true end end
  if moved then run.trim_version=t.trim_version end;return moved
 end
 -- the match's file read over several steps, the read, the decode and the unpacking each a step of their own, and held for the cut
 local reading
 local function read(run)
  local mt=getmetatable(run);local file=mt and mt.io_file and mt.io_file();reading=file
  if not file or not storage.read_sliced then return end
  local value=storage:read_sliced(file,coroutine.yield)
  if type(value)=="table"and mt.io_file()==file then storage:hold_details(file,value);return true end
 end
 local current
 -- The main history's matches, lowest number first, each looked at once: how far this got is saved with them, so it picks up there after
 -- a relaunch, and once all are done the statistics are counted again if any changed. One whose file cannot be read holds that place, so
 -- the next launch tries it again. true when there is something to save, false when there is more to do, nil when all is done.
 local HITS="lifetime_records_v1"
 local unwanted=setmetatable({},{__mode="k"})
 local function hits()
  local t=Hits and trackers()[HITS];local data=t and t.data;if type(data)~="table"then return nil end
  local done=tonumber(data[Hits.DONE])or 0;local at,top,stuck=nil,0,nil;local walked=0
  for _,run in ipairs(history(HITS))do local id=type(run)=="table"and tonumber(run.id)
   if id then top=math.max(top,id)
    if id>done then
     if failed[run]then stuck=math.min(stuck or id,id)
     elseif not unwanted[run]and (not at or id<at.id)then
      if Hits.wants(run)then at=run else unwanted[run]=true end
      walked=walked+1;if walked%32==0 then coroutine.yield()end
     end
    end
   end
  end
  if at then
   local id=at.id;current=at;read(at);local moved=Hits.fix(at,coroutine.yield);storage:release_details();current=nil
   unwanted[at]=true;if moved then data[Hits.OWED]=true end -- one that fails is passed by in D.step
   if not stuck then data[Hits.DONE]=id end
   held.hits=(held.hits or 0)+1;if held.hits>=BATCH[HITS]then held.hits=0;changed(HITS);return true end
   return false
  end
  local to=stuck and stuck-1 or top;local owed=data[Hits.OWED]
  if owed then data[Hits.OWED]=nil;data.history_policy_revision=(data.history_policy_revision or 0)+1;data.history_cache_rebuild_required=true end
  -- where no match needed reading, the place goes with the next save rather than asking for one
  if to>done then data[Hits.DONE]=to end
  if owed or (held.hits or 0)>0 then held.hits=0;changed(HITS);return true end
 end
 local function step()
  for _,key in ipairs(KEYS)do local n=0
   -- a retired field leaves the match wherever it is kept, its file or its line, whatever its stamp
   for _,run in ipairs(history(key))do if type(run)=="table"then local f,hit=in_file(run),false
    for _,k in ipairs(RETIRED)do if (f and f[k])or rawget(run,k)~=nil then run[k]=nil;hit=true end end
    if hit then n=n+1;if n>=BATCH[key]then break end end
   end end
   if n>0 then count.dropped=count.dropped+n;changed(key);return true end
  end
  local walked=0
  for _,key in ipairs(KEYS)do
   for _,run in ipairs(history(key))do
    local work;if type(run)=="table"and not failed[run]then if not settled[run]then work=need(run)end
     -- one held by a line from before the damage rules changed has its file read to work its figures out again
     if not work and storage:line_stale(run)then work="figures"end
    end
    local ok,moved=true,true
    if work=="line"then ok,moved=pcall(cut_line,run);if not ok then failed[run]=true end
     -- a long run of these is spread over frames
     if ok and not moved then settled[run]=true;work=nil;walked=walked+1;if walked%32==0 then coroutine.yield()end end
    elseif work=="figures"then current=run;ok=read(run)and pcall(storage.refresh_line,storage,run)or false;storage:release_details();current=nil;if ok then D.owed=true else failed[run]=true end
    elseif work then current=run;read(run)
     -- a match whose file cannot be read is passed by until the next launch, which tells the player about it
     ok=pcall(cut,run);storage:release_details();current=nil;if not ok then failed[run]=true end
    end
    if work then
     if ok then if work~="figures"then count.cut=count.cut+1 end;held[key]=(held[key]or 0)+1 end
     if (held[key]or 0)>=BATCH[key]then held[key]=0;changed(key);return true end
     return false
    end
   end
   if (held[key]or 0)>0 then held[key]=0;changed(key);return true end
  end
  local more=hits();if more~=nil then return more end
  D.done=true
  if log and count.dropped+count.cut>0 then log(count.dropped,count.cut)end
  return false
 end
 -- also called when the tidy has to wait part way through a batch
 function D.tell()if D.owed then D.owed=nil;if recounted then recounted()end end end
 local job
 -- one step; true when it left matches for the next save. D.busy while a file is part read or a long walk is part done, so the next step comes straight after
 function D.step()
  if D.done then return false end
  job=job or coroutine.create(step)
  local ok,more=coroutine.resume(job)
  if coroutine.status(job)=="suspended"then D.busy=true;return false end
  job,D.busy=nil,false
  if ok then if more then D.tell()end;return more end
  -- a file that fails to read fails its match alone
  if current then failed[current]=true;storage:release_details();current=nil;return false end
  error(more,0)
 end
 -- a read cut short is let go rather than held until the tidy can go on, and its match is read again from the start
 -- One the open panel has put in its place is the panel's, and stays
 function D.drop()if current and reading and storage.detail_file==reading then storage:release_details()end;job,D.busy,current=nil,false,nil end
 return D
end
