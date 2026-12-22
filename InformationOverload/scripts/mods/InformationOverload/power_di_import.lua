-- Import From Other Mods: reads the missions Power DI saved through the game's save system, one at a time over frames, and those Scores and
-- DOPAMINE saved as text files, and adds the finished ones to Match History, a mission more than one of them saved coming in once. A match
-- comes in only with the player's class, the result, their kills and their damage; a Scoreboard save of a mission only gives a DOPAMINE
-- match of it its squad.
-- Their files are only ever read, never written. Progress shows on the Settings row; finding nothing to import shows in I/O's own popup on Settings, the rest in the game's side notification, never in chat.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
-- the two popups that say there is nothing to import, a line each
local NOTICE={
 none={"No saves from Power DI, Scores or DOPAMINE found.","Their files belong in AppData\\Roaming\\Fatshark\\Darktide."},
 known={"Every completed mission from other mods is already imported."},
 memory={"Not enough memory is free to import from other mods.","Restart the game with fewer mods enabled to reduce the load."},
 thin={"Every save found has too little saved to import.","A match needs your class, the result, your kills and your damage."},
}
local SAID={
 done="The import from other mods is complete.",
 cancelled="The import from other mods was cancelled.",
 failed="The import from other mods failed.",
 none="None of the missions from other mods could be imported.",
 cancelled_part="The import from other mods was stopped, keeping the missions it had already saved.",
 failed_part="The import from other mods failed, keeping the missions it had already saved.",
}
-- files whose header said they could not fit, left out
function SAID.toobig(n)return n==1 and "1 mission was too big to load, so it was left out."or n.." missions were too big to load, so they were left out."end
-- saves without the player's class, the result, their kills or their damage, left out
function SAID.thin(n)return n==1 and "1 mission was left out, too little saved."or n.." missions were left out, too little saved."end
-- what the job may take of a frame, in ms
local BUDGET=3
-- a collector step, in KB of allocation it stands for: it starts at 64 and doubles or halves to keep a step near half a millisecond
local GC_FIRST,GC_MIN,GC_MAX=64,16,1024
-- Memory, in MB. The game gives Lua a fixed 1 GB however much the PC has, and a Power DI file loaded takes about twice what its header
-- says it unpacks to, so before each file the import makes room for it:
local CAP,MARGIN,LUA_PER_BYTE=1024,64,2
-- the last file is collected first once the heap is over the larger of where the import began plus HEADROOM and WAIT; below that any file fits
local HEADROOM,WAIT=64,550
-- the missions held are saved once the heap, collected, is BATCH over where it began or past CEILING, never fewer than LEAST at a time
local BATCH,CEILING,LEAST=256,600,20
-- over START when the import is asked for, it does not start unless the player chooses Try Anyway
local START=700
-- while a save or its commit runs, which make garbage without loading anything, the collector starts each cycle as the last ends
local PAUSE=100
local function heap()return collectgarbage("count")/1024 end
local DATE="^%d%d%d%d%-%d%d%-%d%d"
-- E holds what the main file owns: the tracker's data, the hub replay, the rebuild, the commit and the clock
return function(E)
 local J={SAID=SAID,NOTICE=NOTICE}
 local storage,Backup=E.storage,E.Backup
 local job,last,notice
 local function revision()local p=E.policy();return type(p)=="table"and p.revision or nil end
 -- a load given up mid-way is still polled until the game finishes it, then closed, before the next one starts
 local drain={}
 local Convert,Others
 local function convert()Convert=Convert or mod:io_dofile(base.."power_di_convert");return Convert end
 local function others()Others=Others or mod:io_dofile(base.."other_mods_convert");return Others end
 local function poll(token)
  local ok,p=pcall(SaveSystem.progress,token)
  if not ok then pcall(SaveSystem.close,token);return true end
  if p and p.done then pcall(SaveSystem.close,token);return true,p end
 end
 local function drain_step()for i=#drain,1,-1 do if poll(drain[i])then table.remove(drain,i)end end end
 -- once a mission's table is let go, the rest of each frame spent waiting on a load goes to the collector a step at a time, until two
 -- cycles end, the second begun after the table was let go, so the heap comes down steadily rather than in a burst; never a full collect
 local function sweep(active)
  if not active.owed then return end
  local n=active.gc_n or GC_FIRST
  while E.now()-active.slice<BUDGET do
   local t=E.now();local ended=collectgarbage("step",n);local took=E.now()-t
   active.gc_steps=active.gc_steps+1
   if took<.25 then n=math.min(n*2,GC_MAX)elseif took>.75 then n=math.max(math.floor(n/2),GC_MIN)end
   if ended then active.owed=active.owed-1;if active.owed<=0 then active.owed=nil;break end end
  end
  active.gc_n=n
 end
 -- inside the job's coroutine: one load in flight, polled once a frame; nil when the file is missing or unreadable
 local function load(active,name)
  while drain[1]do sweep(active);coroutine.yield()end
  local token=SaveSystem.auto_load(name);active.token=token
  while true do
   local done,p=poll(token)
   if done then active.token=nil;local data=p and not p.error and p.data;p=nil;return type(data)=="table"and data or nil end
   sweep(active);coroutine.yield()
  end
 end
 -- inside the job's coroutine: the collector stepped a frame at a time until the cycles owed have ended, or sooner once over() is false
 local function collect(active,over)while active.owed and (not over or over())do sweep(active);coroutine.yield()end end
 -- before each file: the last one collected while the heap is high, the missions held saved once they take too much, and a file whose
 -- header says it cannot fit even then left out; returns whether the file can be loaded. One such file took the game past the 1 GB on its own.
 local function make_room(active,id)
  local function high()return heap()>math.max(active.floor+HEADROOM,WAIT)end
  collect(active,high)
  -- a batch saved here leaves its own garbage, collected the same way before the file loads
  local mark=math.min(active.floor+BATCH,CEILING)
  if #active.runs>=LEAST and heap()>mark then collect(active);if heap()>mark then coroutine.yield("batch");collect(active,high)end end
  local unpacked=active.unpacked[id];if not unpacked then return true end
  local need=unpacked*LUA_PER_BYTE/1048576
  local function short()return need>CAP-MARGIN-heap()end
  if not short()then return true end
  active.owed=math.max(active.owed or 0,2);collect(active)
  -- a save frees only the missions held, so it is made only for a file that would fit at the heap the import began with
  if short()and #active.runs>0 and need<=CAP-MARGIN-active.floor then coroutine.yield("batch");collect(active)end
  return not short()
 end
 -- the Power DI missions left out for too little saved, kept for this version only, so one a later version converts better is offered again
 local THIN="powerdi_thin_v1"
 -- the Power DI sessions already imported, as a set of its own
 local function imported()local out={};local saved=storage:get(Backup.POWERDI)
  for id in pairs(type(saved)=="table"and type(saved.sessions)=="table"and saved.sessions or {})do out[id]=true end;return out end
 local function thin_set()local t=storage:get(THIN);return type(t)=="table"and t.version==mod.version and type(t.sessions)=="table"and t.sessions or {}end
 local function known_set(pause)
  local known=imported()
  -- and those the player deleted, a match of I/O's own included
  local gone=storage:get(Backup.POWERDI_DELETED)
  for id in pairs(type(gone)=="table"and type(gone.sessions)=="table"and gone.sessions or {})do known[id]=true end
  local function add(runs)for i,run in ipairs(runs or {})do if i%200==0 then pause()end
   local c=run.context;if type(c)=="table"and c.mission_instance~=nil then known[c.mission_instance]=true end
   if type(run.imported)=="table"and run.imported.session~=nil then known[run.imported.session]=true end
  end end
  add(E.data().run_history)
  -- a match only a backup holds comes back with its restore, so it is not imported again either
  for _,b in ipairs(storage.backups and storage:backups()or {})do pause();for _,id in ipairs(type(b.instances)=="table"and b.instances or {})do known[id]=true end end
  return known
 end
 -- the job's pause: inside its coroutine, a yield once the frame's share is spent
 local function pauser(active)return function()if E.now()-active.slice>=BUDGET then coroutine.yield()end end end
 -- a conversion runs in a coroutine of its own, so a fault in one is caught without a pcall the pauses would have to cross; each time it
 -- pauses, the job pauses too
 local function paced(pause,fn,...)
  local co=coroutine.create(fn)
  local ok,run,why=coroutine.resume(co,...)
  while ok and coroutine.status(co)~="dead"do pause();ok,run,why=coroutine.resume(co)end
  return ok,run,why
 end
 local function convert_one(active,data,danger)
  local opts={patch_fallback=others().UNKNOWN_PATCH,danger=danger,patch_group=active.patch_group}
  local ok,run,why=paced(active.pause,convert().run,data,opts,active.pause);data=nil
  if not ok then E.info("Power DI import: a mission could not be converted: %s",tostring(run));return nil end
  if type(run)~="table"then return nil,why end
  return run
 end
 -- another mod's save, the same way
 local function convert_other(active,e,text,squad)
  local O=others();local o={own=active.own and active.own[e.kind],class=e.class,patch=O.patch_at(active.patches,e.start),squad=squad,characters=active.characters}
  local ok,run,why=paced(active.pause,O.convert,e,text,o,active.pause);text=nil
  if not ok then E.info("Power DI import: a mission from %s could not be converted: %s",tostring(e.kind),tostring(run));return nil end
  if type(run)~="table"then return nil,why end
  return run
 end
 -- the other mods' saves found, each read only as far as its mission and players
 local function find(pause)
  local src=E.saves;if not (src and src.list and src.read)then return {}end
  local ok,list=pcall(src.list);pause()
  local O=others();local out={}
  for _,path in ipairs(ok and type(list)=="table"and list or {})do local kind,unix=O.kind(path)
   if kind then local okr,text=pcall(src.read,path,kind~="dopamine"and O.HEAD or O.DOPAMINE)
    local okh,e=pcall(O.head,kind,okr and text or nil,unix);if okh and e then e.path=path;out[#out+1]=e end;pause()end
  end
  return out
 end
 -- when the matches deleted for good began, as {time, map, won}; one deleted before those were kept has neither
 local function deleted_times(pause)
  local O=others();local out={};local gone=storage:get(Backup.DELETED);gone=type(gone)=="table"and gone or {}
  local missions=type(gone.missions)=="table"and gone.missions or {};local began=type(gone.began)=="table"and gone.began or {}
  for name,set in pairs(gone)do if name~="missions"and name~="began"and type(set)=="table"then for id,at in pairs(set)do local t=tonumber(began[tostring(name).."/"..tostring(id)])or O.time(type(at)=="string"and at:gsub("^%*","")or at)
   if t then local map,won=tostring(missions[tostring(name).."/"..tostring(id)]or ""):match("^(.-)|(%d)$");if won then won=won=="1"end
    out[#out+1]={t,map~=""and map or nil,won};if #out%200==0 then pause()end end end end end
  return out
 end
 -- the matches I/O has or had, by when they began, with their maps and results where known: the history, SoloPlay's, those only a backup
 -- holds, and those deleted for good
 local function held_times(pause)
  local O=others();local out={}
  for _,d in ipairs({E.data(),E.solo and E.solo()or nil})do for i,run in ipairs(d and d.run_history or {})do if i%200==0 then pause()end
   local c=type(run.context)=="table"and run.context or {};local t=O.began(run);if t then out[#out+1]={t,c.mission_name,run.victory==true}end end end
  for _,b in ipairs(storage.backups and storage:backups()or {})do for i,s in ipairs(type(b.times)=="table"and b.times or {})do if i%200==0 then pause()end
   local at,map,won=tostring(s):match("^(.-)|(.-)|(%d)$");local t=tonumber(at and at:match(" @(%d+)$"))or O.time(at);if t then out[#out+1]={t,map~=""and map or nil,won=="1"}end end end
  for _,d in ipairs(deleted_times(pause))do out[#out+1]=d end
  return out
 end
 -- whether a save holds enough to come in, converted once to see, paced as convert_other is
 local function enough(e,own,pause)
  local O=others();local text
  if e.kind~="dopamine"then local ok,t=pcall(E.saves.read,e.path,O.MAX);text=ok and t or nil;pause();if not text then return false end end
  local ok,run=paced(pause,O.convert,e,text,{own=own,class=e.class,patch=O.UNKNOWN_PATCH},pause);text=nil
  return ok and O.complete(run)
 end
 -- of the saves found, each mission not already held, as its copies that hold enough, richest first: none with a copy held under its own id,
 -- held by I/O at that time, or held from Power DI; one Power DI is bringing in names it as its twin, and comes in only if that one does not;
 -- a Scoreboard copy never comes in, and gives a DOPAMINE copy its squad. Returns them, whether any was held, the player's own account, and how
 -- many missions were left out for too little saved
 local function pick(found,known,pdi,coming,pause)
  -- each mod finds its own player apart, so another player's saves of one mod still come in as theirs when the game's account is only in another mod's
  local O=others();local acc=E.account and E.account();local own={}
  for _,k in ipairs({"scores","scoreboard"})do local part={};for _,e in ipairs(found)do if e.kind==k or e.kind=="dopamine"then part[#part+1]=e end end;own[k]=O.own(part,acc)end
  own.dopamine=own.scoreboard or own.scores or acc~=nil and tostring(acc)or nil
  local list={}
  for _,e in ipairs(found)do local mine=not e.players
   for _,p in ipairs(e.players or {})do if p.account==own[e.kind]then mine=true end end
   if mine and O.mission(e.map)then list[#list+1]=e end
  end
  local held_at=held_times(pause)
  for _,w in ipairs(pdi)do held_at[#held_at+1]=w end
  local todo,held,thin={},false,0
  for _,g in ipairs(O.groups(list))do pause();local skip=false
   for _,e in ipairs(g)do if known[e.id]then skip=true end end
   if not skip then for _,h in ipairs(held_at)do if O.held(g[1],h[1],h[2],h[3])then skip=true;break end end end
   if skip then held=true else
    -- a class a copy leaves out is taken from a copy that has it
    local class;for _,e in ipairs(g)do if e.kv and e.kv.archetype then class=class or e.kv.archetype end end
    for _,e in ipairs(g)do if not e.class and class and e.kind~="dopamine"then e.class=class end end
    local twin;for _,w in ipairs(coming)do if O.held(g[1],w[1],w[2],w[3])then twin=w[4];break end end
    local copies,board,saved={twin=twin},nil,false
    for _,e in ipairs(g)do if e.kind=="scoreboard"then board=board or e else saved=true;if enough(e,own[e.kind],pause)then copies[#copies+1]=e end end end
    for _,e in ipairs(copies)do if e.kind=="dopamine"then e.squad=board end end
    if copies[1]then todo[#todo+1]=copies elseif saved and not twin then thin=thin+1 end
   end
  end
  return todo,held,own,thin
 end
 local function main(active)
  local pause=active.pause
  local scan,starts
  if SaveSystem then local index=load(active,"power_di");scan=convert().scan(index)
   -- when each listed mission began, so a mission another mod saved too comes in from Power DI alone
   local s=type(index)=="table"and type(index.sessions)=="table"and index.sessions or {};starts={}
   for _,id in ipairs(type(scan)=="table"and scan.ids or {})do local e=s[id];local m=type(e)=="table"and type(e.mission)=="table"and e.mission.name
    if type(e)=="table"and tonumber(e.start_time)then starts[id]={tonumber(e.start_time),type(m)=="string"and m or nil,e.outcome=="won"}end end
   index=nil
  end
  if type(scan)~="table"or scan.missing then scan={ids={},incomplete=0}end
  local found=find(pause)
  if #scan.ids==0 and #found==0 then return "none"end
  -- a list was read, so an ending with nothing to commit can clear a mark to pick up; an unreadable list leaves it for the next press
  active.listed=true
  local known=known_set(pause)
  -- Power DI keeps its list long after a mission's own file is gone, so only missions whose file is still there are offered; where the
  -- folder cannot be looked at, each is offered and one with no file is just skipped
  local folder=E.save_folder and E.save_folder()
  -- and what each file weighs, for the result
  local sizes={};active.sizes=folder and sizes or nil
  -- and what each unpacks to, from the size its header gives: four bytes, low first, twelve in
  local unpacked={};active.unpacked=unpacked
  local function present(id)if not folder then return true end;pause();local f=folder(convert().file_name(id)..".sav")
   if f then local okh,head=pcall(f.read,f,16);local ok,n=pcall(f.seek,f,"end");f:close();n=ok and tonumber(n)or nil;sizes[id]=n
    -- trusted only from a header that is one: format 1, and the packed size it gives sixteen bytes short of the file
    if okh and type(head)=="string"and #head==16 and n then local function u32(i)local a,b,c,dd=head:byte(i,i+3);return a+b*256+c*65536+dd*16777216 end
     if u32(5)==1 and u32(9)+16==n then unpacked[id]=u32(13)end end
    return true end;return false end
  local thinned,was_thin=thin_set(),0
  local todo,held={},false;for i,id in ipairs(scan.ids)do if i%50==0 then pause()end;if known[id]then held=true elseif thinned[id]then was_thin=was_thin+1 elseif present(id)then todo[#todo+1]=id end end
  -- a Power DI mission another mod's copy of came in instead, on an earlier press, stays out, as does one whose match was deleted for good,
  -- which may have been such a copy
  local O=others();local copies={}
  for i,run in ipairs(E.data().run_history or {})do if i%200==0 then pause()end;local im=run.imported;local t=O.began(run)
   if t and type(im)=="table"and tonumber(im.stop)and O.source(im.session)~="power_di"then copies[#copies+1]={start=t,stop=tonumber(im.stop),map=type(run.context)=="table"and run.context.mission_name or nil,won=run.victory==true}end end
  -- a match deleted for good is known by when it began and its map and result; one deleted before those were kept only within SLACK after
  -- its start. One that began at the very second the Power DI mission did is that mission imported, which stays out or comes back by its
  -- session alone
  for _,d in ipairs(deleted_times(pause))do copies[#copies+1]={start=d[1],stop=d[1]+O.SLACK,map=d[2],won=d[3],deleted=true}end
  -- a match of I/O's own saved with no session id, as where the game gave none, is known only by when it began: a Power DI mission begun
  -- within SLACK of it, on its map and with its result, is that match
  local unnamed={}
  for _,d in ipairs({E.data(),E.solo and E.solo()or nil})do for i,run in ipairs(d and d.run_history or {})do if i%200==0 then pause()end
   local c=type(run.context)=="table"and run.context or {};local t=O.began(run)
   if t and run.imported==nil and (c.mission_instance==nil or c.mission_instance=="")then unnamed[#unnamed+1]={t,c.mission_name,run.victory==true}end end end
  local function own_match(w)
   for _,h in ipairs(unnamed)do if math.abs(w[1]-h[1])<=O.SLACK and (w[2]==nil or h[2]==nil or w[2]==h[2])and w[3]==h[3]then return true end end
   return false
  end
  local function dup_of(c,w)
   if not c.deleted then return O.held(c,w[1],w[2],w[3])end
   if c.start==math.floor(w[1])then return false end
   if c.won==nil then return w[1]>=c.start and w[1]<=c.stop end
   return O.held(c,w[1],c.map and w[2],w[3])
  end
  if (copies[1]or unnamed[1])and starts then local left={}
   for _,id in ipairs(todo)do pause();local w=starts[id];local dup=false
    if w then for _,c in ipairs(copies)do if dup_of(c,w)then dup=true;break end end end
    if w and not dup then dup=own_match(w)end
    if dup then held=true else left[#left+1]=id end
   end;todo=left
  end
  -- the Power DI missions held, which another mod's copy of gives way to, and those coming in, which it stands in for if they do not
  local pdi,coming={}, {};for _,id in ipairs(scan.ids)do local w=starts and starts[id];if w and known[id]then pdi[#pdi+1]=w end end
  for _,id in ipairs(todo)do local w=starts and starts[id];if w then coming[#coming+1]={w[1],w[2],w[3],id}end end
  local more,held_more,own,thin={},false,nil,0
  if #found>0 then more,held_more,own,thin=pick(found,known,pdi,coming,pause)end;found=nil;active.thin=thin>0 and thin or nil;thin=thin+was_thin
  -- nothing left to bring in: "already imported" only when some are, else too little saved in those found, else no files were found
  local nothing=(held or held_more)and "known"or thin>0 and "thin"or "none"
  if #todo==0 and #more==0 then return nothing end
  -- the unfinished ones are counted the same way, only those whose file is still there
  local m=0;if scan.unfinished then for i,id in ipairs(scan.unfinished)do if i%50==0 then pause()end;if present(id)then m=m+1 end end else m=scan.incomplete or 0 end
  local counts,alone={power_di=#todo>0 and #todo or nil},0;for _,g in ipairs(more)do if not g.twin then alone=alone+1;counts[g[1].kind]=(counts[g[1].kind]or 0)+1 end end
  if #todo==0 and alone==0 then return nothing end
  active.todo,active.n,active.m,active.counts=todo,#todo+alone,m,counts
  active.stage="confirm";repeat coroutine.yield()until active.go
  active.stage="run";active.i=0;active.runs={};active.floor=heap()
  active.own,active.patches=own,others().patches(E.data().run_history,pause)
  active.patch_group,active.characters=others().patch_groups(E.data().run_history,pause),others().characters(E.data().run_history,pause)
  local C=convert();local came={}
  for i,id in ipairs(todo)do pause()
   -- one Power DI table alive at a time: its cached reports go as it loads, and it is let go before the next load
   local data;if make_room(active,id)then data=load(active,C.file_name(id))else active.toobig=(active.toobig or 0)+1 end
   if data then C.drop_heavy(data)
    local info=type(data.info)=="table"and data.info or {}
    if info.session_id==id and (info.outcome=="won"or info.outcome=="lost")then
     local run=convert_one(active,data,scan.danger and scan.danger[id])
     if run and others().complete(run)then active.runs[#active.runs+1]=run;came[id]=true elseif run then active.thin=(active.thin or 0)+1;active.thin_ids=active.thin_ids or {};active.thin_ids[#active.thin_ids+1]=id end
    end
    info=nil;active.owed=2
   end
   data=nil;active.i=i
  end
  if active.thin_ids then local t={};for id in pairs(thin_set())do t[id]=true end;for _,id in ipairs(active.thin_ids)do t[id]=true end;storage:set(THIN,{version=mod.version,sessions=t})end
  -- then the other mods' saves, each read whole and let go once converted, the next copy tried where one cannot be; one whose Power DI
  -- twin came in gives way to it
  local j=#todo
  for _,g in ipairs(more)do pause()
   if not (g.twin and came[g.twin])then for _,e in ipairs(g)do
    if make_room(active,e.id)then
     local text,squad;if e.kind~="dopamine"then local ok,t=pcall(E.saves.read,e.path,others().MAX);text=ok and t or nil end
     if e.squad then local ok,t=pcall(E.saves.read,e.squad.path,others().MAX);squad=ok and t or nil end
     local bytes=text and #text or e.bytes
     local run=(text or e.kind=="dopamine")and convert_other(active,e,text,squad);text,squad=nil,nil
     if run and others().complete(run)then active.runs[#active.runs+1]=run;if active.sizes then active.sizes[e.id]=bytes end;break end
    end
   end end
   for _,e in ipairs(g)do e.kv=nil end
   if not g.twin then j=j+1 end;active.i=math.min(j,active.n)
  end
  return "save"
 end
 -- the highest number anything on this PC still holds, so a number is never given to two matches, and one nothing holds is given again
 local function floor_of(d)return Backup.top(storage,d,E.baseline and E.baseline())end
 local function when(run)local s=run.started_at;return type(s)=="string"and s:match(DATE)and s or nil end
 -- the imported matches take the next numbers in date order, then sit among the others by date, so streaks replay in the order the missions were played
 local function place(existing,fresh)
  local out,j={},1
  for _,run in ipairs(existing)do local at=when(run)
   while at and fresh[j]and when(fresh[j])and when(fresh[j])<at do out[#out+1]=fresh[j];j=j+1 end
   out[#out+1]=run
  end
  for k=j,#fresh do out[#out+1]=fresh[k]end
  return out
 end
 local function save(active)
  local pause=active.pause
  local d=active.base
  local seen=imported()
  for _,run in ipairs(d.run_history or {})do local c=run.context;if type(c)=="table"and c.mission_instance~=nil then seen[c.mission_instance]=true end end
  local fresh={}
  for _,run in ipairs(active.runs)do local id=run.imported and run.imported.session;if id~=nil and not seen[id]then seen[id]=true;fresh[#fresh+1]=run end end
  if #fresh==0 then return nil end
  -- what the imported missions' own files weigh, unknown when one could not be measured
  local bytes=active.sizes and 0;for _,run in ipairs(fresh)do local n=bytes and active.sizes[run.imported.session];bytes=n and bytes+n or nil end;active.pdi_bytes=bytes
  table.sort(fresh,function(a,b)local x,y=when(a)or "",when(b)or "";if x~=y then return x<y end;return tostring(a.imported.session)<tostring(b.imported.session)end)
  local top=floor_of(d);local sessions={}
  for i,run in ipairs(fresh)do run.id=top+i;E.trim(run);sessions[i]=run.imported.session;pause()end
  local copy={};for k,v in pairs(d)do copy[k]=v end
  copy.run_history=place(d.run_history or {},fresh);copy.run_sequence=top+#fresh;pause()
  local updated,baseline=E.rebuild(copy,pause)
  return updated,baseline,sessions
 end
 -- a mark to pick up counts only while the backup it names is still there for a later batch to add to
 local function live_mark()local saved=storage:get(Backup.POWERDI);local r=type(saved)=="table"and saved.resume
  if type(r)~="table"then return nil end
  return Backup.find(storage,"powerdi",function(added)return added[1]==r.first end)and r or nil end
 -- an import that ends with nothing more to commit no longer names a backup to pick up, so the next import makes its own
 local function settle_resume()
  local saved=storage:get(Backup.POWERDI)
  if type(saved)=="table"and saved.resume~=nil then storage:set(Backup.POWERDI,{sessions=saved.sessions})end
 end
 local function report(active,result)
  E.info("Power DI Import: %s, %d of %d missions converted, %d slices, longest slice %.1f ms, save/finalize %.1f ms over %d frames, longest of them %.1f ms, %d collector steps, elapsed %.1f ms",
   result,active.runs and #active.runs or 0,active.n or 0,active.slices,active.peak,active.fin,active.fin_frames,active.fin_peak,active.gc_steps,E.now()-active.started)
 end
 -- a frame's time on the job, the save's frames counted apart too
 local function spent(active,ms,finalize)
  active.slices=active.slices+1;active.peak=math.max(active.peak,ms)
  if finalize then active.fin=active.fin+ms;active.fin_frames=active.fin_frames+1;active.fin_peak=math.max(active.fin_peak,ms)end
 end
 -- whether the history in use grew from the one it saved, or else still holds any of the sessions it added
 local function stands(base,ids)
  if E.current(base)==E.data()then return true end
  local want={};for _,s in ipairs(ids or {})do want[s]=true end
  for _,run in ipairs(E.data().run_history or {})do local s=type(run.imported)=="table"and run.imported.session;if s~=nil and want[s]then return true end end
  return false
 end
 -- what the batches saved so far add up to, this one's added once it has saved
 local function tally(active,h)
  local t=active.saved or {ids={},pdi=0,io=0}
  local ids={};for _,s in ipairs(t.ids)do ids[#ids+1]=s end;for _,s in ipairs(active.ids or {})do ids[#ids+1]=s end
  local pdi=t.pdi and active.pdi_bytes and t.pdi+active.pdi_bytes or nil;local io=t.io and h.wrote and t.io+h.wrote or nil
  return {ids=ids,pdi=pdi,io=io,base=h.data}
 end
 -- what earlier batches saved, while it still stands: a Restore or Reset since has taken it back out
 local function kept(active)local t=active.saved;if t and t.ids[1]and stands(t.base,t.ids)then return t end end
 -- the row's result for what has been saved, while those matches stand
 local function result(t,base,active)if t and t.ids[1]then local counts={};for _,id in ipairs(t.ids)do local k=others().source(id);counts[k]=(counts[k]or 0)+1 end
  last={imported=#t.ids,ids=t.ids,base=base,pdi_bytes=t.pdi,io_bytes=t.io,toobig=active.toobig,thin=active.thin,counts=counts}end end
 -- the commit ended: saved, stopped before its catalog took it, or failed
 local function finish(active,h)
  if h.ok then
   -- a Restore or Reset that ran it out has taken the imports back out already; a match deleted meanwhile leaves them in
   local t=tally(active,h)
   if not stands(h.data,t.ids)then if job==active then job=nil end;return report(active,"complete, then taken out by a Restore or Reset")end
   -- a batch saved: the next one goes on from the history it saved, its backup the one the first batch made
   if active.more and job==active then
    -- the backup that now names this batch's missions, the first batch's or a new one made where that one had gone
    local ids=active.ids or {};local _,bk=Backup.find(storage,"powerdi",function(added)return ids[1]~=nil and added[#added]==ids[#ids]end)
    if bk then active.mark={made=bk.made,first=bk.powerdi[1]}end
    -- the save's garbage is collected before the next file loads, as each file's is
    active.saved=t;active.more=nil;active.commit=nil;active.again=nil;active.runs={};active.ids=nil;active.owed=2
    active.base,active.policy=h.data,revision();active.stage="run";active.co,active.main=active.main,nil
    report(active,"batch saved");return
   end
   -- a batch saved as the import was stopped keeps what is saved
   if active.more then report(active,"stopped after a batch");result(t,h.data,active);return E.notify(SAID.cancelled_part)end
   report(active,"complete");result(t,h.data,active);return E.notify(SAID.done)end
  -- what earlier batches saved stays, and the row says so
  local part=kept(active);if part then result(part,E.data(),active)end
  if h.job.abort then report(active,"cancelled");return E.notify(part and SAID.cancelled_part or SAID.cancelled)end
  report(active,"failed: "..tostring(h.err));return E.notify(part and SAID.failed_part or SAID.failed)
 end
 -- a commit under way asked to stop runs out at once: before its catalog commit what it set goes back, after it the import stands
 local function stop(active)
  local h=active.commit;local began=E.now()
  if not h.done and storage.job==h.job then storage:settle()end
  spent(active,E.now()-began,true);return finish(active,h)
 end
 local function cancel(said)
  local active=job;job=nil
  if active and active.token then drain[#drain+1]=active.token;active.token=nil end
  if active and active.commit then return stop(active)end
  -- once a batch has saved, those missions stay: the words say so and the row shows them
  local part=active and kept(active)
  if part then result(part,E.data(),active);said=said==SAID.failed and SAID.failed_part or said and SAID.cancelled_part end
  if said then E.notify(said)end
 end
 -- anyway: the player chose Try Anyway on the memory popup, so the memory check is passed by
 function J.request(anyway)
  if job then return false,"An import from other mods is already running."end
  if E.busy()then return false,"Finish the current mission and resolve any pending result first."end
  if E.counting and E.counting()then return false,E.counting()end
  if E.other and E.other()then return false,"A match history import is already running."end
  -- with saving off the import could only fail at its save, after every file was read and converted
  if storage.unavailable or not storage.hold then return false,"Import failed: saving is off."end
  local held=E.held and E.held();if held then return false,held end
  notice=nil
  -- only a heap already over the mark is collected in full to be sure, a single hitch on the press
  if not anyway and heap()>START then collectgarbage("collect")
   if heap()>START then notice="memory";return true end
  end
  job={stage="index",base=E.data(),policy=revision(),started=E.now(),slices=0,peak=0,fin=0,fin_frames=0,fin_peak=0,gc_steps=0};job.pause=pauser(job)
  -- an import cut short after a batch, by Abort, a mission or the game closing, is picked up into the backup its first batch made
  job.mark=live_mark()
  job.co=coroutine.create(main)
  return true
 end
 function J.confirm()
  local active=job;if not active or active.stage~="confirm"then return false end
  if E.busy()then cancel(SAID.cancelled);return false end
  -- it leaves the asking stage at once, so the Settings page drawn before the job's next step does not open the popup again
  active.go=true;active.stage="run";return true
 end
 function J.cancel()if job then cancel()end end
 -- the row's Abort: a running import stops at once and changes nothing; once its commit is under way it is left to finish
 function J.abort()local active=job;if not active or active.commit or (active.stage~="run"and active.stage~="save")then return false end;cancel(SAID.cancelled);return true end
 -- a fault in a frame's step goes to the log, and the import it stopped to the side notification
 function J.fault(err)E.info("Power DI import: %s",tostring(err));if job then cancel(SAID.failed)end end
 function J.busy()return job~=nil end
 -- an import cut short after a batch can be picked up, so the row's button says Resume
 function J.resumable()return live_mark()~=nil end
 function J.dismiss()notice=nil end
 -- the panel closing: an import still reading the list or waiting on its popup ends, as its popup can only open on Settings; one running goes on
 function J.leave()notice=nil;if job and (job.stage=="index"or job.stage=="confirm")then cancel()end end
 function J.status()
  local active=job
  if active then return {stage=active.stage,i=active.i or 0,n=active.n or 0,m=active.m or 0,held=active.commit~=nil,part=active.more or nil,resume=active.mark~=nil or nil,counts=active.counts}end
  if notice then return {stage="said",said=notice,lines=NOTICE[notice]}end
  -- the result shows while its matches are in the history in use, so a Restore or Reset since takes it away and a match deleted does not
  if last then if stands(last.base,last.ids)then last.base=E.data()else last=nil end end
  if last then return {stage="done",imported=last.imported,pdi_bytes=last.pdi_bytes,io_bytes=last.io_bytes,toobig=last.toobig,thin=last.thin,counts=last.counts}end
 end
 -- the commit, a held storage job stepped here a few milliseconds a frame; a mission, or the mod switched off, stops it
 local function commit_step(active)
  local h=active.commit
  if not h.done and storage.job==h.job then
   if not E.enabled()or E.busy()then job=nil;return stop(active)end
   active.slice=E.now()
   -- a Counting change stops it too, and the save starts again below
   if revision()~=active.policy then storage:settle()else storage:step(BUDGET/1000)end
   spent(active,E.now()-active.slice,true)
   if not h.done and storage.job==h.job then return end
  end
  -- stopped before its catalog took it, by a Counting change or another save: saved again while its history is still the one in use
  if not h.ok and h.job.abort and (active.again or 0)<3 then local cur=E.current(active.base)
   if E.enabled()and not E.busy()and cur==E.data()then active.again=(active.again or 0)+1;active.commit,active.co=nil,nil;active.base,active.policy=cur,revision();return end
  end
  -- a batch saved goes on from here; anything else ends the import
  if not (h.ok and active.more)then job=nil end;return finish(active,h)
 end
 local function step()
  local active=job;if not active then return end
  if active.commit then return commit_step(active)end
  if not E.enabled()or E.busy()then return cancel(SAID.cancelled)end
  -- the hub replay hands on the same matches recounted; anything else that replaced them (a Reset, Restore, Delete or Import) ends the import
  local cur=E.current(active.base)
  if cur~=E.data()then return cancel(SAID.cancelled)end
  if cur~=active.base or revision()~=active.policy then active.base,active.policy=cur,revision();if active.stage=="save"then active.co=nil end end
  if active.stage=="confirm"and not active.go then return end
  -- the save waits for the hub replay and for any save under way, so its commit can start as it ends
  if active.stage=="save"then
   if not E.idle()or storage.job then return end
   active.co=active.co or coroutine.create(save)
  end
  active.slice=E.now()
  local stage=active.stage
  local ok,a,b,c=coroutine.resume(active.co,active)
  spent(active,E.now()-active.slice,stage=="save")
  if not ok then E.info("Power DI import: %s",tostring(a));report(active,"failed");return cancel(SAID.failed)end
  -- a batch is ready: it is saved while the import waits, then the import goes on
  if stage=="run"and a=="batch"and coroutine.status(active.co)=="suspended"then active.main,active.co=active.co,nil;active.stage="save";active.more=true;return end
  if coroutine.status(active.co)~="dead"then return end
  if stage~="save"then
   if a=="save"then active.stage="save";active.co=nil;return end
   job=nil;if active.listed then settle_resume()end;if NOTICE[a]then notice=a;return end;return E.notify(SAID.failed)
  end
  active.co=nil
  -- the popup counted missions, so none brought in is a failure, not nothing found; after a batch has saved, the import is complete
  if a==nil and active.more then active.more=nil;active.runs={};active.co,active.main=active.main,nil;active.stage="run";return end
  if a==nil and kept(active)then job=nil;settle_resume();report(active,"complete");result(kept(active),E.data(),active);return E.notify(SAID.done)end
  -- nothing came in: when files were left out as too big, the notice says that rather than that none could be imported
  if a==nil then job=nil;settle_resume();report(active,"nothing loaded");return E.notify((active.toobig or 0)>0 and SAID.toobig(active.toobig)or (active.thin or 0)>0 and SAID.thin(active.thin)or SAID.none)end
  local known=imported()
  for _,id in ipairs(c)do known[id]=true end
  -- the backup, the history and the imported list in one commit, from the next frame on
  -- a later batch adds its missions to the first batch's backup, so one Restore takes the whole import back out; while batches are still to
  -- come the imported list names that backup by its first mission, so an import cut short is picked up into it
  local resume=active.more and (active.mark and {first=active.mark.first}or {first=c[1]})or nil
  active.sessions=#c;active.ids=c;active.commit=E.commit_begin(a,b,{sessions=c,known={sessions=known,resume=resume},extend=active.mark})
 end
 -- the collector's pace set as the import starts and given back the frame it ends
 local game_pause
 local function pace()
  -- only while a save or its commit runs, as the loads step the collector themselves and a constant pace slowed every file
  local saving=job and (job.stage=="save"or job.commit~=nil)
  if saving and not game_pause then game_pause=collectgarbage("setpause",PAUSE)elseif not saving and game_pause then collectgarbage("setpause",game_pause);game_pause=nil end
 end
 function J.step()drain_step();pace();step();pace()end
 -- the mod unloading mid-import gives the game its own collector pace back
 function J.release()if game_pause then collectgarbage("setpause",game_pause);game_pause=nil end end
 return J
end
