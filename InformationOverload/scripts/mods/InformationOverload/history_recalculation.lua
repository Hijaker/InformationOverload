-- Compact mission contributions + a frozen legacy baseline. No per-hit event log.
local H={}
local Private=(function()local P="InformationOverload/scripts/mods/InformationOverload/private_games";local mod=get_mod and get_mod("information_overload");if mod and mod.io_dofile then return mod:io_dofile(P)end;return dofile(P..".lua")end)()
local function clone(v)if type(v)~="table"then return v end;local mt=getmetatable(v);if mt and mt.io_materialize then v=mt.io_materialize(v)end;local out={};for k,x in pairs(v)do out[k]=clone(x)end;return out end
H.clone=clone
local function replay_mission(run,R)
 local out={}
 for k,v in pairs(run)do
  if k~="measurements"and k~="damage"and k~="contributions"and k~="enemy_kill_counts"and k~="completion_markers"and k~="completion_time"and k~="party_records"and k~="team_damage"and k~="performance"and k~="damage_diagnostics"and k~="compact_damage_test"and k~="talent_test"then out[k]=clone(v)end
 end
 -- File-backed detail fields are deliberately absent from pairs(). Only the damage total the summary
 -- holds is replayed, so no match file is read; teammate views and retired tests are not replayed.
 out.damage={total={all={total=R.run_damage_total(run)}}}
 return out
end
-- how a match was played, read the one way the save writes it
H.kind=(function()local P="InformationOverload/scripts/mods/InformationOverload/records_core";local mod=get_mod and get_mod("information_overload")
 if not (mod and mod.io_dofile)then return dofile(P..".lua").run_kind end
 local c=mod.io_records_parts or {};mod.io_records_parts=c;if c[P]==nil then c[P]=mod:io_dofile(P)end;return c[P].run_kind end)()
function H.enabled(run,policy)local kind=H.kind(run);policy=policy or {}
 -- a match a game patch left only partly recorded counts nowhere
 if run.part_lost then return false end
 -- a havoc partial is a late join or a rejoin; it is left out once both are
 if kind=="partial_unknown"then return policy.late_join~=false or policy.rejoined~=false end
 return kind=="full"or policy[kind]~=false end
