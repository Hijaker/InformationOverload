-- Overview figures for Information Overload, read from the mod's own records.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local Records=mod:io_dofile(base.."records")
local Nav=mod:io_dofile(base.."dashboard_navigation")
local H=mod:io_dofile(base.."history_presentation")
local Times=mod:io_dofile(base.."mission_times")
local Patch=mod:io_dofile(base.."game_patch")
local Faction=mod:io_dofile(base.."havoc_faction")
local Private=mod:io_dofile(base.."private_games")
local Solo=mod:io_dofile(base.."soloplay_matches")
local Counting=mod:io_dofile(base.."match_counting")
local Model=mod:io_dofile(base.."dashboard_model")
local O={}
local DASH="—"
O.dash=DASH
O.class_names=mod:io_dofile(base.."class_names")
-- a class the table does not hold reads Unknown Class
function O.class_name(id)return O.class_names[id]or "Unknown Class"end
O.mode_names={havoc="Havoc",["non-havoc"]="Non-Havoc",expedition="Expeditions",mortis="Mortis Trials",private="Private"}
-- the mode a match counts in, which is Private for a private game while Keep Private Games Separate is on
O.mode_of=Private.mode
local function commas(n)local s=string.format("%.0f",n);local sign,d=s:match("^(%-?)(%d+)$");if not d then return s end;return sign..(d:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""))end
O.commas=commas
local function full()local o=mod.io_display_options and mod.io_display_options();return o and o.numbers=="separators"end
-- a figure as Number Format asks, 12.3K and 1.2M or every digit; short keeps K and M where the exact figure sits beside it
function O.compact(n,short)if type(n)~="number"then return DASH end;if n<9999.5 or not short and full()then return commas(math.floor(n+.5))elseif n<999950 then return string.format("%.1fK",n/1e3)end;return string.format("%.1fM",n/1e6)end
local function pct(w,g)if not g or g<=0 then return DASH end;return (string.format("%.1f",100*w/g):gsub("%.0$","")).."%"end
local accepted=Counting.counted
O.accepted=accepted
-- Match History's Private list: every counted private game, whatever mode it counts in, and every SoloPlay match, one left part way too
local function private(run,left_out)local c=run.context;return Private.is(c)and (accepted(run,left_out)or Counting.listed(run)or c.solo==true and Solo.listed(run)and Counting.sound(run))end
O.private=private
-- the # a match shows: its place among every mission Match History lists, in the order they were played, so a match imported later still
-- reads in date order; the stored number stays as it is, so this one moves when matches are added or deleted
local numbered=setmetatable({},{__mode="k"})
function O.number(tracker,id)
 local d=tracker and tracker.data;local hist=d and d.run_history;if not hist then return id end
 -- a rejoined mission's two parts merge back into one, so the length alone can stay the same while the matches change
 local last=hist[#hist];local key=#hist..":"..tostring(d.run_sequence)..":"..tostring(last and last.id)..":"..tostring(d.history_policy_revision)
 local c=numbered[d];if not (c and c.n==key)then
  local list={};for _,run in ipairs(hist)do if accepted(run,true)or Counting.listed(run)or private(run,true)then list[#list+1]=run end end
  table.sort(list,function(a,b)local x,y=tostring(a.started_at or ""),tostring(b.started_at or "");if x~=y then return x<y end;return (a.id or 0)<(b.id or 0)end)
  c={n=key,by={}};for i,run in ipairs(list)do if run.id then c.by[run.id]=i end end;numbered[d]=c
 end
 return c.by[id]or id
end
-- newest first, by when the match started and then by its number
local function newest_first(a,b)local x,y=tostring(a.started_at or ""),tostring(b.started_at or "");if x==y then return (a.id or 0)>(b.id or 0)end;return x>y end
O.newest_first=newest_first
-- the match with this id in a history, and where it is
function O.run_by_id(tracker,id)for i,run in ipairs(tracker.data.run_history or {})do if run.id==id then return run,i end end end
local function newest(tracker,keep)
 local out={};for _,run in ipairs(tracker.data.run_history or {})do if keep(run)then out[#out+1]=run end end
 table.sort(out,newest_first)
 return out
end
-- the counted matches, newest first
function O.runs(tracker)return newest(tracker,accepted)end
-- SoloPlay's own history, of the matches from before they counted as private games, which Match History lists under Private alone
local function solo_history(tracker)local s=mod.io_solo_history and mod.io_solo_history();if s and s~=tracker and type(s.data)=="table"then return s end end
O.solo_history,O.solo_key=solo_history,Solo.key
local function solo_runs(tracker)local s=solo_history(tracker);local out={};for _,run in ipairs(s and s.data.run_history or {})do if Solo.listed(run)then out[#out+1]=run end end;return out end
-- the history a match's key names and its number there: a SoloPlay match's key names SoloPlay's history
function O.owner(tracker,key)local n=Solo.id(key);if n then return solo_history(tracker),n,true end;return tracker,key,false end
-- Match History's matches, newest first: the counted ones, or on Private every private game, counted in Private or not, and every SoloPlay
-- match, with the set of SoloPlay's
function O.history_runs(tracker,mode)
 if mode~="private"then return newest(tracker,Counting.listed)end
 local out,solo=newest(tracker,private),{};local extra=solo_runs(tracker);if not extra[1]then return out,solo end
 for _,run in ipairs(extra)do solo[run]=true;out[#out+1]=run end
 table.sort(out,newest_first)
 return out,solo
end
function O.diff_label(c)
 if c.mode=="havoc"then return tonumber(c.difficulty)and "Havoc "..tostring(c.difficulty)or "Havoc"end
 return H.difficulty_short(c)
end
local rank={Sedition=1,Uprising=2,Malice=3,Heresy=4,Damnation=5,Auric=6}
local function diff_rank(label)
 local n=label:match("^Havoc (%d+)$");if n then return -tonumber(n)end
 local exp=label:match("^Expedition (.+)$");if exp then return 20+diff_rank(exp)end
 local trial=label:match("^Mortis Trial (.+)$");if trial then return 40+diff_rank(trial)end
 local word=label:match("^(%a+)");return (rank[word]or 9)*2+(label:find("Maelstrom",1,true)and 1 or 0)
end
-- on Private, where every mode is listed together, an Expedition's or Mortis Trial's difficulty is named as one
function O.private_label(c)local l=O.diff_label(c);return c.mode=="expedition"and "Expedition "..l or c.mode=="mortis"and "Mortis Trial "..l or l end
-- a match's difficulty as its counting mode lists it
function O.mode_diff(c)if Private.mode(c)=="private"then return O.private_label(c)end;return O.diff_label(c)end
-- said beside a damage total that holds matches whose save kept only the damage dealt; nil when none did
function O.overkill_note(over,n)if (over or 0)>0 then return "Overkill Included In "..over.." Of "..n..(n==1 and " Mission"or " Missions")end end
local function basis()return Times.basis()end
local function clear_time(run)return Times.clear_time(run,basis())end
local function streak(data,patch,mode,class)
 local groups=class and data.class_win_streaks or data.mode_streaks
 local row=groups and groups[patch or "Unknown patch"];row=row and row[mode];if class then row=row and row[class]end
 if not row then return nil,nil end
 if class then return row.current,row.best end
 return row.current and row.current.win,row.best and row.best.win
end
-- Pages Open On: Last Played unless Last Picked is chosen
function O.opens_on_last_played()return mod:get("pages_open_on")~="last_picked"end
function O.defaults(tracker)
 local runs=O.runs(tracker);local patches=Nav.patches(tracker)
 -- with nothing picked before, pages start on the mode last played, or Havoc with no missions
 local latest=runs[1]or newest(tracker,Counting.listed)[1] -- one a game patch left partly recorded is still listed in Match History
 local d={mode=latest and Private.mode(latest.context)or "havoc",diff="all",patch=patches[#patches],all_patches=true}
 -- the Mode, Difficulty and Patch last picked come back, each only while it still has missions, the patch only while it is still kept;
 -- on Last Played the Mode stays the newest match's, and the Difficulty comes back only while that mode has it
 local kept=mod:get("io_last_scope")
 if type(kept)=="table"then
  local mode=O.opens_on_last_played()and d.mode or kept.mode
  local mode_ok,diff_ok=false,kept.diff=="all"
  for _,run in ipairs(runs)do if Private.mode(run.context)==mode then mode_ok=true;if not diff_ok and O.mode_diff(run.context)==kept.diff then diff_ok=true end end end
  if mode_ok then d.mode=mode;d.diff=diff_ok and kept.diff or "all"end
  -- a patch newer than any there was when the Patch was picked opens the pages on it; a pick saved before the newest patch was kept with it is taken as old
  if kept.latest==patches[#patches]then for _,p in ipairs(patches)do if p==kept.patch then d.patch=p end end end
  if type(kept.all_patches)=="boolean"then d.all_patches=kept.all_patches end
 end
 return d
end
-- a tally of matches by mode, over every patch and over the patch picked, and the picked mode's by difficulty
local function tally(mode,patch)
 local t,seen={mode_counts={},patch_counts={},diffs={}},{}
 function t.add(run)local c=run.context;local here=not patch or c.patch==patch;local cm=Private.mode(c);t.mode_counts[cm]=(t.mode_counts[cm]or 0)+1
  if here then t.patch_counts[cm]=(t.patch_counts[cm]or 0)+1 end
  if cm==mode then local key=O.mode_diff(c)
   if not seen[key]then seen[key]={value=key,label=key,count=0,patch_count=0};t.diffs[#t.diffs+1]=seen[key]end;local d=seen[key];d.count=d.count+1;if here then d.patch_count=d.patch_count+1 end
  end
  return cm==mode,here
 end
 function t.done(m)table.sort(t.diffs,function(a,b)return diff_rank(a.label)<diff_rank(b.label)end)
  m.mode_counts,m.patch_counts,m.diffs=t.mode_counts,t.patch_counts,t.diffs;m.mode_total,m.patch_total=t.mode_counts[mode]or 0,t.patch_counts[mode]or 0;return m end
 return t
end
function O.build(tracker,scope)
 local all=O.runs(tracker);local mode,patch=scope.mode,scope.patch
 -- on All Patches the figures cover every patch, while the dropdowns' counts still follow the patch picked
 local every=scope.all_patches==true;local fp=not every and patch or nil
 local m={empty=#all==0,patches=Nav.patches(tracker),current_patch=nil}
 m.current_patch=m.patches[#m.patches];Patch.tell_apart(m.patches)
 if m.empty then local n=0;for _,run in ipairs(tracker.data.run_history or {})do if run.stats_excluded and accepted(run,true)then n=n+1 end end;m.left_out=n end
 local scoped={}
 -- the dropdowns' counts
 local counts=tally(mode,patch);for _,run in ipairs(all)do local same,here=counts.add(run);if same and (every or here)then scoped[#scoped+1]=run end end
 counts.done(m)
 -- Match History's own, which hold the matches a game patch left partly recorded too
 local wide={};for _,run in ipairs(tracker.data.run_history or {})do if Counting.listed(run)then wide[#wide+1]=run end end
 if #wide==#all then m.listed={count=#all,mode_counts=m.mode_counts,patch_counts=m.patch_counts,diffs=m.diffs,mode_total=m.mode_total,patch_total=m.patch_total}
 else local t=tally(mode,patch);for _,run in ipairs(wide)do t.add(run)end;m.listed=t.done({count=#wide})end
 -- Match History's Private entry, its runs and difficulties of every mode
 local pm,pseen={count=0,patch_count=0,diffs={}},{}
 local function listed(run)local c=run.context;local here=not patch or c.patch==patch;local key=O.private_label(c)
  if not pseen[key]then pseen[key]={value=key,label=key,count=0,patch_count=0};pm.diffs[#pm.diffs+1]=pseen[key]end;local d=pseen[key]
  pm.count=pm.count+1;d.count=d.count+1;if here then pm.patch_count=pm.patch_count+1;d.patch_count=d.patch_count+1 end
 end
 for _,run in ipairs(tracker.data.run_history or {})do if private(run)then listed(run)end end
 for _,run in ipairs(solo_runs(tracker))do listed(run)end
 table.sort(pm.diffs,function(a,b)return diff_rank(a.label)<diff_rank(b.label)end);m.private=pm
 m.scoped=#scoped
 local lr=all[1]
 if lr then local c=lr.context;local faction=c.mode=="havoc"and Faction.label(c.havoc_faction)
  -- useful damage, as Most Damage In A Mission beside it has, and none for a match with no squad tally
  local dmg=Records.run_useful(lr);local t=clear_time(lr)
  m.last={id=lr.id,mode=Private.mode(c),rows={{"Map",tracker:run_mission_name(c)},{"Result",(lr.victory and "Victory"or "Defeat")..((lr.full==false or lr.interrupted==true) and " (Partial)"or "")},
   {"Difficulty",O.diff_label(c)..(faction and " · "..faction or "")},{"Class",c.class and O.class_name(c.class)or DASH},{"Your Damage",dmg and commas(dmg)or DASH},
   {"Clear Time",Times.estimate(lr)and Times.estimate_text(Times.estimate(lr))or t and Times.format(t)or DASH},{"Date",lr.started_at and H.timestamp(lr.started_at)or DASH}}}
 else m.last={rows={{"Map",DASH},{"Result",DASH},{"Difficulty",DASH},{"Class",DASH},{"Your Damage",DASH},{"Clear Time",DASH},{"Date",DASH}}}end
 -- on All Patches a patch's saved overview counts for what its matches do not hold, as on Classes, and streaks never mix patches
 local overall=Nav.overall_missions(tracker,fp,mode)
 local sources=Nav.mission_sources(tracker,fp,mode,overall)
 local cur,best;if not every then cur,best=streak(tracker.data,patch,mode)end
 -- the best streak's mission is the one that reached it, and false when the history holds no streak that long
 local reached;if best and best>0 then reached=sources.win_value==best and sources.win or false end
 m.career={sub=(O.mode_names[mode]or DASH)..", "..(every and "All Patches"or "Patch "..(patch and Patch.name(patch)or DASH)),rows={{"Games",tostring(overall.games)},{"Wins",tostring(overall.wins)},
  {"Win Rate",pct(overall.wins,overall.games)},{"Current Win Streak",cur and tostring(cur)or DASH},{"Best Win Streak",best and tostring(best)or DASH,reached}}}
 local display=mod.io_display_options and mod.io_display_options()or {}
 m.classes={}
 for index,class in ipairs(Nav.classes)do local row=Nav.class_missions(tracker,fp,mode,class)
  if row.games>0 then local top=not every and select(2,streak(tracker.data,patch,mode,class))or nil
   m.classes[#m.classes+1]={id=class,order=index,name=O.class_name(class),games=row.games,rate=pct(row.wins,row.games),best=top and top>0 and tostring(top)or DASH,favourite=display.favorite_class==class}
  end
 end
 table.sort(m.classes,function(a,b)if a.games~=b.games then return a.games>b.games end;return a.order<b.order end)
 -- the three biggest hits as the Records page's Damage tab works them out, with the mission each opens
 local rows=Model.record_rows(tracker,{mode=mode,patch=fp},nil,every)
 local function value(n)return n and n>0 and commas(n)or DASH end
 local function hit(label,key)local b=Model.best(tracker,rows,key);return {label,value(b and b.v),b and b.run}end
 m.bests={hit("Biggest Single-Target Hit","single_hit"),hit("Biggest Melee Cleave","melee_cleave"),hit("Biggest Explosion","explosive_hit"),
  {"Most Kills In A Mission",value(overall.kills),overall.kills>0 and sources.kills or nil},
  {"Most Damage In A Mission",value(overall.damage),overall.damage>0 and sources.damage or nil}}
 local fastest;local timed={};for _,run in ipairs(tracker.data.run_history or {})do if not fp or (run.context or {}).patch==fp then timed[#timed+1]=run end end
 -- a clear the server timed ranks ahead of one the mission clock timed, on another map too: their seconds are never set side by side
 for _,maps in pairs(Times.build(timed,mode,basis()))do for _,run in pairs(maps)do local s=run.completion_time.seconds
  if not fastest or Times.faster(run,fastest.run)then fastest={seconds=s,run=run}end
 end end
 m.bests[#m.bests+1]=fastest and {"Fastest Clear ("..O.mode_diff(fastest.run.context)..")",Times.estimate(fastest.run)and Times.estimate_text(fastest.seconds)or Times.format(fastest.seconds),fastest.run.id}or {"Fastest Clear",DASH}
 local recent={};for i=math.min(10,#scoped),1,-1 do local run=scoped[i];local dmg,dealt=Records.run_mission_damage(run);recent[#recent+1]={win=run.victory==true,damage=dmg,dealt=dealt}end
 -- the average is of useful damage alone, as Trends' is
 local wins,sum,n=0,0,0;for _,r in ipairs(recent)do if r.win then wins=wins+1 end;if r.damage and not r.dealt then sum=sum+r.damage;n=n+1 end end
 m.recent={bars=recent,wins=wins,average=n>0 and sum/n or nil,with=n}
 return m
end
return O
