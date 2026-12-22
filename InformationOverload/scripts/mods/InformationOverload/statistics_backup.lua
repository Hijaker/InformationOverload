-- Reset moves the saved statistics into a backup and Restore brings backups back; each lands in one catalog commit, so a crash leaves it done or not done.
local B={}
B.KEYS={"lifetime_records_v1","solo_records_v1","psykhanium_logs_v1","history_baseline_v1","friend_summaries_v1"}
-- the Power DI sessions already imported, kept apart from the history so a deleted import stays deleted
B.POWERDI="powerdi_imported_v1"
-- the ones the player deleted from Match History, written by history_deletion.lua's D.remember
B.POWERDI_DELETED="powerdi_deleted_v1"
-- matches deleted for good from their own page, written by history_deletion.lua's D.forget
B.DELETED="history_deleted_v1"
-- SoloPlay's older matches moved into the main history, and a move part done, as solo_move.lua names them
B.SOLO_MOVED,B.SOLO_MOVING="solo_moved_v1","solo_moving_v1"
local SETS={lifetime="lifetime_records_v1",solo="solo_records_v1",logs="psykhanium_logs_v1",baseline="history_baseline_v1"}
local function count(d)local n=0;for _,run in ipairs(d and d.run_history or {})do if not run.hidden_contributions then n=n+1 end end;return n end
local function held(d)return d and (next(d.rows or {})or next(d.run_history or {}))and true or false end
local function empty(d)return not held(d)and not next(d and d.history_patch_carries or {})and not (d and d.history_damage_reset_after)end
-- Rows and tallies from before match history existed cannot be rebuilt from matches.
local function legacy(b)return b and (next(b.rows or {})or next(b.history_legacy_patches or {})or next(b.boss_tallies or {})or next(b.blo_global or {})or (b.run_sequence or 0)>0)and true or false end
-- no patch: Split Patch Records moves a match to another patch and it stays the same match
local function same(a,b)local x,y=a.context or {},b.context or {};return x.mission_instance==y.mission_instance and x.character==y.character and a.started_at==b.started_at end
local function store(storage,s)for k,key in pairs(SETS)do storage:set(key,s[k])end;storage:set("friend_summaries_v1",s.friends or {})end
-- the save before a reset or import may be the first into Loaded Data/, so its folders are made by one mkdir, not one at a time as it writes
local function prepare(storage)if storage.prepare_folders then storage:prepare_folders()end end
-- the missions a backup holds, by session, so a Power DI import can skip them without opening it
local function instances(d)local out={};for _,run in ipairs(d and d.run_history or {})do local c=run.context;if type(c)=="table"and c.mission_instance~=nil then out[#out+1]=c.mission_instance end end;return out end
-- and when each match began, its true time after an @ where it kept one, its map and result, so another mod's copy of one is skipped by time
local function times(...)local out={};for _,d in ipairs({...})do for _,run in ipairs(d and d.run_history or {})do local c=type(run.context)=="table"and run.context or {}
 if type(run.started_at)=="string"then local u=run.started_unix;out[#out+1]=run.started_at..(type(u)=="number"and u>0 and u<1e12 and string.format(" @%d",u)or "").."|"..tostring(c.mission_name or "").."|"..(run.victory==true and 1 or 0)end end end;return out end
local function day(s)local y,m,d=tostring(s or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)");return y and d.."/"..m.."/"..y or "an unknown day"end
function B.matches(n)return n==1 and "1 match"or tostring(n or 0).." matches"end
-- "the backup from 27/10/2026, 42 matches" or "all 3 backups", as those can hold the same matches
function B.describe(list,all)
 if all and #list>1 then return "all "..#list.." backups"end
 local b=list[#list]or {};return "the backup from "..day(b.made)..", "..B.matches(b.matches)
end
-- how many deleted matches restoring the latest of these backups, or all, brings back, each once: not one an import made that it also undoes,
-- and none when a backup does not say which missions its matches are, as then that cannot be told. Counted once per list, as Settings asks each time it draws
local counted_list=setmetatable({},{__mode="k"})
function B.undeleted(list,all)
 local seen=counted_list[list]or {};counted_list[list]=seen;local slot=all and "all"or "latest";if seen[slot]then return seen[slot]end
 local drop,ids,back,n={},{},{},0;local first=all and 1 or math.max(1,#list)
 for i=first,#list do for _,s in ipairs(list[i].powerdi or {})do drop[s]=true end;for _,id in ipairs(list[i].merged or {})do ids[id]=true end end
 for i=first,#list do local b=list[i];if type(b.deleted)=="table"and b.deleted[1]then local from
  if next(drop)then local e=b.entries and b.entries[SETS.lifetime];local h,inst=e and e.history or {},type(b.instances)=="table"and b.instances or {}
   if #h~=#inst then seen[slot]=0;return 0 end;from={};for j,desc in ipairs(h)do from[desc.id]=inst[j]end end
  for _,id in ipairs(b.deleted)do if not ids[id]and not (from and drop[from[id]])and not back[id]then back[id]=true;n=n+1 end end end end
 seen[slot]=n;return n
end
-- The highest match number anything on this PC still holds: the history, its patch carries, the baseline, a missing match file, and every
-- backup's history and imported numbers, or for a backup from before match history the numbers it used. An import numbers after it, so a number nothing holds any more is given again.
function B.top(storage,d,baseline)
 local n=tonumber(baseline and baseline.run_sequence)or 0
 local function up(id)n=math.max(n,tonumber(id)or 0)end
 for _,run in ipairs(d and d.run_history or {})do up(run.id);for _,id in ipairs(run.merged_segment_ids or {})do up(id)end end
 for _,c in ipairs(d and d.history_patch_carries or {})do up(c.after_run)end;up(d and d.history_damage_reset_after)
 local function lost(list)for _,r in ipairs(list or {})do if r.key==SETS.lifetime and r.match then up(r.id)end end end
 lost(storage.manifest and storage.manifest.missing);lost(storage.skipped)
 for _,b in ipairs(storage.backups and storage:backups()or {})do lost(b.missing);for _,id in ipairs(b.merged or {})do up(id)end
  local e=b.entries and b.entries[SETS.lifetime];for _,desc in ipairs(e and e.history or {})do up(desc.id)end
  if e and not e.history_present then up(b.seq and b.seq.lifetime)end
 end
 return n
end
-- The highest match number a backup used: the counters carry on from it, so a number is never reused.
function B.floor(storage,k)local n=0;for _,b in ipairs(storage.backups and storage:backups()or {})do n=math.max(n,b.seq and b.seq[k]or 0)end;return n end
function B.reset(storage,R,H,state,now)
 if not storage.stash then return nil,"Saving is off. Nothing reset."end
 store(storage,state);prepare(storage);if not storage:flush()then return nil,"Save failed. Nothing reset."end
 local seq={};for _,k in ipairs({"lifetime","solo","logs"})do seq[k]=math.max(state[k]and state[k].run_sequence or 0,B.floor(storage,k))end
 local out={lifetime=R.new(),solo=R.new(),logs=R.new()}
 for k,n in pairs(seq)do out[k].data.run_sequence=n;out[k].data.counted_entries=5;out[k].data.private_mode_v1=true end
 local life=out.lifetime.data;life.history_policy_revision=(state.lifetime.history_policy_revision or 0)+1
 -- Tracked Players are a setting, so they stay with the names given them, and the new revision has friend stats follow.
 life.friend_tracking=H.clone(state.lifetime.friend_tracking);life.friend_tracking_revision=(state.lifetime.friend_tracking_revision or 0)+1
 local baseline=H.baseline(life);baseline.run_sequence=0
 local kept=held(state.lifetime)or held(state.solo)or held(state.logs)or legacy(state.baseline)
 -- once the SoloPlay move is done, what SoloPlay's own history holds stays there, but for what a Restore has just brought back to move
 local mark=storage:get(B.SOLO_MOVED);if mark==nil then mark=storage.manifest and storage.manifest.entries[B.SOLO_MOVED]end
 local stay=type(mark)=="table"and state.solo and next(state.solo.run_history or {})and (type(mark.stay)=="table"and mark.stay or true)or nil
 storage:stash(B.KEYS,kept and {made=now,matches=count(state.lifetime)+count(state.solo),logs=count(state.logs),seq=seq,solo_stay=stay,instances=instances(state.lifetime),times=times(state.lifetime,state.solo)}or nil)
 store(storage,{lifetime=out.lifetime.data,solo=out.solo.data,logs=out.logs.data,baseline=baseline})
 if not storage:flush()then storage:unstage();store(storage,state);return nil,"Save failed. Nothing reset."end
 out.baseline=baseline;out.kept=kept;return out
end
-- An import keeps the history it adds to as a backup made in the same commit, naming what it brought in, so restoring it takes them back out:
-- a Power DI import its missions by session, Import I/O Match History its matches by number. Returns the highest number this PC has used.
-- keys: the histories saved first and counted; sets: what the backup keeps; say: what a failure adds; extra: what the change names
local function keep(storage,state,now,keys,sets,say,extra)
 if not storage.stash then return nil,"Saving is off."..say end
 for _,k in ipairs(keys)do storage:set(SETS[k],state[k])end;prepare(storage);if not storage:flush()then return nil,"Save failed."..say end
 local seq,n={},0;for _,k in ipairs(keys)do seq[k]=math.max(state[k].run_sequence or 0,B.floor(storage,k));n=n+count(state[k])end
 local info={made=now,matches=n,logs=0,seq=seq,instances=instances(state.lifetime),times=times(state[keys[1]],state[keys[2]])}
 for k,v in pairs(extra)do info[k]=v end
 -- a match left out this launch stays missing from the live history too, so a later launch still brings it back; only a Reset hands it over
 local lost,live={},{};for _,key in ipairs(sets)do live[key]=true end
 for _,list in ipairs({storage.manifest and storage.manifest.missing or {},storage.skipped or {}})do for _,r in ipairs(list)do if live[r.key]then lost[#lost+1]=r end end end
 storage:stash(sets,info);storage.staged_missing=lost[1]and lost or nil;return info,seq.lifetime
end
local function added(storage,state,now,field,list,n,say)return keep(storage,state,now,{"lifetime"},{SETS.lifetime,"friend_summaries_v1"},say or" Nothing imported.",{[field]=list,added=n})end
-- the backup whose list of the matches it added satisfies ok, the newest first: where it is among them, and the backup
function B.find(storage,field,ok)
 local list=storage.backups and storage:backups()or {}
 for i=#list,1,-1 do local b=list[i];if type(b)=="table"and type(b[field])=="table"and b[field][1]~=nil and ok(b[field],b)then return i,b end end
end
-- a batch after the first adds its numbers to the backup the first made, in its own commit, so one Restore undoes them all; nil when that
-- backup is gone, or is no longer the newest. anywhere: a Power DI import's may have newer ones after it, as a SoloPlay move's, and its
-- resume mark keeps no time made
local function extend(storage,mark,field,ids,anywhere,bump)
 if type(mark)~="table"then return nil end
 local list=storage.backups and storage:backups()or {}
 local at,last=B.find(storage,field,function(added,b)return added[1]==mark.first and (anywhere and mark.made==nil or b.made==mark.made)end)
 if not at or at<#list and not anywhere then return nil end
 local b={};for k,v in pairs(last)do b[k]=v end
 if bump and bump(b)==false then return nil end
 local all={};for _,id in ipairs(last[field])do all[#all+1]=id end;for _,id in ipairs(ids)do all[#all+1]=id end
 local out={};for i,x in ipairs(list)do out[i]=x end
 b[field]=all;out[at]=b;storage:stage(out,nil);return b
end
function B.import(storage,state,now,ids,n)return added(storage,state,now,"merged",ids,n)end
-- SoloPlay's older matches moving into the main history keep both histories as a backup in the same commit, naming the numbers they take,
-- so restoring it takes them back out and gives SoloPlay's own history back
function B.solo(storage,state,now,ids,n)local info,x=keep(storage,state,now,{"lifetime","solo"},{SETS.lifetime,SETS.solo},"",{merged=ids,solo_moved=n});return info,not info and x or nil end
-- moved in batches, each later batch joins the backup the first made, so one Restore undoes the whole move
function B.solo_more(storage,mark,ids,n)return extend(storage,mark,"merged",ids,false,function(b)if not b.solo_moved then return false end;b.solo_moved=b.solo_moved+n end)end
function B.powerdi(storage,state,now,sessions)return added(storage,state,now,"powerdi",sessions)end
-- a Power DI import saved in batches keeps the one backup its first batch made, each later batch joining it
function B.powerdi_more(storage,mark,sessions)return extend(storage,mark,"powerdi",sessions,true)end
-- deleting matches from Match History keeps the history they were in, so restoring it brings them back
function B.deleted(storage,state,now,ids,say)return added(storage,state,now,"deleted",ids,nil,say or" Nothing deleted.")end
local function imported(run,drop,ids)return drop and type(run.imported)=="table"and drop[run.imported.session]or ids and ids[run.id]or false end
-- Sets go oldest first, the current statistics last. Matches join by number; a dataset only one set holds anything of is taken whole, so a restore into an empty reset gives back exactly what was saved, and otherwise its statistics are rebuilt from every match.
-- drop names Power DI sessions and ids the numbers of matches Import I/O Match History added; those matches leave every set, and their statistics are rebuilt without them. Gives them too.
function B.merge(d,policy,sets,drop,ids,gone)
 local R,H=d.R,d.H;local now=sets[#sets];local out,undone={},{}
 -- a match deleted for good from the main history or SoloPlay's is the same match in the other by its start time, as a SoloPlay match moved
 -- across is; a Psykhanium log can share its session's start time with a match and is left to its own set
 local gone_at={};for set,list in pairs(type(gone)=="table"and gone or {})do if (set=="lifetime"or set=="solo")and type(list)=="table"then for _,at in pairs(list)do at=type(at)=="string"and at:gsub("^%*","");if at and at:match("^%d%d%d%d%-%d%d%-%d%d")then gone_at[at]=gone_at[at]or {};gone_at[at][set]=true end end end end
 local function elsewhere(k,at)local sets=(k=="lifetime"or k=="solo")and gone_at[at];if not sets then return false end;for set in pairs(sets)do if set~=k then return true end end;return false end
 for _,s in ipairs(sets)do if held(s.lifetime)and legacy(s.baseline)then
  assert(not out.baseline,"Backups clash. Nothing restored.");out.baseline=s.baseline
 end end
 out.baseline=out.baseline or now.baseline or {schema=R.schema or 1,rows={},run_sequence=0,history_legacy_patches={}}
 for _,k in ipairs({"lifetime","solo","logs"})do
  local full,seq,rev,history,seen={},0,0,{},{};local dropped=false
  -- a match in a set without a split another set holds, as from before it, goes to the patch the split gave its like
  local splits,at={},{};for _,s in ipairs(sets)do for _,e in ipairs(s[k]and s[k].history_patch_carries or {})do if type(e)=="table"and e.split then local n=tostring(e.old).."|"..tostring(e.new);at[n]=at[n]or #splits+1;splits[at[n]]=e end end end
  -- one whose file cannot be read or has lost a detail cannot be written again, so it stays under the patch its file has
  local function again(run,had)local was=run;for _,e in ipairs(splits)do if not had[tostring(e.old).."|"..tostring(e.new)]then run=d.split.again(run,e,d.older)end end
   if run~=was and d.movable and not d.movable(was)then return was end;return run end
  for _,s in ipairs(sets)do local x=s[k]
   if x then seq=math.max(seq,x.run_sequence or 0);rev=math.max(rev,x.history_policy_revision or 0)
    local had={};for _,e in ipairs(x.history_patch_carries or {})do had[tostring(e.old).."|"..tostring(e.new)]=true end
    for _,run in ipairs(x.run_history or {})do local id=run.id or 0;seq=math.max(seq,id);if splits[1]and d.split then run=again(run,had)end
     local lost=gone and type(gone[k])=="table"and gone[k][tostring(id)]
     if k=="lifetime"and imported(run,drop,ids)then dropped=true;undone[#undone+1]=run
     elseif (lost and (lost==tostring(run.started_at)or type(lost)=="string"and lost:sub(1,1)=="*"))or elsewhere(k,run.started_at)then dropped=true
     elseif seen[id]then assert(same(seen[id],run),"Two matches share #"..tostring(id)..". Nothing restored.")
      -- a later set moved it to another patch, so its later copy is the one kept
      if (run.context or {}).patch~=(seen[id].context or {}).patch then for i,h in ipairs(history)do if h==seen[id]then history[i]=run end end;seen[id]=run end
      -- and a clear time typed in since goes on the copy kept
      local t=run.completion_time;if type(t)=="table"and t.source=="manual"then seen[id].completion_time=t end
     else seen[id]=run;history[#history+1]=run end
    end
    if not empty(x)then full[#full+1]=x end
   end
  end
  -- by number, with imported and added matches among them by date, as the import placed them
  if d.I and d.I.order then d.I.order(history)else table.sort(history,function(a,b)return (a.id or 0)<(b.id or 0)end)end
  local data
  if (#full>1 or dropped)and k~="logs"then
   local source={schema=R.schema or 1,rows={},run_history=history,run_sequence=seq,record_credits={}};local carries,known,names={},{},{}
   -- a split's carry goes in before the first match the new patch holds now, which one brought back may be
   local function carry(c)return d.split and type(c)=="table"and c.split and d.split.place(c,history)or c end
   -- a set from before the private-game migration has it run on its own matches, once; the rest are not migrated again
   if R.migrate_private then for _,s in ipairs(sets)do local x=s[k];if x and not x.private_mode_v1 then R.migrate_private({run_history=x.run_history})end end;source.private_mode_v1=true end
   for _,s in ipairs(sets)do for id,by in pairs(R.record_credits and R.record_credits(s[k]and s[k].rows)or {})do source.record_credits[id]=by end end
   for _,s in ipairs(sets)do local x=s[k]or {}
    for _,c in ipairs(x.history_patch_carries or {})do c=carry(c);local id=tostring(c.old).."|"..tostring(c.new).."|"..tostring(c.after_run);if not known[id]then known[id]=true;carries[#carries+1]={c=c,i=#carries}end end
    if x.history_damage_reset_after then source.history_damage_reset_after=math.max(source.history_damage_reset_after or 0,x.history_damage_reset_after)end
    for id,name in pairs(x.character_names or {})do names[id]=name end
    if x.self_leave_pending~=nil then source.self_leave_pending=x.self_leave_pending end
   end
   table.sort(carries,function(a,b)local x,y=a.c.after_run or 0,b.c.after_run or 0;if x~=y then return x<y end;return a.i<b.i end)
   if next(names)then source.character_names=names end
   if carries[1]then source.history_patch_carries={};for i,e in ipairs(carries)do source.history_patch_carries[i]=e.c end end
   data=d.I.replay(R,H,d.M,source,policy,k=="lifetime"and out.baseline or nil,d.pause)
  else
   data={};for key,v in pairs(full[#full]or now[k]or {schema=R.schema or 1,rows={}})do data[key]=v end
   if k=="logs"then data.run_history=history end
  end
  data.run_sequence=seq;data.history_policy_revision=rev+1
  -- Tracked Players: a later set wins, so the current list keeps its own and gains the backups' others; an account key a match ties to a Steam id folds onto it, so a person is one entry.
  if k=="lifetime"then local ft,frev,ids={tracked={},aliases={}},0,{};local before,kept=0,{}
   for _,run in ipairs(history)do for _,set in ipairs({run.context and run.context.operative_roster or {},run.operative_clutches or {}})do for _,p in pairs(set)do if p.steam_id and p.account_id then ids["account:"..tostring(p.account_id)]=tostring(p.steam_id)end end end end
   for _,s in ipairs(sets)do local f=s.lifetime and s.lifetime.friend_tracking or {};frev=math.max(frev,s.lifetime and s.lifetime.friend_tracking_revision or 0)
    -- one in this set's baseline and gone from its list was untracked since, so an older set does not bring them back
    local was,is=s.baseline and s.baseline.friend_tracking and s.baseline.friend_tracking.tracked or {},{};for id in pairs(f.tracked or {})do is[ids[id]or id]=true end
    for id in pairs(was)do if not is[ids[id]or id]then ft.tracked[ids[id]or id]=nil end end
    -- a list carried on from the set before, its revision never lower, has everyone still tracked; one a reset cleared starts again
    local rev=s.lifetime and s.lifetime.friend_tracking_revision or 0
    -- those tracked before such a reset stay, as no later list ever held them to be untracked from
    if s.lifetime then
     if rev<before then for id in pairs(ft.tracked)do kept[id]=true end
     elseif type(f.tracked)=="table"then for id in pairs(ft.tracked)do if not is[id]and not kept[id]then ft.tracked[id]=nil end end end
     for id in pairs(is)do kept[id]=nil end;before=rev
    end
    for id,v in pairs(f.tracked or {})do ft.tracked[ids[id]or id]=v end;for id,v in pairs(f.aliases or {})do ft.aliases[ids[id]or id]=v end
   end
   if next(ft.tracked)or next(ft.aliases)or data.friend_tracking then data.friend_tracking=ft end;data.friend_tracking_revision=frev+1
  end
  out[k]=data
 end
 return out,undone
end
-- which of SoloPlay's own matches a Restore leaves there, by number, and whether any it brought back is still to move: those a backup from
-- before the move held move as they would have then; those the move left behind, or whose move is undone here, stay, as does one the main
-- history holds. sets go with the backups from first on, the current statistics last; mark is the move's
local function solo_stays(merged,sets,list,first,mark)
 local due,stay={},{}
 local function put(d,which)for _,run in ipairs(d and d.run_history or {})do if which==true then stay[run.id]=true else due[run.id]=true end end;for _,id in ipairs(type(which)=="table"and which or {})do stay[id]=true end end
 for i,s in ipairs(sets)do local b=list[first+i-1];if b then put(s.solo,b.solo_moved and true or b.solo_stay)else put(s.solo,mark.stay or true)end end
 local main={};for _,run in ipairs(merged.lifetime and merged.lifetime.run_history or {})do if run.started_at then main[run.started_at]=main[run.started_at]or {};table.insert(main[run.started_at],run)end end
 local out,left={},false
 for _,run in ipairs(merged.solo and merged.solo.run_history or {})do local id=run.id;local there=false
  for _,x in ipairs(type(run.started_at)=="string"and run.started_at:match("^%d%d%d%d%-%d%d%-%d%d")and main[run.started_at]or {})do if same(x,run)then there=true end end
  if due[id]and not stay[id]and not there then left=true else out[#out+1]=id end end
 return out,left
end
-- Restored backups leave the list; their missing match files go back on the missing list, so one that turns up again is read on the next launch.
-- B.gather puts the sets together, over frames when d.pause is given, and B.apply saves them; B.restore does both in one go.
function B.gather(storage,d,policy,state,all)
 local list=storage.backups and storage:backups()or {};assert(list[1],"No backups to restore.")
 local first=all and 1 or #list;local brought=0;local drop,ids
  local sets,carry={},{}
  for i=first,#list do if d.pause then d.pause()end;local values,lost=storage:backup_load(list[i]);brought=brought+(list[i].matches or 0)
   for _,id in ipairs(list[i].powerdi or {})do drop=drop or {};drop[id]=true end
   for _,id in ipairs(list[i].merged or {})do ids=ids or {};ids[id]=true end
   -- Lost lifetime records are rebuilt from the matches, so only a lifetime with match history can do without them.
   local life=(list[i].entries or {}).lifetime_records_v1
   for _,r in ipairs(lost)do assert(r.match or r.key=="lifetime_records_v1"and life and life.history_present,"Backup unreadable. Nothing restored.");if r.match then carry[#carry+1]=r end end
   for _,r in ipairs(list[i].missing or {})do carry[#carry+1]=r end
   local s={};for k,key in pairs(SETS)do s[k]=values[key]end;sets[#sets+1]=s
  end
  sets[#sets+1]=state
  local gone=storage:get(B.DELETED)
  d.movable=function(run)local ok=storage:rewritable(run,d.pause);if not ok then storage:tell_lost(getmetatable(run).io_file(),true)end;return ok end
  local merged,undone=B.merge(d,policy,sets,drop,ids,type(gone)=="table"and gone or nil)
 return {merged=merged,carry=carry,list=list,first=first,brought=brought,drop=drop,state=state,undone=undone,sets=sets}
end
function B.restore(storage,d,policy,state,all)
 local ok,plan=pcall(B.gather,storage,d,policy,state,all)
 if not ok then return nil,(tostring(plan):gsub("^.-:%d+: ",""))end
 return B.apply(storage,plan)
end
function B.apply(storage,plan)
 local merged,carry,list,first,brought,drop,state=plan.merged,plan.carry,plan.list,plan.first,plan.brought,plan.drop,plan.state
 local keep={};for i=1,first-1 do keep[i]=list[i]end
 storage:stage(keep,carry[1]and carry or nil);store(storage,merged)
 -- a SoloPlay move cut short between its batches ends with a restore of its own backup, so what that puts back in SoloPlay's own history
 -- stays there; any other restore leaves it to go on
 local moving=storage:get(B.SOLO_MOVING);local own=false
 -- its mark listed but unreadable this launch, any backup of a move restored is taken for its own, or the move would undo this restore later
 local blind=moving==nil and storage.manifest and storage.manifest.entries[B.SOLO_MOVING]~=nil and not storage.dirty[B.SOLO_MOVING]
 for i=first,#list do local b=list[i]
  if b.solo_moved and (blind or type(moving)=="table"and b.made==moving.made and type(b.merged)=="table"and b.merged[1]==moving.first)then own=true;if blind then moving={moved=b.solo_moved}end end end
 if not own then moving=nil end
 local ended=moving~=nil and storage:get(B.SOLO_MOVED)==nil and {moved=moving.moved or 0}or nil;local marked=storage:get(B.SOLO_MOVED)
 if moving~=nil then storage:set(B.SOLO_MOVING,nil)end;if ended then storage:set(B.SOLO_MOVED,ended)end
 -- and once the move is done, SoloPlay matches a backup from before it brings back are left to move, the mark naming those that stay
 local mark,remark=ended or marked,false
 if type(mark)=="table"and plan.sets then local stay,due=solo_stays(merged,plan.sets,list,first,mark);if due or mark.stay then remark=true;storage:set(B.SOLO_MOVED,{moved=mark.moved,stay=due and stay or nil})end end
 -- the missions taken back out are forgotten as imported, so the next Power DI import brings them in again
 local known=storage:get(B.POWERDI)
 if drop and type(known)=="table"then local left={};for id in pairs(known.sessions or {})do if not drop[id]then left[id]=true end end;storage:set(B.POWERDI,{sessions=left})end
 -- and one the player deleted is no longer remembered as deleted when the import that brought it is undone or the restore brings it back
 local gone=storage:get(B.POWERDI_DELETED);local ungone=false
 if type(gone)=="table"and type(gone.sessions)=="table"then
  local back={};for _,runs in ipairs({merged.lifetime and merged.lifetime.run_history or {},plan.undone or {}})do for _,run in ipairs(runs)do local c=run.context
   if type(run.imported)=="table"and run.imported.session~=nil then back[run.imported.session]=true end;if type(c)=="table"and c.mission_instance~=nil then back[c.mission_instance]=true end end end
  local left={};for id in pairs(gone.sessions)do if (drop and drop[id])or back[id]then ungone=true else left[id]=true end end;if ungone then storage:set(B.POWERDI_DELETED,{sessions=left})end
 end
 -- the same for the start times of matches deleted with a backup; those deleted for good keep theirs
 local times_gone=storage:get(B.DELETED);local untimed=false
 if type(times_gone)=="table"and type(times_gone.deleted)=="table"then local at,left,missions,began={},{},{},{}
  for _,runs in ipairs({merged.lifetime and merged.lifetime.run_history or {},plan.undone or {}})do for _,run in ipairs(runs)do local t=run.started_at;if type(t)=="string"and t:match("^%d%d%d%d%-%d%d%-%d%d")then at[t]=true end end end
  for key,v in pairs(type(times_gone.missions)=="table"and times_gone.missions or {})do missions[key]=v end
  for key,v in pairs(type(times_gone.began)=="table"and times_gone.began or {})do began[key]=v end
  for id,t in pairs(times_gone.deleted)do if at[(tostring(t):gsub("^%*",""))]then untimed=true;missions["deleted/"..tostring(id)]=nil;began["deleted/"..tostring(id)]=nil else left[id]=t end end
  if untimed then local out={};for key,v in pairs(times_gone)do out[key]=v end;out.deleted=left;if times_gone.missions then out.missions=missions end;if times_gone.began then out.began=began end;storage:set(B.DELETED,out)end
 end
 if not storage:flush()then storage:unstage();store(storage,state);if untimed then storage:set(B.DELETED,times_gone)end;if drop and type(known)=="table"then storage:set(B.POWERDI,known)end;if ungone then storage:set(B.POWERDI_DELETED,gone)end
  if blind then storage.values[B.SOLO_MOVING]=nil;storage.dirty[B.SOLO_MOVING]=nil elseif moving~=nil then storage:set(B.SOLO_MOVING,moving)end;if ended or remark then storage:set(B.SOLO_MOVED,marked)end;return nil,"Save failed. Nothing restored."end
 return merged,brought
end
-- A Power DI import only a backup held goes with it, so the next import brings it in again; one the player deleted from the history stays deleted.
function B.delete(storage,history)
 if not (storage.backups and storage:backups()[1])then return nil,"No backups to delete."end
 -- a held import still saving is settled first, so its own undo has put the imported list back before it is read here
 if storage.settle then storage:settle()end
 local known=storage:get(B.POWERDI);local changed=false
 if type(known)=="table"and type(known.sessions)=="table"then
  local gone=storage:get(B.POWERDI_DELETED);local here,held,left={},{},{}
  for id in pairs(type(gone)=="table"and type(gone.sessions)=="table"and gone.sessions or {})do here[id]=true end
  for _,run in ipairs(history or {})do if type(run.imported)=="table"and run.imported.session~=nil then here[run.imported.session]=true end end
  for _,b in ipairs(storage:backups())do for _,id in ipairs(b.instances or {})do held[id]=true end end
  for id in pairs(known.sessions)do if held[id]and not here[id]then changed=true else left[id]=true end end
  if changed then storage:set(B.POWERDI,{sessions=left})end
 end
 if not storage:delete_backups()then if changed then storage:set(B.POWERDI,known)end;return nil,"Save failed. Backups kept."end
 return true
end
return B