-- A saved match keeps each context its record entries name once, in a list beside them, with the parts every one of those contexts
-- shares kept once more as shared; an entry is {context number, name, value}, and an armour entry {context number, armour, name, value}.
-- Each context is a row of values under one sorted list of keys, with the entries under names older builds never read, so they find no
-- entries rather than entries read wrong.
local function context_key(c)local keys={};for k in pairs(c)do keys[#keys+1]=k end;table.sort(keys);local out={}
 for i,k in ipairs(keys)do local v=c[k];out[i]=k.."="..type(v)..":"..tostring(v)end;return table.concat(out,"|")end
local function rows(c)local keys,seen={},{}
 for _,ctx in ipairs(c.contexts or {})do for k in pairs(ctx)do if type(k)~="string"then return c end;if not seen[k]then seen[k]=true;keys[#keys+1]=k end end end
 table.sort(keys);local list={};for i,ctx in ipairs(c.contexts or {})do local row={};for j,k in ipairs(keys)do if ctx[k]~=nil then row[j]=ctx[k]end end;list[i]=row end
 c.version=3;c.context_keys=keys;c.contexts=list;c.best_entries,c.armour_entries,c.best,c.armour=c.best,c.armour,nil,nil;return c end
function H.pack(c)
 if type(c)~="table"or c.version==3 or (type(c.best)~="table"and type(c.armour)~="table")then return c end
 if c.version==2 then local out={};for k,v in pairs(c)do out[k]=v end;return rows(out)end
 local contexts,ids,out={},{},{version=2,shared={},contexts={},best={},armour={}}
 for _,field in ipairs({"best","armour"})do for _,e in ipairs(c[field]or {})do
  -- an entry with anything beyond its context, name, value and armour is kept as it was
  for k in pairs(e)do if k~="context"and k~="name"and k~="value"and k~="armour"then return c end end
  if type(e.context)~="table"or e.name==nil or e.value==nil or field=="armour"and e.armour==nil then return c end
 end end
 local function id(ctx)local key=context_key(ctx);local n=ids[key];if not n then contexts[#contexts+1]=ctx;n=#contexts;ids[key]=n end;return n end
 for _,e in ipairs(c.best or {})do out.best[#out.best+1]={id(e.context),e.name,e.value}end
 for _,e in ipairs(c.armour or {})do out.armour[#out.armour+1]={id(e.context),e.armour,e.name,e.value}end
 if contexts[1]then for k,v in pairs(contexts[1])do local all=true;for _,ctx in ipairs(contexts)do if ctx[k]~=v then all=false;break end end;if all then out.shared[k]=v end end end
 for i,ctx in ipairs(contexts)do local own={};for k,v in pairs(ctx)do if out.shared[k]==nil then own[k]=v end end;out.contexts[i]=own end
 for k,v in pairs(c)do if out[k]==nil then out[k]=v end end
 return rows(out)
end
-- a match's best or armour entries as {context, name, value, armour}, from either shape; each has a context of its own, or, for a
-- reader that only looks, entries naming one context share one table
function H.entries(c,field,look)
 if type(c)~="table"then return {}end
 if c.version~=2 and c.version~=3 then return c[field]or {}end
 local shared,contexts,keys,out,made=c.shared or {},c.contexts or {},c.version==3 and (c.context_keys or {}),{},{}
 local function context(n)if look and made[n]then return made[n]end
  local t={};for k,v in pairs(shared)do t[k]=v end;local own=contexts[n]or {}
  if keys then for i=1,#keys do if own[i]~=nil then t[keys[i]]=own[i]end end else for k,v in pairs(own)do t[k]=v end end;made[n]=t;return t end
 for _,e in ipairs(c[c.version==3 and field.."_entries"or field]or {})do
  if field=="armour"then out[#out+1]={context=context(e[1]),armour=e[2],name=e[3],value=e[4]}
  else out[#out+1]={context=context(e[1]),name=e[2],value=e[3]}end
 end
 return out
end
local function context(c)local out={};for _,k in ipairs({"mode","private_game","solo","patch","difficulty","class","character","character_name","category","weapon","explosive","enemy","enemy_id","grenade","blo_variant","blo_talent_selected","blo_chance"})do out[k]=c[k]end;return out end
local function deltas(before,after,path,out)
 for k,v in pairs(after or {})do local nextpath=clone(path);nextpath[#nextpath+1]=k
  if k~="schema"and k~="run_sequence"and k~="best"and k~="best_weapons"and k~="context"and k~="run_history"then
   if type(v)=="table"then deltas(type(before)=="table"and before[k]or nil,v,nextpath,out)
   elseif type(v)=="number"then local old=type(before)=="table"and before[k]or 0;if type(old)~="number"then old=0 end;if v>old then out[#out+1]={path=nextpath,amount=v-old}end end
  end
 end
end
-- A SoloPlay match an older build brought back after a crash kept every Burst Limiter Override count so far as its own, not what it added.
-- It is told only by a count the match cannot hold: another patch's or class's, one of a weapon or kind it never fired, or a streak past its best.
local LENGTHS={hist=true,censored=true,prefix_counts=true}
function H.whole_counts(run)
 local c=run.context;if type(c)~="table"or not c.solo or not run.interrupted or run.started_unix~=nil then return false end
 local k=run.contributions;if type(k)~="table"then return false end
 local patch,weapons,best=tostring(c.patch),{},{}
 for _,e in ipairs(k.blo_contexts or {})do local v=e.context.blo_variant or "unknown";if e.context.weapon~=nil then weapons[e.context.weapon]=true end;best[v]=math.max(best[v]or 0,e.best or 0)end
 for _,e in ipairs(k.increments or {})do local p=e.path;local weapon=p[1]=="blo_weapons"
  if e.context and (tostring(e.context.patch)~=patch or e.context.class~=c.class)then return true end
  if (weapon or p[1]=="blo_global")and p[2]~=patch or weapon and not weapons[p[3]]then return true end
  local at=weapon and (p[4]=="blo_global"and 6 or nil)or p[1]=="blo_global"and 3
  if at then local top=best[p[at]];if not top or LENGTHS[p[at+1]]and (tonumber(p[at+2])or 0)>top then return true end end
 end
 return false
end
-- A co-op mission left part way waits on the same records a SoloPlay match counts in, so what that match added is kept with it, by match, and
-- taken off what it added itself. H.waiting, set by the main file, gives the mission that waits.
local function spot(path)local t={};for i,k in ipairs(path)do t[i]=tostring(k)end;return table.concat(t," > ")end
local function apart(tracker,m,increments)
 if m.counted_apart then local kept={}
  for _,e in ipairs(increments)do local at=spot(e.path);for _,t in pairs(m.counted_apart)do e.amount=e.amount-(t[at]or 0)end;if e.amount>0 then kept[#kept+1]=e end end
  increments=kept
 end
 local w=m.context and m.context.solo and H.waiting and H.waiting()
 if type(w)=="table"and w~=m and (tonumber(m.started_unix)or 0)>=(tonumber(w.started_unix)or math.huge)then
  local t={};for _,e in ipairs(increments)do t[spot(e.path)]=e.amount end
  w.counted_apart=w.counted_apart or {};w.counted_apart["at "..tostring(m.started_unix).." "..tostring(tracker.data.run_sequence)]=t
 end
 return increments
end
function H.capture(tracker,m)
 tracker:finish_blo(true);tracker:finish_selected_blo(true);for _,child in pairs(tracker.blo_weapon_trackers or {})do child:finish_blo(true);child:finish_selected_blo(true)end
 local result={version=1,best={},armour={},blo_contexts={},increments={},kill_segments=clone(m.replay_kill_segments)}
 for _,entry in pairs(m.replay_best or {})do result.best[#result.best+1]={context=context(entry.context),name=entry.name,value=entry.value}end
 for _,entry in pairs(m.replay_armour or {})do result.armour[#result.armour+1]={context=context(entry.context),armour=entry.armour,name=entry.name,value=entry.value}end
 for id,c in pairs(m.replay_blo_contexts or {})do result.blo_contexts[#result.blo_contexts+1]={context=context(c),best=m.replay_blo_best and m.replay_blo_best[id]or 0}end
 -- a bucket the run made is missing before it, and counts from zero; with nothing kept from before it, as in a SoloPlay checkpoint an
 -- older build wrote, what it added is not known, so it adds none
 if type(m.data_before)~="table"then return result end
 local before_global=m.data_before.blo_global;local before_weapons=m.data_before.blo_weapons
 deltas(before_global,tracker.data.blo_global,{"blo_global"},result.increments);deltas(before_weapons,tracker.data.blo_weapons,{"blo_weapons"},result.increments)
 for id,row in pairs(tracker.data.rows or {})do local old=m.data_before.rows and m.data_before.rows[id];local n=(row.boss_attacks or 0)-(old and old.boss_attacks or 0);if n>0 then result.increments[#result.increments+1]={path={"rows",id,"boss_attacks"},amount=n,context=context(row.context),aggregate=row.aggregate}end end
 result.increments=apart(tracker,m,result.increments)
 return result
end
local derived={"running_tallies","boss_tallies","class_boss_tallies","class_events","class_overview","mode_streaks","class_mode_streaks","class_win_streaks","maelstrom_streaks"}
-- A recount from the matches alone keeps the part of the baseline for patches with no saved match, which nothing else holds, and the Tracked Players the reset left, by which Restore knows who was untracked since.
local legacy_maps={"blo_global","blo_weapons"};for _,name in ipairs(derived)do legacy_maps[#legacy_maps+1]=name end
function H.legacy(R,legacy)
 legacy=legacy or {};local keep=legacy.history_legacy_patches or {};local out={schema=R.schema or 1,rows={},run_sequence=0,history_legacy_patches={},history_damage_reset_after=legacy.history_damage_reset_after,friend_tracking=clone(legacy.friend_tracking)}
 for patch in pairs(keep)do out.history_legacy_patches[patch]=true end
 for k,row in pairs(legacy.rows or {})do if row.context and keep[row.context.patch]then out.rows[k]=clone(row)end end
 for _,name in ipairs(legacy_maps)do for patch,v in pairs(legacy[name]or {})do if keep[patch]then out[name]=out[name]or {};out[name][patch]=clone(v)end end end
 return out
end
function H.baseline(data)local out={};for k,v in pairs(data)do if k~="run_history"then out[k]=clone(v)end end;out.run_history={};out.history_legacy_patches={};local known={};for _,run in ipairs(data.run_history or {})do if run.context then known[run.context.patch]=true end end;for _,row in pairs(data.rows or {})do if not known[row.context.patch]then out.history_legacy_patches[row.context.patch]=true end end;out.run_sequence=data.run_sequence or 0;out.self_leave_pending=nil;return out end
-- a count inside a record row, a weapon's BLO store or one of its rows that is not there: an increment cannot make one, as it holds no context
local function unmade(t,p)
 if p[1]=="rows"then return #p>2 and type((t.rows or {})[p[2]])~="table"end
 if p[1]~="blo_weapons"or #p<4 then return false end
 local s=type(t.blo_weapons)=="table"and type(t.blo_weapons[p[2]])=="table"and t.blo_weapons[p[2]][p[3]]
 if type(s)~="table"then return true end
 return p[4]=="rows"and #p>5 and type((s.rows or {})[p[5]])~="table"
end
local function add(t,path,n)local target=t;for i=1,#path-1 do local k=path[i];target[k]=target[k]or {};target=target[k]end;local k=path[#path];target[k]=(target[k]or 0)+n end
local BOSS_FIELDS={"count","personal","weakened","personal_weakened"}
-- a match's boss kills added to its patch and mode's tallies and its class's
local function add_bosses(group,class_group,run)
 for id,e in pairs(run.boss_kills or {})do for _,g in ipairs({group,class_group})do local target=g[id]or {label=e.label};g[id]=target;for _,k in ipairs(BOSS_FIELDS)do target[k]=(target[k]or 0)+(e[k]or 0)end end end
end
-- the table at root[a][b]..., made where missing
local function nest(root,...)local t=root;for i=1,select("#",...)do local k=select(i,...);t[k]=t[k]or {};t=t[k]end;return t end
local function boss_tallies(r,run)
 local c=run.context;local mode=Private.mode(c);add_bosses(nest(r.data,"boss_tallies",c.patch,mode),r:class_bosses(c.patch,mode,c.class),run)
end
-- a baseline's longest kill run, kept where the rebuild starts every streak again
local function carry_kill_run(target,record)
 target.current=target.current or {};target.best=target.best or {};target.current.kill_run=record.current and record.current.kill_run or 0;target.best.kill_run=record.best.kill_run
end
function H.rebuild(R,baseline,data,policy,read_only,pause)
 if R.migrate_private then R.migrate_private(data)end
 local runs=data.run_history or {};local base=clone(baseline);base.run_history={};base.run_sequence=data.run_sequence
 local damage_reset=data.history_damage_reset_after;local damage_metrics={damage=true,single_hit=true,melee_cleave=true,explosive_hit=true,explosive_single_hit=true}
 -- a baseline taken after the damage reset carries it, and already holds only the bests set since
 local before_reset=damage_reset and baseline.history_damage_reset_after~=damage_reset
 local byid={};for _,run in ipairs(runs)do byid[run.id]=run end
 local late={}
 -- who each saved teammate record names, so a tie in a match saved before counts were numbered keeps its operative
 local credits=data.record_credits or R.record_credits and R.record_credits(data.rows)or {}
 for _,name in ipairs(derived)do local previous=base[name];base[name]={};for patch in pairs(base.history_legacy_patches or {})do if previous and previous[patch]then base[name][patch]=previous[patch]end end end
 for patch,modes in pairs(baseline.mode_streaks or {})do for mode,record in pairs(modes)do if record.best and record.best.kill_run then carry_kill_run(nest(base.mode_streaks,patch,mode),record)end end end
 for patch,modes in pairs(baseline.class_mode_streaks or {})do for mode,classes in pairs(modes)do for class,record in pairs(classes)do if record.best and record.best.kill_run then carry_kill_run(nest(base.class_mode_streaks,patch,mode,class),record)end end end end
 local known_bosses,known_class_bosses={},{}
 for _,run in ipairs(runs)do if (run.id or 0)<=(baseline.run_sequence or 0)then local c=run.context;local mode=Private.mode(c);add_bosses(nest(known_bosses,c.patch,mode),nest(known_class_bosses,c.patch,mode,c.class),run)end end
 local function legacy_bosses(old,known)
  local out={};for k,v in pairs(old or {})do if type(v)=="table"and v.count~=nil then local row={label=v.label};local any=false;for _,field in ipairs(BOSS_FIELDS)do row[field]=math.max(0,(v[field]or 0)-(known and known[k]and known[k][field]or 0));any=any or row[field]>0 end;if any then out[k]=row end elseif type(v)=="table"then local child=legacy_bosses(v,known and known[k]);if next(child)then out[k]=child end end end;return out
 end
 base.boss_tallies=legacy_bosses(baseline.boss_tallies,known_bosses);base.class_boss_tallies=legacy_bosses(baseline.class_boss_tallies,known_class_bosses)
 for _,row in pairs(base.rows or {})do row.win_current=0;row.loss_current=0;row.psyker_safe_current=0;row.undowned_current=0;row.unpounced_current=0;row.unnetted_current=0;row.uncharged_current=0;row.death_free_current=0
  if before_reset then for metric in pairs(damage_metrics)do row.best[metric]=nil;if row.best_weapons then row.best_weapons[metric]=nil end;if row.best_runs then row.best_runs[metric]=nil end end;for _,bucket in pairs(row.armour_best or {})do for metric in pairs(damage_metrics)do bucket.best[metric]=nil;if bucket.sources then bucket.sources[metric]=nil end end end end
  if damage_reset then for enemy,hit in pairs(row.enemy_hits or {})do if type(hit)~="table"or (hit.run_id or 0)<=damage_reset then row.enemy_hits[enemy]=nil end end end
  if not (base.history_legacy_patches or {})[row.context.patch]then for name in pairs(row.best or {})do local source=row.best_runs and byid[row.best_runs[name]]
   local mission_record=name:find("personal_",1,true)==1 or name:find("team_",1,true)==1 or name:find("teammate_",1,true)==1 or name=="win_streak"or name=="loss_streak"or name=="psyker_safe_missions"or name=="players_left_mission"or name=="mutant_charges_mission"
   if mission_record or source and not H.enabled(source,policy)then row.best[name]=nil;if row.best_weapons then row.best_weapons[name]=nil end;if row.best_runs then row.best_runs[name]=nil end end
  end end
 end
 local r=R.new(base);r.save_run=function()end
 local carries=data.history_patch_carries or {};local applied={};local due={}
 local function apply_carries(at,skip)for i,e in ipairs(carries)do if not applied[i]and (due[i]or e.after_run or 0)<=at then
  -- one held back holds back those after it, as the next copies what it gives
  if skip and e.old==skip then return end
  if R.patch_carry then R.patch_carry(r.data,e.old,e.new,e.policy)end;applied[i]=true end end end
 apply_carries(0)
 -- a carry names the highest number taken before it, which an import, or a match deleted since, may have had: it goes after this PC's own last match at or below that
 for i,e in ipairs(carries)do local at=e.after_run or 0;local n=0;for _,run in ipairs(runs)do local id=run.id or 0;if id<=at and id>n and type(run.imported)~="table"and run.import_added~=true then n=id end end;due[i]=n end
 -- Exclusion flags land together at the end, so pages read between pauses never see half a replay.
 local flags={}
 -- an imported or added match sits among the others by date but takes a number after them, so the carries go by the highest number this PC played so far;
 -- one from Power DI counts for streaks, tallies and totals, and sets a best only while Imported Matches Count For Records is on
 -- one on a carry's old patch goes in before that carry, as it was played before the patch changed
 local reached=0;local function no_best()return false end
 for _,run in ipairs(runs)do if pause then pause()end;local imported=type(run.imported)=="table";local placed=imported or run.import_added==true;apply_carries(placed and reached or (run.id or 1)-1,placed and run.context and run.context.patch);if not placed then reached=math.max(reached,run.id or 0)end
  local excluded=not H.enabled(run,policy);if not read_only then flags[run]=excluded end;local c=run.context
  -- the Burst Limiter Override shots an older build kept from the Psykhanium are no longer counted
  if not excluded and c and not c.training_history_test and c.difficulty~="psykhanium"and c.difficulty~="TEST ONLY"then
   local m=replay_mission(run,R);m.failed=m.failed or {};m.legacy_controls=not c.combat_tracking_v56;local own=run.incidents and run.incidents.personal or {};m.unknown=imported and {exploded=true}or nil
   -- what the mod a match came from never saved is not known, and leaves its streak as it is; Power DI saves every state a player was in
   for field,event in pairs({downs="knocked_down",deaths="died",pounces="dog_pounced",nets="trapper_netted",mutant_charges="mutant_charged"})do if (own[field]or 0)>0 then m.failed[event]=true elseif imported and run.imported.from~="power_di"and own[field]==nil then m.unknown[event]=true end end;m.full=true;m.id=nil;m.data_before=nil;m.recalculating=true;m.record_updates={};m.enemy_updates={};m.history_recorded=nil;m.interrupted=false;m.record_credits=credits[run.id]
   r.mission=m;if imported and not (R.ranked and R.ranked(run))then r.best,r.incident_record=no_best,no_best end
   local contribution=run.contributions
   -- each entry counts in the mode its match counts in now
   local function as_run(e)local t={};for k,v in pairs(e)do t[k]=v end;t.mode,t.private_game,t.solo=c.mode,c.private_game,c.solo;return t end
   if contribution and run.id>(baseline.run_sequence or 0)then
    for _,entry in ipairs(contribution.blo_contexts or {})do local bc=as_run(entry.context);r:rows_for(bc);r:blo_buckets(bc);r.data.blo_weapons=r.data.blo_weapons or {};local patch=tostring(bc.patch);r.data.blo_weapons[patch]=r.data.blo_weapons[patch]or {};local child=R.new(r.data.blo_weapons[patch][bc.weapon]);child.blo_weapon_only=true;child:rows_for(bc);child:blo_buckets(bc);r.data.blo_weapons[patch][bc.weapon]=child.data end
    for _,entry in ipairs(not H.whole_counts(run)and contribution.increments or {})do local p=entry.path
     if entry.context and p[1]=="rows"and #p==3 then local rows=r:rows_for(as_run(entry.context));local row=entry.aggregate and rows[1]or rows[2];row[p[3]]=(row[p[3]]or 0)+entry.amount
     else if entry.context then r:rows_for(as_run(entry.context))end;if not unmade(r.data,p)then add(r.data,p,entry.amount)end end end
    for _,entry in ipairs(contribution.blo_contexts or {})do local bc=as_run(entry.context);local bucket=r:blo_buckets(bc);bucket.best=math.max(bucket.best or 0,entry.best);local child=R.new(r.data.blo_weapons[tostring(bc.patch)][bc.weapon]);child.blo_weapon_only=true;if bc.blo_variant~="melee"then child:best(bc,"blo",entry.best)end;local cb=child:blo_buckets(bc);cb.best=math.max(cb.best or 0,entry.best);r.data.blo_weapons[tostring(bc.patch)][bc.weapon]=child.data end
    for _,entry in ipairs(H.entries(contribution,"best"))do if not (damage_reset and run.id<=damage_reset and damage_metrics[entry.name])then r:best(as_run(entry.context),entry.name,entry.value)end end
    for _,entry in ipairs(H.entries(contribution,"armour"))do if not (damage_reset and run.id<=damage_reset)then local ec=as_run(entry.context);for _,row in ipairs(r:rows_for(ec))do row.armour_best=row.armour_best or {};local bucket=row.armour_best[entry.armour]or {best={},sources={}};row.armour_best[entry.armour]=bucket;if entry.value>(bucket.best[entry.name]or 0)then bucket.best[entry.name]=entry.value;bucket.sources[entry.name]=clone(ec)end end end end
    for i,segment in ipairs(contribution.kill_segments or {})do if i>1 then r:reset_kill_run(c)end;local kr=r:kill_run(c);for k,n in pairs(segment)do kr.current[k]=(kr.current[k]or 0)+n;kr.best[k]=math.max(kr.best[k]or 0,kr.current[k])end;for _,record in ipairs({r:mode_streak(c.patch,Private.mode(c)),r:class_mode_streak(c.patch,Private.mode(c),c.class)})do record.current.kill_run=(record.current.kill_run or 0)+(segment.total or 0);record.best.kill_run=math.max(record.best.kill_run or 0,record.current.kill_run)end end
   elseif type(run.records)=="table"and (run.id or 0)>(baseline.run_sequence or 0)then
    -- a match saved before contributions keeps one figure per best in records, with no weapon or enemy, so they go to a row without either, after the row the match made when played;
    -- they are put in once every match is, so a newer match that reached the same figure keeps it with its weapon
    r:mission_row(m.context);local own=context(c);own.weapon,own.category,own.explosive,own.grenade,own.enemy=nil,nil,nil,nil,nil
    for _,name in ipairs({"single_hit","melee_cleave","explosive_hit","damage","kills","dodges","head_combined","head_melee","head_ranged"})do local v=run.records[name]
     if type(v)=="number"and v>0 and not (damage_reset and run.id<=damage_reset and damage_metrics[name])then late[#late+1]={own,name,v,run.id}end end
   end
   boss_tallies(r,run)
   if not run.data_only and type(run.victory)=="boolean"then
    local stats=R.incident_counts and R.incident_counts(run)or run.incidents or {};for field,n in pairs(stats.personal or {})do if type(n)=="number"then r:incident_record(field=="mutant_charges"and "mutant_charges_mission"or "personal_"..field.."_mission",n)end end
    for field,n in pairs(stats.team or {})do if type(n)=="number"then r:incident_record("team_"..field.."_mission",n)end end
    local fields,who={},c.operative_identities;for _,p in pairs(stats.members or {})do for field,n in pairs(type(p)=="table"and p.counts or {})do if type(n)=="number"then fields[field]=true end end end
    for field in pairs(fields)do local name="teammate_"..field.."_mission"
     for _,id in ipairs(R.reach_order(stats.members,field,m.record_credits and m.record_credits[name],who))do local p=stats.members[id];local n=type(p.counts)=="table"and p.counts[field];if type(n)=="number"then r:incident_record(name,n,p.class,who and who[id])end end
    end
    r:finish_mission(true,run.victory,true)
   else r.mission=nil end
   r:credit_run(m,run.id)
   r.best,r.incident_record=nil,nil
  end
 end
 local held=r.mission;r.mission=nil
 for _,e in ipairs(late)do local won={};for _,row in ipairs(r:rows_for(e[1]))do if e[3]>(row.best[e[2]]or 0)then won[#won+1]=row end end
  r:best(e[1],e[2],e[3]);for _,row in ipairs(won)do row.best_runs=row.best_runs or {};row.best_runs[e[2]]=e[4]end end
 r.mission=held
 -- left off rather than false
 for run,excluded in pairs(flags)do run.stats_excluded=excluded or nil end
 apply_carries(math.huge)
 for _,k in ipairs({"private_mode_v1","mortis_mode_v1","history_damage_reset_after","history_patch_carries","friend_tracking","friend_tracking_revision","history_policy_revision","self_leave_pending","character_names","single_hits_checked"})do r.data[k]=clone(data[k])end
 r.data.private_counted_built=Private.on();r.data.run_history=runs;r.data.run_sequence=data.run_sequence;r.data.history_rebuild_version=1;r.data.control_tracking_v55=true;r.data.counted_entries=H.COUNTED;return r.data
end
-- Records counted by a build that finds no entries under the newer names have lost every best those entries held, and a count drops
-- every field it does not carry, this mark among them. True when a history holds such entries without the mark, and it wants counting
-- again; one with none is marked, as its records were counted from entries every build reads. Under the current mark a match also sets its
-- bests under the mode it counts in, another mod's match leaves alone a streak it never recorded, a new patch's copied records go in before
-- its first match, a SoloPlay match adds only its own Burst Limiter Override counts and the Psykhanium's are left out, so a history with
-- one of those is counted once more.
H.COUNTED=5
local function other_mode(c,mode)
 if c.version~=2 and c.version~=3 then for _,f in ipairs({"best","armour"})do for _,e in ipairs(c[f]or {})do if e.context and e.context.mode~=mode then return true end end end;return false end
 if c.shared and c.shared.mode~=nil then return c.shared.mode~=mode end
 local at="mode";if c.version==3 then at=nil;for i,k in ipairs(c.context_keys or {})do if k=="mode"then at=i end end end
 if at then for _,ctx in ipairs(c.contexts or {})do if ctx[at]~=mode then return true end end end
 return false
end
function H.recount_needed(data)
 local mark=type(data)=="table"and tonumber(data.counted_entries)or 0
 if type(data)~="table"or mark>=H.COUNTED then return false end
 local carried=type(data.history_patch_carries)=="table"and data.history_patch_carries[1]~=nil
 for _,run in ipairs(type(data.run_history)=="table"and data.run_history or {})do if type(run)=="table"then
  local k=type(run.context)=="table"and run.context or {}
  if type(run.imported)=="table"or carried and run.import_added==true or k.difficulty=="psykhanium"and run.hidden_contributions then return true end
  if mark<3 or k.mode=="mortis"or k.solo then local c=run.contributions
   if type(c)=="table"and (mark<3 and c.version==3 or k.mode=="mortis"and other_mode(c,k.mode)or H.whole_counts(run))then return true end end
 end end
 data.counted_entries=H.COUNTED;return false
end
return H
