local mod=get_mod("information_overload")
-- one copy for the page and the loading screen's read-ahead, as io_dofile runs a file again on every call
if mod.io_build_history then return mod.io_build_history end
local base="InformationOverload/scripts/mods/InformationOverload/"
local Tree=mod:io_dofile(base.."talent_tree")
local Overview=mod:io_dofile(base.."io_overview")
local D=mod:io_dofile(base.."io_view_definitions")
local Squad=mod:io_dofile(base.."squad_builds")
local Labels=mod:io_dofile(base.."saved_labels")
local Names=mod:io_dofile(base.."attribution_blessing_names")
local Loadouts=mod:io_dofile(base.."operative_loadout")
local H={}
-- All, Me and Teammates on the top row, under the Class dropdown
local AUDIENCES={{"all","All",D.right-250,64},{"me","Me",D.right-178,64},{"team","Teammates",D.right-106,106}}
H.AUDIENCES=AUDIENCES

-- Reading a squad's builds can open a match file, so the matches are read a slice of a frame at a time and the page waits for the last.
H.budget=6
H.clock=function()return ((Mods and Mods.lua and Mods.lua.os) or os).clock()*1000 end

-- what a match gave, kept by the match itself while it stays in scope: a match is read once, not again on each open of the page.
-- Keyed weakly by the match, so a match deleted from history lets go of its builds; a value never holds the match.
local parts=setmetatable({},{__mode="k"})
H.parts=parts

-- only what the page reads of a build, as a build holds far more than that and the whole squad of every match is kept
local KEEP={"archetype","blitz","ability","aura","keystone","melee","ranged","melee_template","ranged_template","melee_perks","ranged_perks","melee_perk_details","ranged_perk_details",
 "melee_blessings","ranged_blessings"}
