local I={}
local DATE="^%d%d%d%d%-%d%d%-%d%d"
local function when(run)local s=run.started_at;return type(s)=="string"and s:match(DATE)and s or nil end
-- a match brought in from Power DI, added by Import I/O Match History or moved in from SoloPlay's own history takes a number after this
-- PC's own but sits among them by date
function I.placed(run)return type(run.imported)=="table"or run.import_added==true end
-- Matches go in number order, except those placed by date, so streaks replay in the order matches were played.
function I.order(history)
 local own,imported={},{}
 for _,run in ipairs(history)do if I.placed(run)then imported[#imported+1]=run else own[#own+1]=run end end
 table.sort(own,function(a,b)return (a.id or 0)<(b.id or 0)end)
 table.sort(imported,function(a,b)local x,y=when(a)or "~",when(b)or "~";if x~=y then return x<y end;return (a.id or 0)<(b.id or 0)end)
 local out,j={},1
 for _,run in ipairs(own)do local at=when(run)
  while at and imported[j]and when(imported[j])and when(imported[j])<at do out[#out+1]=imported[j];j=j+1 end
  out[#out+1]=run
 end
 for k=j,#imported do out[#out+1]=imported[k]end
 for i,run in ipairs(out)do history[i]=run end
 return history
end
-- the note an import's result ends with for the files it passed by
function I.left_out(n,copies)
 local out=(not n or n<1)and ""or n==1 and " 1 file was not a saved match and was left out."or " "..n.." files were not saved matches and were left out."
 if copies and copies>0 then out=out..(copies==1 and " 1 file was a different copy of the same match and was left out."or " "..copies.." files were different copies of the same matches and were left out.")end
 return out
end
-- a match number I/O could have given: far past it, one more is the same number again
local function number(id)return type(id)=="number"and id>0 and id<1e9 and id%1==0 end
local function numbers(list)if type(list)~="table"then return list==nil end;for _,id in pairs(list)do if not number(id)then return false end end;return true end
local Counting
-- what the pages and the statistics go through as tables, the fields a match keeps in its file too
local TABLES={"contributions","damage","team_damage","party_records","combat_timeline","attribution","measurements","class_events","support","trial","hyper_critical","performance","all_departures","departure_events","barrel_pops","pickup_pairs","friendly_fire_pairs","enemy_lethality","failed"}
local function sound(run)
 for _,k in ipairs(TABLES)do if run[k]and type(run[k])~="table"then return false end end
 if not Counting then local P="InformationOverload/scripts/mods/InformationOverload/match_counting";local mod=type(get_mod)=="function"and get_mod("information_overload")or nil;Counting=mod and type(mod.io_dofile)=="function"and mod:io_dofile(P)or dofile(P..".lua")end
 return Counting.sound(run)
end
-- a decoded file that is a match of Match History; the Psykhanium keeps a history of its own, a Psykhanium trial Match History keeps
-- hidden is its own, and a SoloPlay match comes in as the private game it now is
local function is_match(run)
 if type(run)~="table"or not number(run.id)or not numbers(run.merged_segment_ids)then return false end
 local c=run.context
 if not(type(c)=="table"and (c.mode=="havoc"or c.mode=="non-havoc"or c.mode=="expedition"or c.mode=="mortis")and type(c.patch)=="string"and type(c.class)=="string"and sound(run))then return false end
 return not c.psykhanium_log and not c.training_history_test and (c.difficulty~="psykhanium"or run.hidden_contributions)and true or false
end
-- the matches in the Import folder, and how many files there were no saved matches: a copied patch folder's records, lines and
-- Psykhanium logs, and a file that cannot be read, are passed by. Copies of one match are told by its number, character, class, mission
-- and start, so two matches that share a number, as SoloPlay's own history and another PC's do, both come in: the later one in file
-- order takes a number after the folder's highest, and a joined mission's list of parts follows the part that is its own. Of two different
-- copies of one match at one revision the first is kept; how many others there were comes last.
function I.read(storage,pause)
 assert(not storage.unavailable and storage.a,"Import failed: saving is off.");assert(storage.a.list,"Local folder scanning is unavailable.")
 -- a copied match_history folder also holds its patch's files of lines, which are no matches
 local files={};for _,path in ipairs(storage.a.list("Import/"))do if not ("/"..path):match("[/\\]lines%-%d+%.json$")then files[#files+1]=path end end;table.sort(files)
 local byid,order={},{};local count,left,copies=0,0,0
 local function same(run)local c=run.context;return table.concat({tostring(run.id),tostring(c.character),tostring(c.class),tostring(c.mission_instance),tostring(run.started_at)},"|")end
 for _,path in ipairs(files)do
  if pause then pause()end
  -- spread over frames, a big file is read, decoded and unpacked over several slices, outside any pcall a pause cannot leave
  local read,full=true,nil
  if pause and storage.read_sliced then full=storage:read_sliced(path,pause,true);read=full~=false end
  if read and full==nil then read,full=pcall(storage.read,storage,path)end
  local run=read and is_match(full)and full
  if run and storage.history_load then local ok,v=pcall(storage.history_load,storage,{file=path},full);run=ok and (v or full)end
  if not run then left=left+1 else
  local key=same(run);local old=byid[key]
  if not old then count=count+1;order[#order+1]=key end
  -- Native match filenames sort by monotonically increasing snapshot revision.
  local revision=tonumber(path:match("%-(%d+)%.json$"))
  if old and not (revision and old.revision and revision~=old.revision)and not (storage.equal and storage.equal(old.run,run))then copies=copies+1 end
  if not old or revision and (not old.revision or revision>old.revision)then byid[key]={run=run,path=path,revision=revision}end
 end end
 if count==0 then error(left>0 and "The Import folder holds no saved matches."..I.left_out(left)or "No files in the Import folder.",0)end
 local history,first,top,moved={},{},0,nil
 for _,key in ipairs(order)do local run=byid[key].run;history[#history+1]=run;top=math.max(top,run.id);for _,id in ipairs(run.merged_segment_ids or {})do top=math.max(top,id)end end
 local function mission(run)local c=run.context;return tostring(c.character).."|"..tostring(c.class).."|"..tostring(c.mission_instance)end
 -- a joined mission still holding its last part from before the join keeps that part's number for it, as the list of parts names it
 for _,run in ipairs(history)do local old=first[run.id]
  if old then moved=moved or {};if old.merged_segment_ids and not run.merged_segment_ids and mission(old)==mission(run)then first[run.id],run=run,old end;moved[#moved+1]=run
  else first[run.id]=run end end
 if moved then
  -- the new number of each match moved, and for a joined mission's parts by the old number and the mission
  local new,to={},{}
  for _,run in ipairs(moved)do top=top+1;new[run]=top;local k=run.id.."|"..mission(run);to[k]=to[k]or top end
  for _,run in ipairs(history)do local m=mission(run)
   if run.merged_segment_ids then local ids={}
    for i,id in ipairs(run.merged_segment_ids)do local kept=first[id];ids[i]=not (kept and mission(kept)==m)and to[tostring(id).."|"..m]or id end
    run.merged_segment_ids=ids
   end
  end
  for _,run in ipairs(moved)do run.id=new[run]end
 end
 -- a joined mission's part no longer in the folder may have the number of another PC's match, so its number in the list moves
 local at={};for _,run in ipairs(history)do at[run.id]=run end
 for _,run in ipairs(history)do local ids
  for i,id in ipairs(run.merged_segment_ids or {})do local other=at[id]
   if other and mission(other)~=mission(run)then if not ids then ids={};for j,x in ipairs(run.merged_segment_ids)do ids[j]=x end end;top=top+1;ids[i]=top end end
  if ids then run.merged_segment_ids=ids end
 end
 return I.order(history),left,copies
end
-- the folder's matches without those the statistics cannot be counted from, as a damaged file's, each tried on its own and then the parts of
-- one mission joined, and how many were left out. Every Counting switch is taken as on, so none fails when one is turned on later
function I.sift(R,H,M,folder,pause)
 local left,out,parts=0,{},{}
 local function count(list)H.rebuild(R,{schema=R.schema or 1,rows={},run_sequence=0,history_legacy_patches={}},{run_history=list,run_sequence=0,private_mode_v1=true},{},true)end
 local function join(list)M.coalesce({run_history=list});count(list)end
 for _,run in ipairs(folder)do if pause then pause()end
  if pcall(count,{run})then out[#out+1]=run
   local c=run.context;if M and type(c.mission_instance)=="string"and c.mission_instance~=""then local k=table.concat({c.mission_instance,tostring(c.character),c.class,c.patch},"|");parts[k]=parts[k]or {};table.insert(parts[k],run)end
  else left=left+1 end
 end
 local bad;for _,list in pairs(parts)do if list[2]then if pause then pause()end
  local copy={};for i,run in ipairs(list)do copy[i]=run end
  if not pcall(join,copy)then bad=bad or {};for _,run in ipairs(list)do bad[run]=true;left=left+1 end end end end
 if bad then local kept={};for _,run in ipairs(out)do if not bad[run]then kept[#kept+1]=run end end;out=kept end
 return out,left
end
-- checked keeps how far the biggest hits were put right, where no match is added
function I.rebuild(R,H,data,policy,M,legacy,pause,checked)
 local source={schema=R.schema or 1,rows={},run_history=data.run_history or {},run_sequence=data.run_sequence or 0,friend_tracking=H.clone(data.friend_tracking),friend_tracking_revision=data.friend_tracking_revision,history_policy_revision=(data.history_policy_revision or 0)+1,character_names=H.clone(data.character_names),private_mode_v1=data.private_mode_v1}
 for _,run in ipairs(source.run_history)do source.run_sequence=math.max(source.run_sequence,run.id or 0)end
 -- new stats groups, the old damage reset and a pending leave are placed by this PC's match numbers, so they are carried
 for _,k in ipairs({"history_patch_carries","history_damage_reset_after","self_leave_pending"})do source[k]=H.clone(data[k])end
 if checked then source.single_hits_checked=data.single_hits_checked end
 local rows={};for _,run in ipairs(source.run_history)do rows[#rows+1]=run end;source.run_history=rows
 source.record_credits=R.record_credits and R.record_credits(data.rows)
 return I.replay(R,H,M,source,policy,H.legacy(R,legacy),pause)
end
-- Rebuilds a source from its own matches; Rebuild, Import and Restore pass the baseline of statistics from before match history.
function I.replay(R,H,M,source,policy,baseline,pause)
 local rows=source.run_history
 local absorbed={};for _,run in ipairs(rows)do for _,id in ipairs(run.merged_segment_ids or {})do if id~=run.id then absorbed[id]=true end end end
 local keep={};for _,run in ipairs(rows)do if not absorbed[run.id]then keep[#keep+1]=run end end;source.run_history=keep
 if M then M.coalesce(source,pause)end
 baseline=baseline or {schema=R.schema or 1,rows={},run_sequence=0,history_legacy_patches={}}
 local rebuilt=H.rebuild(R,baseline,source,policy,true,pause);return rebuilt,baseline
end
-- The folder's matches with each there once: two PCs that shared their matches hold one under two numbers, told by its character, start and
-- mission, never by the mission alone, as a rejoin's parts share that. The joined copy is kept over one of its parts, and one I/O recorded
-- over one from another mod. One with no mission or start saved is left alone. A copy left out takes its own parts with it, and where the joined one is kept, the other parts it is made of.
function I.once(list,key)
 local inner={};for _,run in ipairs(list)do for _,id in ipairs(run.merged_segment_ids or {})do if id~=run.id then inner[id]=true end end end
 local function rank(run)return #(run.merged_segment_ids or {1})*2+(type(run.imported)=="table"and 0 or 1)end
 local best,alone,gone={},{},{}
 local function drop(run,kept)
  local keep={[kept.id]=true};for _,id in ipairs(kept.merged_segment_ids or {})do keep[id]=true end
  gone[run.id]=true;for _,id in ipairs(run.merged_segment_ids or {})do if not keep[id]then gone[id]=true end end
 end
 local function mission(run)local c=run.context;return c.mission_instance~=nil and c.mission_instance~=""and table.concat({tostring(c.character),tostring(c.class),tostring(c.mission_instance)},"|")end
 for _,run in ipairs(list)do if not inner[run.id]and not run.hidden_contributions and run.context.character~=nil and mission(run)and when(run)then
  local k=key(run);local old=best[k]
  -- one part left and one finished are two parts, however close their starts
  local parts=old and not old.merged_segment_ids and not run.merged_segment_ids and (old.interrupted==true)~=(run.interrupted==true)
  if not old then best[k]=run elseif parts then elseif rank(run)>rank(old)then best[k]=run;drop(old,run)else drop(run,old)end
  if not run.merged_segment_ids then local m=mission(run);alone[m]=alone[m]or {};table.insert(alone[m],run)end
 end end
 for _,run in pairs(best)do local parts=run.merged_segment_ids and alone[mission(run)]
  if parts and #parts==#run.merged_segment_ids then local first=false;for _,p in ipairs(parts)do first=first or when(p)==when(run)end
   if first then for _,p in ipairs(parts)do drop(p,run)end end end
 end
 if not next(gone)then return list end
 local out={};for _,run in ipairs(list)do if not gone[run.id]then out[#out+1]=run end end;return out
end
-- Import I/O Match History keeps every match on this PC and adds the folder's new ones, numbered after this PC's and placed among them by date.
-- A match this PC knows, in its history, a backup or SoloPlay's own (also), is left out, as is one of a mission it holds and one deleted for
-- good; a mission's other parts go with it, as Delete Match takes them. What is left keeps its numbers unless one is at or below the highest
-- this PC has used, a missing match file's included; then all are numbered after it.
-- Gives the history with them, the numbers it added, a merged match's parts included, and how many matches Match History shows that is; nil when none are new.
function I.merge(storage,history,current,seq,pause,also)
 local KEY="lifetime_records_v1";local floor,known,unread,missions=seq or 0,{},{},{}
 local function top(id)floor=math.max(floor,tonumber(id)or 0)end
 -- no patch in a match's identity, so one Split Patch Records moved is still the match an import holds under the old patch
local function key(run)local c=run.context or {};return table.concat({tostring(c.character),tostring(run.started_at),tostring(c.mission_instance)},"|")end
 local function mission(run)local c=run.context or {};if type(c.mission_instance)=="string"and c.mission_instance~=""then return table.concat({c.mission_instance,tostring(c.character),tostring(c.class)},"|")end end
 local function know(id,run)id=tonumber(id);if not id then return end;local k=key(run);known[k]=known[k]or {};table.insert(known[k],id);local mk=mission(run);if mk then missions[mk]=true end end
 local function lost(list)for _,r in ipairs(list or {})do if r.key==KEY and r.match then top(r.id)end end end
 for _,run in ipairs(current or {})do top(run.id);know(run.id,run)end
 local elsewhere={};for _,run in ipairs(also or {})do elsewhere[key(run)]=true;local mk=mission(run);if mk then missions[mk]=true end end
 lost(storage.manifest and storage.manifest.missing);lost(storage.skipped)
 for _,b in ipairs(storage.backups and storage:backups()or {})do lost(b.missing)
  local entry=b.entries and b.entries[KEY];if entry and not entry.history_present then top(b.seq and b.seq.lifetime)end
  for _,desc in ipairs(entry and entry.history or {})do top(desc.id);local p=tostring(desc.patch);unread[p]=unread[p]or {};table.insert(unread[p],desc)end
 end
 -- a backup's match files are read only for a match the history does not hold, and only those of its patch, a hotfix's included as an import
 -- may have moved it to this PC's own, so their missions are known too
 local function find(run)local k=key(run)
  if not known[k]then local want,like={["nil"]=true},{};for _,v in ipairs({tostring((run.context or {}).patch),tostring(run.game_version)})do want[v]=true;like[v:match("^%d+%.%d+")or v]=true end
   for p,list in pairs(unread)do if want[p]or like[p:match("^%d+%.%d+")or p]then
    for _,desc in ipairs(list)do if pause then pause()end;local ok,v=pcall(storage.read,storage,desc.file);if ok and type(v)=="table"then know(desc.id,v)end end;unread[p]=nil
   end end end
  return known[k]or {}
 end
 -- deleted for good from the main history or SoloPlay's, by its start time, as its number may be another PC's; and by its mission or
 -- Power DI session, as Match History's Delete remembers them
 local function get(name)local v=storage.get and storage:get(name);return type(v)=="table"and v or {}end
 local deleted={}
 for name,set in pairs(get("history_deleted_v1"))do if name~="logs"and name~="missions"and type(set)=="table"then for _,at in pairs(set)do at=type(at)=="string"and at:gsub("^%*","");if at and at:match(DATE)then deleted[at]=true end end end end
 local sessions=get("powerdi_deleted_v1").sessions;sessions=type(sessions)=="table"and sessions or {}
 local function held(run)local timed=type(run.started_at)=="string"and run.started_at~="Time unavailable"
  local c,i=run.context or {},run.imported
  if elsewhere[key(run)]or timed and deleted[run.started_at]then return true end
  if c.mission_instance~=nil and sessions[c.mission_instance]or type(i)=="table"and i.session~=nil and sessions[i.session]then return true end
  for _,id in ipairs(find(run))do if id==run.id or timed then return true end end
  local mk=mission(run);return mk and missions[mk]or false
 end
 local gone,lost_missions={},{}
 for _,run in ipairs(history)do if held(run)then gone[run.id]=true;for _,id in ipairs(run.merged_segment_ids or {})do gone[id]=true end;local mk=mission(run);if mk then lost_missions[mk]=true end end end
 local new={};for _,run in ipairs(history)do local mk=mission(run);if not gone[run.id]and not (mk and lost_missions[mk])then new[#new+1]=run end end
 new=I.once(new,key)
 local part={};for _,run in ipairs(new)do for _,id in ipairs(run.merged_segment_ids or {})do if id~=run.id then part[id]=true end end end
 if not new[1]then return nil end
 local shift=false
 for _,run in ipairs(new)do if run.id<=floor then shift=true end end
 for id in pairs(part)do if id<=floor then shift=true end end
 local function to(id)return shift and id+floor or id end
 local ids,listed,n={},{},0
 local function list(id)if not listed[id]then listed[id]=true;ids[#ids+1]=id end end
 local out={};for _,run in ipairs(current or {})do out[#out+1]=run end
 for _,run in ipairs(new)do local own=not part[run.id]
  if run.merged_segment_ids then local m={};for i,x in ipairs(run.merged_segment_ids)do m[i]=to(x)end;run.merged_segment_ids=m end
  run.id=to(run.id);run.import_added=true;out[#out+1]=run;list(run.id);if own and not run.hidden_contributions then n=n+1 end
  for _,id in ipairs(run.merged_segment_ids or {})do list(id)end
 end
 return I.order(out),ids,n
end
return I