for i=1,3 do KEEP[#KEEP+1]="curio_"..i.."_blessings";KEEP[#KEEP+1]="curio_"..i.."_perks"end
-- A build saved alike in many matches is kept once, and each talent once across builds; its node stays beside its id, as a stat node
-- has no talent of its own and a node a later patch renamed is found by its talent.
local SEP=string.char(1)
local builds_kept=setmetatable({},{__mode="v"})
local talents_kept=setmetatable({},{__mode="v"})
local function plain(v)local t=type(v);return v==nil or t=="string" or t=="number"end
local function compact(snap)
 local sig,ok={},true
 for i,key in ipairs(KEEP)do local v=snap[key];if not plain(v)then ok=false;break end;sig[i]=v==nil and "" or type(v):sub(1,1)..v end
 local talents
 if type(snap.talents)=="table"then
  talents={};sig[#sig+1]="T"
  for i,t in ipairs(snap.talents)do
   -- its saved name tells which slot an Act of Faith filled, whatever language the game is in now
   local id,node,name=t.id,t.node,t.name
   if not (plain(id) and plain(node) and plain(name))then ok=false end
   local k=tostring(id)..SEP..tostring(node)..SEP..tostring(name)
   local kept=ok and talents_kept[k]
   if not kept then kept={id=id,node=node,name=name};if ok then talents_kept[k]=kept end end
   talents[i]=kept;sig[#sig+1]=k
  end
 end
 local key=ok and table.concat(sig,SEP)
 local out=key and builds_kept[key]
 if out then return out end
 out={talents=talents}
 for _,f in ipairs(KEEP)do out[f]=snap[f]end
 if key then builds_kept[key]=out end
 return out
end

-- every operative's build in a match: {class,snap,mine}
local function read_run(run)
 local out={}
 for _,e in ipairs(Squad.squad(run))do
  local class=Tree.class_of(e.snap,type(e.class)=="string" and e.class or nil)
  if class then out[#out+1]={class=class,snap=compact(e.snap),mine=e.you}end
 end
 return out
end

-- the matches in scope, picked without reading any file
local function eligible(tracker,scope)
 local list={}
 for _,run in ipairs(Overview.runs(tracker))do
  local c=run.context
  if not run.interrupted and run.run_kind~="early_leave" and Overview.mode_of(c)==scope.mode and (scope.all_patches or not scope.patch or c.patch==scope.patch)then
   list[#list+1]=run
  end
 end
 return list
end

-- reads matches until the slice is spent, at least one a call; a match whose file cannot be read is left out
function H.step(c)
 if c.done then return end
 local began=H.clock()
 repeat
  c.next=c.next+1
  local run=c.runs[c.next]
  local found=parts[run]
  if not found then
   local ok,read=pcall(read_run,run)
   if ok then found=read;parts[run]=read end
  end
  for _,e in ipairs(found or {})do
   -- its place on the tree is worked out here, inside the slice, so the first draw after the last match has nothing left to read
   H.build_key(e.snap,Tree.load(e.class,"main"))
   local rows=c.classes[e.class]
   if not rows then rows={};c.classes[e.class]=rows end
   rows[#rows+1]={snap=e.snap,mine=e.mine,run=run}
  end
 until c.next>=#c.runs or H.clock()-began>=H.budget
 if c.next>=#c.runs then c.done=true;c.runs=nil;c.done_at=c.frame end
end

function H.data(view,tracker)
 local s,c=view.scope,view.build_history;local all=s.all_patches==true
 if not c or c.model~=view.model or c.patch~=s.patch or c.all~=all or c.mode~=s.mode or c.tracker~=tracker then
  local runs=eligible(tracker,s)
  -- a match out of this scope lets go of what was read of it
  local within={}
  for _,run in ipairs(runs)do within[run]=true end
  for run in pairs(parts)do if not within[run]then parts[run]=nil end end
  -- every filter and the sort carry over, the talent and weapon picks too; their summary was made from the old matches, so it is made again
  local picked=c and c.selection
  c={model=view.model,patch=s.patch,all=all,mode=s.mode,tracker=tracker,classes={},audience=c and c.audience or "all",
   selection=picked and {class=picked.class,talents=picked.talents,weapons=picked.weapons,sort=picked.sort,dir=picked.dir,build=picked.build},
   runs=runs,total=#runs,next=0,done=#runs==0}
  view.build_history=c
  -- picking the matches walks the whole history, so that frame reads none of them
  c.frame=1
  return c
 end
 c.frame=c.frame+1
 H.step(c)
 return c
end

-- The loading screen's read-ahead: the matches of the scope the page opens on, read while more() says there is time into what the page keeps,
-- so the page finds them read. Each is read ahead once a launch, so a scope the page has left is not read again, and the matches are
-- picked again only when the history or the scope the page opens on changes; the call that picks them reads none. True once none is left.
local ahead,picked,unreleased=setmetatable({},{__mode="k"}),setmetatable({},{__mode="k"})
local function opens_on(d,h)
 local k,o=mod:get("io_last_scope"),mod:get("pages_open_on");k=type(k)=="table"and k or {}
 return table.concat({#h,tostring(d.run_sequence),tostring(d.history_policy_revision),tostring(o),tostring(k.mode),tostring(k.patch),tostring(k.all_patches),tostring(k.latest)},"|")
end
function H.warm(tracker,more)
 local d=tracker.data;local h=d and d.run_history;if not h then return true end
 local p,sig=picked[h],opens_on(d,h)
 if not p or p.sig~=sig then
  p={sig=sig,runs=eligible(tracker,Overview.defaults(tracker)),next=0};picked[h]=p
  return #p.runs==0
 end
 local runs=p.runs
 while p.next<#runs and more()do
  p.next=p.next+1;local run=runs[p.next]
  if not ahead[run]then
   ahead[run]=true
   if not parts[run]then
    local ok,read=pcall(read_run,run)
    unreleased=true
    if ok then parts[run]=read;for _,e in ipairs(read)do H.build_key(e.snap,Tree.load(e.class,"main"))end end
   end
  end
 end
 if p.next<#runs then return false end
 -- the last match file read is let go, not held through the mission
 local store=unreleased and mod.io_storage;unreleased=nil
 if store and store.release_details then store:release_details()end
 p.runs,p.next={},0;return true
end

-- a match's builds sit side by side in every list made from c.classes, so a match is counted once by the last one counted
local function credit(t,run)
 if t.last~=run then
  t.last=run
  t.matches=t.matches+1
  if run.victory then t.wins=t.wins+1 end
 end
end
local function add(groups,key,run)
 local t=groups[key] or {picks=0,wins=0,matches=0}
 groups[key]=t
 t.picks=t.picks+1
 credit(t,run)
end

local function pct(n,d)return d>0 and string.format("%.0f%%",100*n/d) or "No Data" end
local function wins(t)return pct(t.wins,t.matches).." ("..t.wins.."/"..t.matches..")"end
local known=Labels.known
-- a saved name the page can show, or nil
local function label(v)
 if type(v)~="string"then return end
 v=v:gsub("{#[^}]*}",""):match("^%s*(.-)%s*$")
 if v~="" and known(v) and not Labels.none(v)then return v end
end

local function choices(text,sep)
 if type(text)~="string" then return end
 text=text:gsub("{#[^}]*}",""):match("^%s*(.-)%s*$")
 if not known(text)then return end
 if not sep then return Labels.none(text) and {} or {text}end
 local values={}
 local parts
 if sep==","then parts=Names(text)else parts={};for l in (text..sep):gmatch("(.-)"..sep)do parts[#parts+1]=l:match("^%s*(.-)%s*$")end end
 for _,l in ipairs(parts)do
  if not known(l)then return end
  if not Labels.none(l) then values[#values+1]=l end
 end
 table.sort(values)
 return values
end

-- Choices and nodes are summed per saved build, not per build in each match, into a.nodes: a match with one build in the list credits that
-- build's whole set of choices at once, and only a match with more than one goes choice by choice so a choice two of them share counts
-- the match once. A set is {choice=true}; a build kept once for many matches gives one set.
local function tally(t,key)local n=t[key];if not n then n={picks=0,wins=0,matches=0};t[key]=n end;return n end
local function flush(a)
 local n=a.n_sets
 if n==1 then
  local p=a.per[a.sets[1]];p.matches=p.matches+1;if a.cur.victory then p.wins=p.wins+1 end
 elseif n>1 then
  local done={}
  for k=1,n do for key in pairs(a.sets[k])do if not done[key]then done[key]=true;local t=tally(a.nodes,key);t.matches=t.matches+1;if a.cur.victory then t.wins=t.wins+1 end end end end
 end
 a.n_sets=0
end
local function pick_set(a,run,set)
 if run~=a.cur then flush(a);a.cur=run end
 local p=a.per[set];if not p then p={picks=0,wins=0,matches=0};a.per[set]=p end
 p.picks=p.picks+1;a.n_sets=a.n_sets+1;a.sets[a.n_sets]=set
end
local function spread(a)
 flush(a)
 for set,p in pairs(a.per)do for key in pairs(set)do local t=tally(a.nodes,key);t.picks=t.picks+p.picks;t.matches=t.matches+p.matches;t.wins=t.wins+p.wins end end
end

-- a build's rows summed once per saved build: each kept build's picks and the matches it alone ran in, and apart the matches that ran
-- more than one build of the list, so each reading of the build's choices goes over its saved builds, not its rows
local function by_saved(list)
 local per,order,multi={},{},{}
 local run,snaps=nil,{}
 local function close()
  if #snaps==1 then local p=per[snaps[1]];p.matches=p.matches+1;if run.victory then p.wins=p.wins+1 end
  elseif #snaps>1 then multi[#multi+1]={victory=run.victory,snaps=snaps}end
  snaps={}
 end
 for _,row in ipairs(list)do
  if row.run~=run then if run then close()end;run=row.run end
  local p=per[row.snap];if not p then p={picks=0,wins=0,matches=0};per[row.snap]=p;order[#order+1]=row.snap end
  p.picks=p.picks+1;snaps[#snaps+1]=row.snap
 end
 if run then close()end
 return {per=per,order=order,multi=multi,n=#list}
end
local function summarize(saved,read)
 local groups,sets,coverage={},{},0
 for _,snap in ipairs(saved.order)do
  local labels=read(snap)
  if labels then
   local set={};for _,l in ipairs(labels)do set[l]=true end
   sets[snap]=set
   local p=saved.per[snap]
   coverage=coverage+p.picks
   for l in pairs(set)do local t=tally(groups,l);t.picks=t.picks+p.picks;t.matches=t.matches+p.matches;t.wins=t.wins+p.wins end
  end
 end
 for _,m in ipairs(saved.multi)do
  local done={}
  for _,snap in ipairs(m.snaps)do for l in pairs(sets[snap] or {})do if not done[l]then done[l]=true;local t=tally(groups,l);t.matches=t.matches+1;if m.victory then t.wins=t.wins+1 end end end end
 end
 local rows={}
 for l,t in pairs(groups)do rows[#rows+1]={label=l,tally=t}end
 table.sort(rows,function(a,b)
  if a.tally.picks~=b.tally.picks then return a.tally.picks>b.tally.picks end
  return a.label<b.label
 end)
 return {rows=rows,coverage=coverage,total=saved.n}
end

-- an empty curio slot, with neither field saved, is skipped; a build with no curio at all is not read
local function curio_choices(snap,field,sep)
 local result,slots={},0
 for i=1,3 do
  local key="curio_"..i
  if snap[key.."_blessings"]~=nil or snap[key.."_perks"]~=nil then
   slots=slots+1
   local values=choices(snap[key..field],sep)
   if not values then return end
   for _,value in ipairs(values)do result[#result+1]=value end
  end
 end
 if slots==0 then return end
 table.sort(result)
 return result
end

-- a weapon's family, its pattern and mark taken off
function H.short_weapon(l)return l:match("^(.-)%s+[%w%-']+%s+M[kG]%s+%w+$") or l end

-- what a weapon is grouped and filtered by, and its name: its template, which no language or renaming changes, found from the name for a match saved without one
local function weapon_of(snap,slot)
 local id,name=snap[slot.."_template"],label(snap[slot])
 if type(id)~="string" then id=name and (Loadouts.template_of(name) or name) or "" end
 return id,name
end
-- the name each weapon had when it was picked as a filter, for its chip
local picked_names={}

local FIELDS={"keystone","ability","blitz","aura"}
-- each saved build read once a session: its nodes on the tree and the key that groups it with builds alike; a build with neither talents nor names has no key
local info=setmetatable({},{__mode="k"})
function H.build_key(snap,tree)
 local i=info[snap]
 if i and i.tree==tree then return i end
 local talents=type(snap.talents)=="table" and #snap.talents>0
 local picked=talents and tree and Tree.picked(tree,snap) or nil
 local named={}
 for _,f in ipairs(FIELDS)do named[f]=label(snap[f])end
 local key
 if talents then
  local list={}
  -- an Act of Faith put in the blitz slot is another build from the same picks with it in the ability slot
  if picked then for name in pairs(picked)do local n=tree.by_name[name];list[#list+1]=n and n.type=="ability_choice"and Tree.slot(tree,n,snap)=="blitz"and name.."@blitz"or name end
  else for _,t in ipairs(snap.talents)do list[#list+1]=tostring(t.node or t.id)end end
  table.sort(list)
  key="t:"..table.concat(list,",")
 elseif named.keystone or named.ability or named.blitz or named.aura then
  key="n:"..(named.keystone or "").."|"..(named.ability or "").."|"..(named.blitz or "").."|"..(named.aura or "")
 end
 i={tree=tree,picked=picked,named=named}
 i.melee,i.melee_name=weapon_of(snap,"melee")
 i.ranged,i.ranged_name=weapon_of(snap,"ranged")
 i.key=key and key.."|"..i.melee.."|"..i.ranged
 info[snap]=i
 return i
end

local function by_games(a,b)
 if a.picks~=b.picks then return a.picks>b.picks end
 if a.matches~=b.matches then return a.matches>b.matches end
 return a.key<b.key
end
-- Win Rate ranks by the lowest win rate a build's matches make likely (the Wilson bound at 95%), so a few lucky matches never top many
-- good ones: 4 wins in 5 ranks under 70 in 100. A build with under five matches, dimmed in the list, comes after every build with five
-- or more, as the bound alone still puts 4 wins in 4 over 12 in 20.
local Z=1.96
function H.low_rate(wins,matches)
 if matches<=0 then return 0 end
 local p,z2=wins/matches,Z*Z
 return (p+z2/(2*matches)-Z*math.sqrt(p*(1-p)/matches+z2/(4*matches*matches)))/(1+z2/matches)
end
local function by_rate(a,b)
 if a.few~=b.few then return b.few end
 if a.low~=b.low then return a.low>b.low end
 if a.rate~=b.rate then return a.rate>b.rate end
 return by_games(a,b)
end
local function by_name(a,b)
 if a.title~=b.title then return a.title<b.title end
 return by_games(a,b)
end
-- Run By: your own runs first, then teammates'
local function by_run(a,b)
 if a.me~=b.me then return a.me>b.me end
 if a.team~=b.team then return a.team>b.team end
 return by_games(a,b)
end
local SORTS={games=by_games,rate=by_rate,name=by_name,run=by_run}

-- a title for each build: its keystone, and where builds share one, the first name that tells them apart, down to a number by games
local NONE={"No Ability","No Blitz","No Aura","No Melee","No Ranged"}
local function name_builds(s)
 local by={}
 for _,g in ipairs(s.builds)do
  local n=g.named
  g.melee,g.ranged=s.weapon_names[g.melee_id],s.weapon_names[g.ranged_id]
  g.parts={n.ability or "",n.blitz or "",n.aura or "",g.melee and H.short_weapon(g.melee) or "",g.ranged and H.short_weapon(g.ranged) or ""}
  g.title=n.keystone or "No Keystone"
  g.ks=g.title
  by[g.title]=by[g.title] or {}
  table.insert(by[g.title],g)
  local l2,l3={},{}
  for i=1,3 do if g.parts[i]~="" then l2[#l2+1]=g.parts[i]end end
  for i=4,5 do if g.parts[i]~="" then l3[#l3+1]=g.parts[i]end end
  g.l2=#l2>0 and table.concat(l2," · ") or "No Talent Names"
  g.l3=#l3>0 and table.concat(l3," · ") or "No Weapons Saved"
 end
 local function split(list,from)
  if #list<2 then return end
  for f=from,5 do
   local first,differs=list[1].parts[f],false
   for i=2,#list do if list[i].parts[f]~=first then differs=true;break end end
   if differs then
    local sub,order={},{}
    for _,g in ipairs(list)do
     local v=g.parts[f]
     if not sub[v] then sub[v]={};order[#order+1]=v end
     table.insert(sub[v],g)
     g.title=g.title.." · "..(v~="" and v or NONE[f])
    end
    for _,v in ipairs(order)do split(sub[v],f+1)end
    return
   end
  end
  table.sort(list,by_games)
  for i,g in ipairs(list)do g.title=g.title.." · Build "..i end
 end
 for _,list in pairs(by)do split(list,1)end
 for _,g in ipairs(s.builds)do g.suffix=g.title:sub(#g.ks+1)end
end

-- one build's place in the figures
local function count(a,c,state,tree,row)
 if not (c.audience=="all" or row.mine==(c.audience=="me"))then return end
 local snap=row.snap
 local i=H.build_key(snap,tree)
 local picked=i.picked
 for node in pairs(state.talents)do
  if not picked or not picked[node]then return end
 end
 for slot,id in pairs(state.weapons)do
  if i[slot]~=id then return end
 end
 a.sample[#a.sample+1]=row
 add(a.outcomes,"sample",row.run)
 if picked then
  a.covered=a.covered+1
  pick_set(a,row.run,picked)
 end
 if i.key then
  local g=a.by_key[i.key]
  if not g then
   g={key=i.key,rows={},picks=0,wins=0,matches=0,me=0,team=0,snap=snap,picked=picked,named=i.named,melee_id=i.melee,ranged_id=i.ranged}
   a.by_key[i.key]=g;a.builds[#a.builds+1]=g
  end
  g.rows[#g.rows+1]=row
  -- the matches come newest first, so a weapon goes by its newest name
  local names=a.weapon_names
  if not names[i.melee] then names[i.melee]=i.melee_name end
  if not names[i.ranged] then names[i.ranged]=i.ranged_name end
  g.picks=g.picks+1
  if row.mine then g.me=g.me+1 else g.team=g.team+1 end
  credit(g,row.run)
 end
end
-- The figures for one class under the filters: made again only when a filter or the matches change, a slice of a frame at a time as the
-- matches are read; nil while builds are left to count, state.counting saying how far it has got.
function H.summarize_builds(c,state,tree)
 local rows=c.classes[state.class] or {}
 local a=state.counting
 if not (a and a.tree==tree and a.rows==rows)then
  a={tree=tree,rows=rows,at=0,sample={},nodes={},outcomes={},builds={},by_key={},weapon_names={},covered=0,per={},sets={},n_sets=0}
  state.counting=a
 end
 local began=H.clock()
 if a.at<#rows then
  while a.at<#rows do
   a.at=a.at+1
   count(a,c,state,tree,rows[a.at])
   if a.at%64==0 and a.at<#rows and H.clock()-began>=H.budget then return end
  end
  -- the figures are made from the count on a frame of their own when counting took most of this one
  if H.clock()-began>=H.budget/2 then return end
 end
 state.counting=nil
 spread(a)
 local nodes,covered,builds,sample=a.nodes,a.covered,a.builds,a.sample
 for _,g in ipairs(builds)do g.last=nil;g.few=g.matches<5;g.rate=g.matches>0 and g.wins/g.matches or 0;g.low=H.low_rate(g.wins,g.matches)end
 local o=a.outcomes.sample
 local s={tree=tree,nodes=nodes,covered=covered,total=#sample,outcome=o,builds=builds,by_key=a.by_key,weapon_names=a.weapon_names,distinct=#builds,
  avg=o and o.matches>0 and o.wins/o.matches or nil,order={},rate={},stats={}}
 for name,t in pairs(nodes)do
  s.rate[name]=covered>0 and t.picks/covered or 0
  s.stats[name]={{"Pick Rate",pct(t.picks,covered).." ("..t.picks.."/"..covered..")"},{"Win Rate",wins(t)}}
 end
 s.zero={{"Pick Rate",pct(0,covered).." (0/"..covered..")"},{"Win Rate","No Data (0/0)"}}
 name_builds(s)
 return s
end

-- the builds in the order asked for, sorted the first time that order is shown; the flipped order is the other read backwards
local function ordered(s,sort,dir)
 local key=dir<0 and sort.."_up" or sort
 local o=s.order[key]
 if o then return o end
 o={}
 if dir<0 then
  local down=ordered(s,sort,1)
  for i=#down,1,-1 do o[#o+1]=down[i]end
 else
  for i,g in ipairs(s.builds)do o[i]=g end
  table.sort(o,SORTS[sort])
 end
 s.order[key]=o
 return o
end

-- the loadout column fits its pane with no scroll: a section shows its top choices by pick rate, the rest in one +N More row whose tip lists them
H.LO_Y,H.LO_H=267,545
H.CAPS={melee=2,ranged=2,curios=4}
local LO={pad=4,head=23,talent=19,weapon=20,row=18,gap=6}
H.LO=LO
local function by_share(a,b)
 local x,y=a.of>0 and a.tally.picks/a.of or 0,b.of>0 and b.tally.picks/b.of or 0
 if x~=y then return x>y end
 return a.at<b.at
end
local function more_line(r)
 local t=r.tally
 return r.label..": "..pct(t.picks,r.of).." Pick Rate, "..pct(t.wins,t.matches).." Win Rate ("..t.wins.."/"..t.matches..")"
end
-- the rows a section shows under a cap: all of them when they fit in the cap and one more, else the top ones and a +N More row
local function fold(sec,cap)
 local rows=sec.rows
 if #rows<=cap+1 then sec.shown,sec.more=rows,nil;return end
 local shown={}
 for i=1,cap do shown[i]=rows[i]end
 local n=#rows-cap
 local tip={n.." More Choices"}
 for i=cap+1,#rows do
  if #tip>24 then tip[#tip+1]="And "..(#rows-i+1).." More";break end
  tip[#tip+1]=more_line(rows[i])
 end
 sec.shown,sec.more=shown,{text="+"..n.." More",tip=tip}
end
local function lo_height(d)
 local h=LO.pad+LO.head+4*LO.talent+LO.gap
 for i,sec in ipairs(d.sections)do
  h=h+LO.head+(sec.slot and LO.weapon or 0)+math.max(1,#sec.shown+(sec.more and 1 or 0))*LO.row+(i<#d.sections and LO.gap or 0)
 end
 return h
end
H.lo_height=lo_height
-- what a build ran with: each weapon's blessing and perk sets, and the curios' sets, bonuses and perks, made the first time the build is shown
function H.build_detail(g)
 local saved=by_saved(g.rows)
 local n=g.named
 local d={talents={{"Keystone",n.keystone or "None"},{"Ability",n.ability or "None"},{"Blitz",n.blitz or "None"},{"Aura",n.aura or "None"}},sections={}}
 for _,slot in ipairs({"melee","ranged"})do
  local bless=summarize(saved,function(snap)
   local v=choices(snap[slot.."_blessings"],",")
   if v then return #v>0 and {table.concat(v," + ")} or {} end
  end)
  local perks=summarize(saved,function(snap)
   local v=choices(snap[slot.."_perk_details"] or snap[slot.."_perks"],"/")
   if v then return #v>0 and {table.concat(v," + ")} or {} end
  end)
  local rows={}
  for _,src in ipairs({bless,perks})do
   for _,e in ipairs(src.rows)do rows[#rows+1]={label=e.label,tally=e.tally,of=src.coverage,at=#rows+1}end
  end
  d.sections[#d.sections+1]={title=slot=="melee" and "Melee" or "Ranged",slot=slot,cap=H.CAPS[slot],weapon=g[slot],id=g[slot.."_id"],rows=rows}
 end
 local sets=summarize(saved,function(snap)
  local v=curio_choices(snap,"_blessings")
  if v and #v==3 then return {table.concat(v," / ")}end
 end)
 local bonuses=summarize(saved,function(snap)return curio_choices(snap,"_blessings")end)
 local perks=summarize(saved,function(snap)return curio_choices(snap,"_perks","/")end)
 local rows={}
 for _,src in ipairs({{sets,"Set: "},{bonuses,"Bonus: "},{perks,"Perk: "}})do
  for _,e in ipairs(src[1].rows)do rows[#rows+1]={label=src[2]..e.label,tally=e.tally,of=src[1].coverage,at=#rows+1}end
 end
 d.sections[#d.sections+1]={title="Curios",cap=H.CAPS.curios,rows=rows}
 for _,sec in ipairs(d.sections)do table.sort(sec.rows,by_share);fold(sec,sec.cap)end
 -- a build that still does not fit gives up a row from its longest cap, never a scroll
 local h=lo_height(d)
 while h>H.LO_H do
  local big,most=nil,2
  for _,sec in ipairs(d.sections)do local n=#sec.shown+(sec.more and 1 or 0);if n>most then big,most=sec,n end end
  if not big then break end
  big.cap=math.min(big.cap,#big.rows-1)-1;fold(big,big.cap);h=lo_height(d)
 end
 d.h=h
 return d
end

-- any filter change makes the figures again and takes the build list back to its top
local function changed(state)state.summary=nil;state.counting=nil;state.list_off=0;return true end

-- the bar: Clear, greyed while no talent or weapon is picked, then a chip for each pick; the audience sits up top under Class
local CLEAR_X,CLEAR_W=D.left,76
H.CLEAR={CLEAR_X,CLEAR_W}
local CHIP_X,CHIP_END,CHIP_W,FIG_X=CLEAR_X+84,960,280,966
H.CHIPS={CHIP_X,CHIP_END}
-- the figures laid out right to left from the bar's right edge, once per summary
local function fig_layout(view,s)
 if s.fig then return s.fig end
 local o=s.outcome
 local fig={{tostring(s.total),"Builds"},{tostring(s.distinct),"Distinct"},{o and o.matches>0 and pct(o.wins,o.matches) or "No Data","Win Rate"}}
 local x=D.right
 for i=#fig,1,-1 do
  local f=fig[i]
  f.ww=view:_w(f[2],16)+2;x=x-f.ww;f.wx=x
  f.nw=view:_w(f[1],20)+2;x=x-6-f.nw;f.nx=x
  x=x-18
 end
 s.fig=fig
 return fig
end
-- the picks as chips on one line, laid out once per summary and on each frame until it is made, ending 10 left of the figures; those that do not fit fold into a last chip whose tip lists them
local function chips(view,state)
 local s=state.summary
 if s and s.chips then return s.chips end
 local stop=s and math.min(CHIP_END,fig_layout(view,s)[1].nx-10) or CHIP_END
 local list={}
 local tree=next(state.talents) and Tree.load(state.class,"main")
 for name in pairs(state.talents)do
  local n=tree and tree.by_name and tree.by_name[name]
  list[#list+1]={"Talent: "..(n and Tree.name(tree,n) or name),function()state.talents[name]=nil end}
 end
 table.sort(list,function(a,b)return a[1]<b[1]end)
 for _,f in ipairs({{"melee","Melee"},{"ranged","Ranged"}})do
  if state.weapons[f[1]] then list[#list+1]={f[2]..": "..(picked_names[state.weapons[f[1]]] or state.weapons[f[1]]),function()state.weapons[f[1]]=nil end}end
 end
 local w={}
 for i,chip in ipairs(list)do w[i]=math.min(CHIP_W,view:_w(chip[1],14)+38)end
 local function more_w(n)return view:_w("+"..n.." More",14)+16 end
 local shown,x=#list,CHIP_X
 for i=1,#list do
  local room=stop-(i<#list and more_w(#list-i)+6 or 0)
  if x+w[i]>room then shown=i-1;break end
  x=x+w[i]+6
 end
 local out,cx={},CHIP_X
 for i=1,shown do
  local chip=list[i]
  out[#out+1]={x=cx,w=w[i],text=w[i]>=CHIP_W and D.fit(view,chip[1],14,CHIP_W-38) or chip[1],fn=chip[2],tip={chip[1],"Click to remove this filter."}}
  cx=cx+w[i]+6
 end
 if shown<#list then
  local tip={(#list-shown)..(#list-shown==1 and " More Filter" or " More Filters")}
  for i=shown+1,#list do tip[#tip+1]=list[i][1]end
  out[#out+1]={x=cx,w=more_w(#list-shown),text="+"..(#list-shown).." More",tip=tip}
 end
 if s then s.chips=out end
 return out
end
local function bar(view,cv,c,state)
 local C=D.c
 for _,a in ipairs(AUDIENCES)do
  local sel=c.audience==a[1]
  view:_ctl(cv,"base",a[3],D.row2,a[4],34,function()if not sel then c.audience=a[1];changed(state)end end,{sel=sel})
  cv:text(a[2],a[3],D.row2,a[4],34,16,sel and C.gold_hi or C.value,"center")
 end
 local none=next(state.talents)==nil and next(state.weapons)==nil
 view:_ctl(cv,"base",CLEAR_X,D.sheet,CLEAR_W,34,function()state.talents,state.weapons={},{};return changed(state)end,{dis=none})
 cv:text("Clear",CLEAR_X,D.sheet,CLEAR_W,34,16,none and C.muted or C.value,"center")
 local y=D.sheet+6
 for _,chip in ipairs(chips(view,state))do
  cv.z=6;cv:rect(chip.x,y,chip.w,22,C.fill);cv.z=7;cv:edges(chip.x,y,chip.w,22,1,C.sel)
  if chip.fn then
   cv:text(chip.text,chip.x+8,y,chip.w-30,22,14,C.gold_hi)
   cv:text("×",chip.x+chip.w-22,y,22,22,14,C.gold_hi,"center")
   view:_hit("base",chip.x,y,chip.w,22,function()chip.fn();return changed(state)end,{bg=C.fill_h,edge=C.gold},nil,chip.tip)
  else
   cv:text(chip.text,chip.x+8,y,chip.w-16,22,14,C.gold_hi)
   view:_tip("base",chip.x,y,chip.w,22,chip.tip)
  end
 end
end

-- what the page says while the matches are still being read
function H.loading(c)
 if c.done then return end
 return string.format("Reading Builds · %d Of %d Matches",c.next,c.total)
end
-- what the bar says until the figures are made, and how far along its line is: reading the matches, then counting their builds
function H.progress(c,state)
 local reading=H.loading(c)
 if reading then return reading,c.total>0 and c.next/c.total or 0 end
 if not state or state.summary then return end
 local a=state.counting
 local at,n=a and a.at or 0,a and #a.rows or #(c.classes[state.class] or {})
 return string.format("Counting Builds · %d Of %d Builds",at,n),n>0 and at/n or 0
end

-- the figures on the bar's right in one line, each number then its word, laid out once per summary; until then, how far it has got
local PROG_W=D.right-FIG_X
H.PROGRESS={D.right-PROG_W,D.sheet+28,PROG_W}
local function figures(view,cv,c,state,s)
 local C=D.c
 local waiting,share=H.progress(c,state)
 if waiting then
  local p=H.PROGRESS
  cv:text(waiting,FIG_X,D.sheet,D.right-FIG_X,26,14,C.muted,"right")
  cv.z=6;cv:rect(p[1],p[2],p[3],4,C.line)
  local f=math.floor(p[3]*share)
  if f>0 then cv:rect(p[1],p[2],f,4,C.gold)end
  return
 end
 for _,f in ipairs(fig_layout(view,s))do
  cv:text(f[1],f.nx,D.sheet,f.nw,34,20,C.value)
  cv:text(f[2],f.wx,D.sheet+2,f.ww,32,16,C.label)
 end
end

-- the row's columns as the mockup lays them: rank, name, games, win rate, run by; the second and third name lines run on under Games, whose number sits on the first
local NM_X,NM_W,NM_W2=146,178,230
local G_X,G_W=334,42
local WR_X,WR_W=386,110
local RB_X,RB_R=506,606
H.ROW_COLS={name={NM_X,NM_W,NM_W2},games={G_X,G_W},rate={WR_X,WR_W},run_by={RB_X,RB_R}}
-- a build's row text, fitted once: widths never change
local function fitted(view,g)
 local f=g.fit
 if f then return f end
 local n=g.named
 -- the part of the title that tells builds apart stays whole; the keystone gives way
 local room=NM_W-view:_w(g.suffix,16)
 f={l1=room>=24 and D.fit(view,g.ks,16,room)..g.suffix or D.fit(view,g.title,16,NM_W),l2=D.fit(view,g.l2,14,NM_W2),l3=D.fit(view,g.l3,14,NM_W2),rate=pct(g.wins,g.matches),wm=g.wins.."/"..g.matches,
  games=tostring(g.picks),me=tostring(g.me),team=tostring(g.team),
  title=D.fit(view,g.suffix=="" and g.title.." Build" or g.title,20,460),
  tip={g.title,"Keystone: "..(n.keystone or "None"),"Ability: "..(n.ability or "None"),"Blitz: "..(n.blitz or "None"),"Aura: "..(n.aura or "None"),
   "Melee: "..(g.melee or "None"),"Ranged: "..(g.ranged or "None"),"Win Rate: "..wins(g)}}
 f.me_w,f.team_w=view:_w(f.me,14),view:_w(f.team,14)
 g.fit=f
 return f
end

-- the panes take the page from under the bar to its foot
local PANE_Y,PANE_H=D.sheet+44,D.bottom-D.sheet-44
local ROW,LIST_Y,LIST_H=66,PANE_Y+69,PANE_H-76
local HEAD_Y=PANE_Y+46
-- the column headings sort the list, a second click on the sorted one flipping it; # goes by Games and is never lit itself;
-- a right-aligned heading's arrow sits at its right edge, over its column's digits, the word moved left to make room
local HEADS={{sort="games",label="#",x=112,w=24,align="right",hx=102,hw=40,rank=true},{sort="name",label="Build",x=NM_X,w=120,hx=142,hw=182},
 {sort="games",label="Games",x=G_X+G_W-60,w=60,align="right",hx=326,hw=54},{sort="rate",label="Win Rate",x=WR_X,w=WR_W,hx=382,hw=118},
 {sort="run",label="Run By",x=RB_R-80,w=80,align="right",hx=502,hw=110}}
local function headings(view,cv,state)
 local C=D.c
 for _,h in ipairs(HEADS)do
  if not h.rank and state.sort==h.sort then
   local ax
   if h.align=="right" then cv:text(h.label,h.x-32,HEAD_Y,h.w+20,22,14,C.gold_hi,"right");ax=h.x+h.w-8
   else
    h.lw=h.lw or view:_w(h.label,14)
    cv:text(h.label,h.x,HEAD_Y,h.w,22,14,C.gold_hi);ax=h.x+h.lw+5
   end
   cv:chevron(ax,HEAD_Y+8,state.dir<0 and "up" or "down",8,C.gold_hi)
  else cv:text(h.label,h.x,HEAD_Y,h.w,22,14,C.muted,h.align)end
  view:_hit("base",h.hx,HEAD_Y-2,h.hw,24,function()
   if state.sort==h.sort then state.dir=-state.dir else state.sort,state.dir=h.sort,1 end
   state.list_off=0
   return true
  end,{bg=C.row_h},nil,nil,"io_bh_sort:"..h.label)
 end
end
local function list_pane(view,cv,state,s)
 local C=D.c
 view:_card(cv,D.left,PANE_Y,520,PANE_H,"Builds")
 headings(view,cv,state)
 cv.z=6;cv:rect(101,LIST_Y-1,518,1,C.frame)
 local order=ordered(s,state.sort,state.dir)
 if #order==0 then cv:text("No Matching Builds",D.left,LIST_Y+20,520,22,16,C.muted,"center");return end
 local avg=s.avg
 view:_scroll_box(cv,state,"list_off",D.left,LIST_Y,520,LIST_H,#order*ROW,function(hit,off)
  local first=math.max(1,math.floor(off/ROW)+1)
  local last=math.min(#order,math.floor((off+LIST_H)/ROW)+1)
  for i=first,last do
   local g=order[i]
   local f=fitted(view,g)
   local ry=LIST_Y+ROW*(i-1)
   local on=g.key==state.build
   if on then cv.z=5;cv:rect(101,ry,518,ROW,C.on);cv.z=6;cv:rect(101,ry,3,ROW,C.sel)end
   cv:text(tostring(i),112,ry+6,24,20,14,on and C.gold_hi or C.muted,"right")
   cv:text(f.l1,NM_X,ry+6,NM_W,20,16,C.gold)
   cv:text(f.l2,NM_X,ry+26,NM_W2,18,14,C.label)
   cv:text(f.l3,NM_X,ry+44,NM_W2,18,14,C.muted)
   cv:text(f.games,G_X,ry+6,G_W,20,16,C.value,"right")
   cv:text(f.rate,WR_X,ry+6,50,20,14,g.few and C.muted or C.value)
   cv:text(f.wm,WR_X+50,ry+6,WR_W-50,20,14,C.muted,"right")
   cv.z=6;cv:rect(WR_X,ry+28,WR_W,6,C.frame,false,.55)
   if g.few then
    for x=0,WR_W-3,6 do local w=math.min(3,WR_W*g.rate-x);if w>0 then cv:rect(WR_X+x,ry+28,w,6,C.gold,false,.55)end end
   elseif g.rate>0 then cv:rect(WR_X,ry+28,WR_W*g.rate,6,C.gold)end
   if avg then cv.z=7;cv:rect(WR_X+math.floor(WR_W*avg),ry+25,1,12,C.value,false,.7)end
   -- Run By as two right-aligned lines, each label beside its number
   cv:text(f.me,RB_R-f.me_w-2,ry+14,f.me_w+2,18,14,C.value,"right")
   cv:text("Me",RB_X,ry+14,RB_R-f.me_w-6-RB_X,18,14,C.label,"right")
   cv:text(f.team,RB_R-f.team_w-2,ry+34,f.team_w+2,18,14,C.value,"right")
   cv:text("Teammates",RB_X,ry+34,RB_R-f.team_w-6-RB_X,18,14,C.label,"right")
   cv.z=5;cv:rect(112,ry+ROW-1,496,1,C.line)
   hit("base",D.left,ry,514,ROW,function()state.build=g.key;return true end,{bg=C.row_h},nil,f.tip)
  end
 end)
end

-- the nodes lit for a build: its picks, or for a build saved before talents were kept, the nodes its saved names point at
local function lit_of(g,tree)
 if g.picked or not tree then return g.picked or {} end
 local i=info[g.snap]
 if i and i.tree==tree then
  if not i.lit then i.lit=Tree.picked(tree,g.snap) or {} end
  return i.lit
 end
 return Tree.picked(tree,g.snap) or {}
end

-- the rims round the tree's nodes, kept as a setting: each type's words and the one a click goes to next
H.RINGS={pick={"Pick Rate","win"},win={"Win Rate","none"},none={"None","pick"}}
function H.rings()local v=mod:get("build_history_rings");return H.RINGS[v]and v or "pick"end
-- the switch for them sits over the tree's top left as the Debrief's Your Average does: the type in gold in its font and size, its small stepped
-- arrow after it, lighter under the pointer; the Debrief's card is drawn at RK on the panel. The tree starts under it
local RK=D.width/1800
H.RINGS_LABEL={642,PANE_Y+57,22,24*RK}
local RINGS_TIP={"Talent Rings","Click to cycle Pick Rate, Win Rate and None."}
local function rings_switch(view,cv)
 local C=D.c
 local x,y,h,size=H.RINGS_LABEL[1],H.RINGS_LABEL[2],H.RINGS_LABEL[3],H.RINGS_LABEL[4]
 local mode=H.rings();local r=H.RINGS[mode]
 local c=view.io_hkey=="io_bh_rings"and C.gold_hi or C.gold
 local tw=view:_w(r[1],size,D.font.title)
 cv:text(r[1],x,y,tw+8,h,size,c,"left",D.font.title)
 local ax,ay=x+tw+10*RK,y+h/2-2.6*RK
 cv:rect(ax,ay,10*RK,2*RK,c,true);cv:rect(ax+2*RK,ay+2*RK,6*RK,2*RK,c,true);cv:rect(ax+4*RK,ay+4*RK,2*RK,2*RK,c,true)
 view:_hit("base",x-4*RK,y,tw+24*RK,h,function()mod:set("build_history_rings",r[2]);return true end,nil,nil,RINGS_TIP,"io_bh_rings")
end
-- the whole tree fitted to its pane by height or width, whichever is smaller, so every class's tree shows with nothing to scroll
H.TREE={640,PANE_Y+79,320,PANE_H-89}
local function tree_column(view,cv,state,s,tree,g)
 local C=D.c
 cv.z=6;cv:rect(970,PANE_Y+60,1,PANE_H-66,C.line)
 if not tree then cv:text("No Talent Tree For This Class",642,PANE_Y+66,320,22,14,C.muted);return end
 rings_switch(view,cv)
 local lit=g and lit_of(g,tree) or {}
 local opt=s.tree_opt
 if not opt or opt.g~=g then
  -- a rim fills to the share of builds in view that took the node, or to the win rate of those that did, read each draw; None leaves only the art
  opt={g=g,rings=state.talents,
   rate=function(n)
    if s.covered<=0 then return end
    local m=opt.mode
    if m=="win"then local t=s.nodes[n.name];return t and t.matches>0 and t.wins/t.matches or 0 end
    if m=="pick"then return s.rate[n.name] or 0 end
   end,
   pick=function(n)
    if n.type=="start" then return end
    return function()state.talents[n.name]=not state.talents[n.name] or nil;return changed(state)end
   end,
   stats=function(n)if n.type~="start" then return s.stats[n.name] or s.zero end end,
   status=function(n)
    if n.type=="start" then return end
    local a,b=lit[n.name],state.talents[n.name]
    return a and b and "In This Build, Filter On" or a and "In This Build" or b and "Filter On" or nil
   end}
  s.tree_opt=opt
 end
 opt.mode=H.rings()
 local t=H.TREE
 Tree.draw(view,cv,tree,lit,t[1],t[2],t[3],t[4],opt)
end

local LO_X,LO_W=985,290
-- a choice's name runs up to the Pick Rate column; its wins out of games are on its tip, not a column
local ROW_W=160
local function loadout(view,cv,state,g)
 local C=D.c
 local d=g.detail
 if not d then d=H.build_detail(g);g.detail=d end
 local y=H.LO_Y+LO.pad
 -- Melee, Ranged and Curios carry their columns' headings on their own bar, right over the figures
 local function header(title,cols)
  cv:text(title,LO_X,y,200,20,16,C.gold)
  if cols then cv:text("Pick Rate",1125,y+1,80,20,12,C.muted,"right");cv:text("Win Rate",1175,y+1,100,20,12,C.muted,"right")end
  cv.z=6;cv:rect(LO_X,y+21,LO_W,1,C.frame)
  y=y+LO.head
 end
 header("Talents")
 for _,r in ipairs(d.talents)do
  if not r.fit then r.fit=D.fit(view,r[2],14,202)end
  cv:text(r[1],LO_X,y,84,LO.talent,14,C.muted)
  cv:text(r.fit,1073,y,202,LO.talent,14,C.value)
  y=y+LO.talent
 end
 y=y+LO.gap
 for i,sec in ipairs(d.sections)do
  header(sec.title,true)
  if sec.weapon then
   local on=state.weapons[sec.slot]==sec.id
   if not sec.fit then
    sec.fit=D.fit(view,sec.weapon,14,LO_W-12)
    sec.tip_on,sec.tip_off={sec.weapon,"Click to stop filtering by this weapon."},{sec.weapon,"Click to filter by this weapon."}
   end
   if on then cv.z=5;cv:rect(LO_X-4,y,LO_W+4,LO.weapon,C.on)end
   cv:text(sec.fit,LO_X,y,LO_W,LO.weapon,14,on and C.gold_hi or C.value)
   view:_hit("base",LO_X-4,y,LO_W+4,LO.weapon,function()
    state.weapons[sec.slot]=not on and sec.id or nil
    picked_names[sec.id]=sec.weapon
    return changed(state)
   end,{bg=C.row_h},nil,on and sec.tip_on or sec.tip_off)
   y=y+LO.weapon
  elseif sec.slot then
   cv:text("No Weapon Saved",LO_X,y,LO_W,LO.weapon,14,C.muted)
   y=y+LO.weapon
  end
  if #sec.shown==0 and not sec.more then cv:text("No Choices Recorded",LO_X,y,LO_W,LO.row,13,C.muted);y=y+LO.row end
  for _,r in ipairs(sec.shown)do
   if not r.fit then
    local t=r.tally
    r.fit=D.fit(view,r.label,13,ROW_W)
    r.pick=r.of>0 and t.picks/r.of or 0
    r.pct=pct(t.picks,r.of);r.rate=pct(t.wins,t.matches);r.wm=t.wins.."/"..t.matches
    r.tip={r.label,"Pick Rate: "..r.pct.." ("..t.picks.."/"..r.of..")","Win Rate: "..r.rate.." ("..r.wm..")"}
   end
   cv:text(r.fit,LO_X,y,ROW_W,LO.row,13,C.label)
   if r.pick>0 then cv.z=6;cv:rect(LO_X,y+LO.row-2,math.max(1,math.floor(ROW_W*r.pick)),2,C.gold,false,.55)end
   cv:text(r.pct,1145,y,60,LO.row,13,C.value,"right")
   cv:text(r.rate,1215,y,60,LO.row,13,C.value,"right")
   view:_hit("base",LO_X,y,LO_W,LO.row,nil,nil,nil,r.tip)
   y=y+LO.row
  end
  if sec.more then
   cv:text(sec.more.text,LO_X,y,LO_W,LO.row,13,C.muted)
   view:_hit("base",LO_X,y,LO_W,LO.row,nil,nil,nil,sec.more.tip)
   y=y+LO.row
  end
  if i<#d.sections then y=y+LO.gap end
 end
end

local function detail_pane(view,cv,state,s,tree)
 local C=D.c
 view:_card(cv,630,PANE_Y,660,PANE_H,"")
 local g=state.build and s.by_key[state.build]
 if g then
  local f=fitted(view,g)
  cv:text(f.title,646,PANE_Y+6,460,30,20,C.gold)
 else
  cv:text("No Build Selected",646,PANE_Y+6,460,30,20,C.gold)
 end
 cv.z=6;cv:rect(631,PANE_Y+56,658,1,C.line)
 tree_column(view,cv,state,s,tree,g)
 if g then loadout(view,cv,state,g)
 else cv:text("Pick a build to see what it ran.",LO_X,PANE_Y+65,LO_W,22,14,C.muted)end
end

function H.draw(view,cv,_,c,class)
 local state=c.selection
 if not state or state.class~=class then
  state={class=class,talents={},weapons={},sort=state and state.sort,dir=state and state.dir}
  c.selection=state
 end
 -- the sort lives in the page state: a heading and its direction, Games going down to start
 if not SORTS[state.sort] then state.sort="games" end
 state.dir=state.dir==-1 and -1 or 1
 -- the panel draws only when something changes, so it asks for the next frame until the last match is read and the last build counted
 local function wait()
  view.redraw_at=math.min(view.redraw_at or math.huge,view.now or 0)
  bar(view,cv,c,state)
  figures(view,cv,c,state)
 end
 -- the frame that read the last match counts nothing, so its slice is not spent twice
 if H.loading(c) or (c.done_at and c.done_at==c.frame and not state.summary) then wait();return end
 local tree=Tree.load(class,"main")
 if state.summary and state.summary.tree~=tree then state.summary=nil end
 if not state.summary then
  local s=H.summarize_builds(c,state,tree)
  if not s then wait();return end
  state.summary=s
  if not (state.build and s.by_key[state.build]) then
   local first=ordered(s,state.sort,state.dir)[1]
   state.build=first and first.key or nil
  end
 end
 local s=state.summary
 -- the bar once the figures are made, so its chips stop short of them
 bar(view,cv,c,state)
 figures(view,cv,c,state,s)
 list_pane(view,cv,state,s)
 detail_pane(view,cv,state,s,tree)
end

mod.io_build_history=H
return H
