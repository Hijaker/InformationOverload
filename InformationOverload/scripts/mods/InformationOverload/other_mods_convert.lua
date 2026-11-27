-- Finished missions other stats mods saved, as I/O matches. Scores, DOPAMINE and Scoreboard write plain text, read here as text and never run.
-- Scores keeps every player's figures by account id; DOPAMINE keeps only the player's own. Scoreboard's saves never come in as matches: one
-- only gives a DOPAMINE match of the same mission its squad. What a file does not say is left out.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local Grouping=mod:io_dofile(base.."enemy_grouping")
local Catalog=mod:io_dofile(base.."enemy_catalog")
local Times=mod:io_dofile(base.."mission_times")
local Patch=mod:io_dofile(base.."game_patch")
local O={}
O.NAMES={power_di="Power DI",scores="Scores",dopamine="DOPAMINE"}
-- richest first: a mission more than one mod saved comes in from the first of them; Scoreboard's last, as it never comes in itself
local RANK={power_di=4,scores=3,dopamine=2,scoreboard=1}
-- the folders each writes to, beside I/O's own folder or copied into its Import folder
local FOLDERS={{"^dopamine_scores/(%d+)%.txt$","dopamine"},{"^scores_history/v1/(%d+)%.lua$","scores"},{"^scoreboard_history/(%d+)%.lua$","scoreboard"},{"^scoreboard_history/v2/(%d+)%.lua$","scoreboard"}}
-- the patch a match goes under when the one it was played on is not known
O.UNKNOWN_PATCH=Patch.UNKNOWN
-- how much of a Scores or Scoreboard file holds its mission and players, of a DOPAMINE file is read at all, and of any file
O.HEAD,O.DOPAMINE,O.MAX=4096,65536,4194304
-- the most players a save can name
local PLAYERS=16
-- a save made within this many seconds before a mission held began is the same mission
O.SLACK=180

local function load(path)local ok,v=pcall(require,path);if ok and type(v)=="table"then return v end end
local function localized(key)
 if type(key)~="string"or type(Localize)~="function"then return end
 local ok,label=pcall(Localize,key)
 if ok and type(label)=="string"and label~=""and label~=key and not label:find("<unlocalized",1,true)then return label end
end
local function split(l)local t={};for v in (l..";"):gmatch("([^;]*);")do t[#t+1]=v end;return t end
local CLASSES={veteran=true,zealot=true,psyker=true,ogryn=true,adamant=true,broker=true,cryptic=true}
local FINISHED={won=true,lost=true}

function O.kind(path)
 local low=tostring(path):gsub("\\","/"):lower();low=low:match("^informationoverload/import/(.+)$")or low
 for _,f in ipairs(FOLDERS)do local unix=low:match(f[1]);if unix then return f[2],tonumber(unix)end end
end
function O.name(kind)return O.NAMES[kind]or tostring(kind)end
-- where a session id says a match came from: other mods' are "<mod>:<time>", Power DI's are its own
function O.source(id)local kind=tostring(id):match("^(%a+):%d+$");return kind and O.NAMES[kind]and kind or "power_di"end

-- a file's mission, result, length and players, or nil for one unfinished or unreadable; the end is the file's own time
function O.head(kind,text,unix)
 if type(text)~="string"or type(unix)~="number"then return nil end
 local e={kind=kind,unix=unix,stop=unix,id=kind..":"..unix,bytes=#text}
 if kind=="dopamine"then
  local kv={};for l in text:gmatch("[^\r\n]+")do local k,v=l:match("^([%w_]+)\t(.*)$");if k then kv[k]=v end end
  if not FINISHED[kv.outcome]then return nil end
  e.kv,e.map,e.won,e.seconds=kv,kv.mission_id,kv.outcome=="won",tonumber(kv.time)
 else
  local it=text:gmatch("[^\r\n]+");local m=split(it()or "")
  if m[1]~="#mission"or not FINISHED[m[5]]then return nil end
  e.map,e.won,e.seconds=m[2],m[5]=="won",tonumber(m[6])
  local p=split(it()or "");local n=p[1]=="#players"and tonumber(p[2])
  if not n or n<0 or n>PLAYERS then return nil end
  e.players={};for _=1,n do local l=it();if not l or l:sub(1,1)=="#"then break end;local q=split(l);if (q[2]or "")~=""then e.players[#e.players+1]={account=q[2],name=q[3]}end end
 end
 if type(e.map)~="string"or e.map==""or not e.seconds or e.seconds<0 or e.seconds>86400 then return nil end
 e.start=e.stop-math.floor(e.seconds)
 return e
end
-- the player's own account: the game's where any file names it, else the one in the most files, a tie settled by a DOPAMINE character name
function O.own(list,account)
 local count,names,dop={}, {}, {}
 for _,e in ipairs(list)do
  for _,p in ipairs(e.players or {})do count[p.account]=(count[p.account]or 0)+1;names[p.account]=names[p.account]or {};names[p.account][tostring(p.name)]=true end
  if e.kv and e.kv.player_name then dop[e.kv.player_name]=true end
 end
 if account~=nil and count[tostring(account)]then return tostring(account)end
 local most=0;for _,n in pairs(count)do most=math.max(most,n)end
 local top={};for a,n in pairs(count)do if n==most then top[#top+1]=a end end
 if #top==1 then return top[1]end
 local hit;for _,a in ipairs(top)do for name in pairs(names[a])do if dop[name]then if hit and hit~=a then return nil end;hit=a end end end
 return hit
end
-- a mission I/O records: no hub, training, Psykhanium, Expedition or survival mode
local MODES={coop_complete_objective=true,coop=true,havoc=true}
function O.mission(map)
 if type(map)~="string"or map:find("prologue",1,true)or map:find("psykhanium",1,true)or map:find("training",1,true)or map:find("shooting_range",1,true)or map:find("hub",1,true)or map:find("^exp_")then return false end
 local T=load("scripts/settings/mission/mission_templates");if not T or next(T)==nil then return true end
 local t=T[map];return type(t)=="table"and not t.is_hub and (t.game_mode_name==nil or MODES[t.game_mode_name]==true)
end
-- one mission two mods saved: the same map and result, ended within two minutes of each other
function O.same(a,b)return a.map==b.map and a.won==b.won and math.abs(a.stop-b.stop)<=120 end
-- a mission already held, begun while the saved one ran; one naming no map or result matches on what it does name
function O.held(e,start,map,won)return type(start)=="number"and (map==nil or map==e.map)and (won==nil or won==e.won)and start>=e.start-O.SLACK and start<=e.stop end
-- the saves of each mission together, the richest first
function O.groups(list)
 table.sort(list,function(a,b)if a.stop~=b.stop then return a.stop<b.stop end;return a.id<b.id end)
 local out={}
 for _,e in ipairs(list)do local into
  for i=#out,1,-1 do local g=out[i];if e.stop-g[1].stop>600 then break end
   for _,x in ipairs(g)do if x.id==e.id or O.same(x,e)then into=g;break end end;if into then break end
  end
  if into then into[#into+1]=e else out[#out+1]={e}end
 end
 for _,g in ipairs(out)do table.sort(g,function(a,b)if RANK[a.kind]~=RANK[b.kind]then return RANK[a.kind]>RANK[b.kind]end;return a.id<b.id end)end
 return out
end
function O.time(s)
 local y,mo,d,h,mi,se=tostring(s or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)[T ](%d%d):(%d%d):(%d%d)")
 if y and os and os.time then local ok,t=pcall(os.time,{year=tonumber(y),month=tonumber(mo),day=tonumber(d),hour=tonumber(h),min=tonumber(mi),sec=tonumber(se)});if ok then return t end end
end
-- the patch a match from then was played on: that of the player's own latest match from before it, none of theirs imported; one from before
-- their first, or with none to go by, goes under the unknown patch
function O.patches(history)
 local out={};for _,run in ipairs(history or {})do local c=type(run.context)=="table"and run.context;local t=O.time(run.started_at)
  if t and c and run.imported==nil and type(c.patch)=="string"and c.patch~=Patch.UNKNOWN then out[#out+1]={t,c.patch}end end
 table.sort(out,function(a,b)return a[1]<b[1]end);return out
end
function O.patch_at(list,t)
 local p;for _,e in ipairs(list)do if e[1]<=t then p=e[2]else break end end
 return p or Patch.UNKNOWN
end
-- a match comes in only with the player's class, the result, their kills and their damage
function O.complete(run)
 local c=type(run)=="table"and run.context;local d=c and type(run.damage)=="table"and type(run.damage.total)=="table"and run.damage.total.all
 return type(c)=="table"and CLASSES[c.class]==true and type(run.victory)=="boolean"and type(run.kills)=="number"and type(d)=="table"and type(d.total)=="number"
end

local DANGER={[1]="sedition",[2]="uprising",[3]="malice",[4]="heresy",[5]="damnation"}
local function danger(challenge,resistance)
 local Danger=load("scripts/utilities/danger")
 if Danger and type(Danger.danger_by_difficulty)=="function"and resistance then
  local ok,d=pcall(Danger.danger_by_difficulty,challenge,resistance)
  if ok and type(d)=="table"and type(d.name)=="string"and d.name~="undefined"then return d.name end
 end
 if challenge==5 and resistance==5 then return "auric"end
 return DANGER[challenge]
end
local function modifiers(id)
 local out,maelstrom={},false;if type(id)~="string"or id==""or id=="default"or id=="nil"then return out,false end
 local t=(load("scripts/settings/circumstance/circumstance_templates")or {})[id];local ui=type(t)=="table"and t.ui or {}
 if type(ui.icon)=="string"and ui.icon:find("maelstrom",1,true)then maelstrom=true end
 local label=localized(type(t)=="table"and t.display_name or ui.display_name);if label then out[id]=label end
 return out,maelstrom
end
local B64={};do local s="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";for i=1,64 do B64[s:byte(i)]=i-1 end end
local function unbase64(s)
 local out,n,bits={},0,0
 for i=1,#s do local v=B64[s:byte(i)];if v then n=n*64+v;bits=bits+6;if bits>=8 then bits=bits-8;local b=math.floor(n/2^bits);out[#out+1]=string.char(b);n=n-b*2^bits end end end
 return table.concat(out)
end
-- a value from a saved profile's serialized start: "s<length>:<key>" then "s" or "d", its length and the value
local function field(s,key)
 local tag="s"..#key..":"..key;local i=s:find(tag,1,true);if not i then return nil end
 local kind,len,at=s:match("^([sd])(%d+):()",i+#tag);len=tonumber(len);if not len then return nil end
 local v=s:sub(at,at+len-1);if #v<len then return nil end;return kind=="d"and tonumber(v)or v
end
-- only the profile's first bytes are decoded: the class, character and level come before the loadout
local function profile(b64)
 local s=unbase64(b64:sub(1,400));local class=field(s,"archetype_name");local id=field(s,"character_id")
 return {class=CLASSES[class]and class or nil,character=type(id)=="string"and id:match("^[%w%-]+$")and id or nil,level=tonumber(field(s,"current_level"))}
end
-- every row of a Scores file, each player's value by account id; a row present and missing a player is a 0 for them
local function parse(text,pause)
 local rows,players,profiles,cur,want={}, {}, {},nil,0;local n=0
 for l in text:gmatch("[^\r\n]+")do n=n+1;if pause and n%500==0 then pause()end
  if want>0 and l:sub(1,1)~="#"then want=want-1;local q=split(l);if (q[2]or "")~=""then players[#players+1]={i=tonumber(q[1]),account=q[2],name=q[3]}end
  elseif l:sub(1,1)=="#"then cur=nil;want=0;local p=split(l)
   if p[1]=="#players"then want=math.min(tonumber(p[2])or 0,PLAYERS)
   elseif p[1]=="#profile_v1"and tonumber(p[2])and p[3]then profiles[tonumber(p[2])]=p[3]
   elseif p[1]=="#row"and p[2]then cur={id=p[2],plugin=p[10],lines=tonumber(p[4])or 0,values={}};rows[p[2]]=cur end
  elseif cur then local q=split(l);local v=tonumber(q[2]);if q[1]~=""and v and v==v and v>=0 and v<math.huge then cur.values[q[1]]=v;cur.seen=true end end
 end
 return rows,players,profiles
end
local GROUP={plugin_lesser_enemies="normal",plugin_melee_ranged_threats="elite",plugin_special_threats="special",plugin_disabler_threats="special",plugin_boss_threats="boss"}
local function base_context(e,o)
 local T=load("scripts/settings/mission/mission_templates")or {};local t=T[e.map]
 return {mission_instance=e.id,mission_name=e.map,mission_display_name=type(t)=="table"and localized(t.mission_name)or e.kv and e.kv.mission_display or e.map,
  mode="non-havoc",patch=o.patch,solo=false,grenade=false,explosive=false,category="melee",weapon="unknown-weapon",character="unknown-character",
  teammates={},operative_roster={},operative_identities={}}
end
local function new_run(e,c)
 local run={started_at=os.date("%Y-%m-%d %H:%M:%S",e.start),victory=e.won,imported={from=e.kind,source=e.kind,session=e.id,stop=e.stop,class_from=e.class_from},
  exploded=false,failed={},players_left=0,context=c,incidents={personal={},team={},members={}}}
 -- the length the mod saved, marked as an estimate as no clock of I/O's timed it
 if e.won and e.seconds>0 then run.completion_time={seconds=e.seconds,source=Times.ESTIMATE}end
 return run
end
local function bucket(reported,useful,overkill)
 return {reported=reported,useful=useful or 0,overkill=overkill or 0,unknown=math.max(0,reported-(useful or 0)-(overkill or 0))}
end

local function dopamine(e,o)
 local kv=e.kv;local function n(k)local v=tonumber(kv[k]);return v and v==v and v>=0 and v<math.huge and v or nil end
 local c=base_context(e,o);local class=CLASSES[kv.archetype]and kv.archetype or "unknown-class"
 c.class,c.character_name=class,kv.player_name
 if kv.is_havoc=="1"and n("havoc_rank")and n("havoc_rank")>0 then c.mode="havoc";c.difficulty=tostring(math.floor(n("havoc_rank")))
 else c.difficulty=kv.is_auric=="1"and n("difficulty")==5 and "auric"or DANGER[n("difficulty")]or tostring(kv.difficulty or "unknown-difficulty")end
 c.circumstance=kv.circumstance_name~="default"and kv.circumstance_name or nil
 c.modifiers=modifiers(kv.circumstance_name);if kv.is_maelstrom=="1"then c.maelstrom=true end
 local run=new_run(e,c)
 run.kills=n("kills")
 local k={};for f,key in pairs({elite="elite_kills",special="special_kills",boss="boss_kills"})do k[f]=n(key)end
 if next(k)then run.kill_categories=k end
 if n("damage")then run.damage={dot_version=1,total={all={total=n("damage")}}}end
 local downs=n("downs");if downs then run.incidents.personal.downs=downs;run.incidents.team.downs=downs;if downs>0 then run.failed.knocked_down=true end end
 -- the player's own row, under their account where the other mods' saves name it
 if o.own then local id=o.own
  c.operative_roster[id]={name=kv.player_name,class=class,account_id=o.own,personal=true,present=true}
  c.operative_identities[id]={name=kv.player_name,class=class,human=true,personal=true}
  if kv.player_name then c.teammates[kv.player_name]=class end
  if n("damage")then
   local p={class=class,personal=true,groups={other={unknown=bucket(n("damage"))}}}
   if n("boss_damage")then p.boss=bucket(n("boss_damage"))end
   if n("headshots")then p.hits={weakspot=n("headshots"),critical=0}end
   local kinds={};for kind,key in pairs({horde="regular_damage",elite="elite_damage",special="special_damage",boss="boss_damage"})do if n(key)then kinds[kind]=bucket(n(key))end end
   if next(kinds)then p.kinds=kinds end
   run.team_damage={version=1,members={[id]=p},basis="other_mods",boss_recorded=n("boss_damage")and true or nil}
  end
 end
 return run
end

-- every player's figures from a Scores or Scoreboard save into run: the roster by account, damage, kills and kills by enemy, and with mates
-- the teammates' alone, the player's own staying the run's; false when the save does not name the player
local function squad(run,text,o,pause,mates)
 local rows,players,profiles=parse(text,pause)
 local c,own=run.context,false
 for _,p in ipairs(players)do if p.account==o.own then own=true end end
 if not own then return false end
 -- each player's figure from the first of the rows that has it, nil where none of them is in the file; older Scoreboard saves name some apart
 local function row(...)for _,id in ipairs({...})do local r=rows[id];if r and r.seen then return r end end;for _,id in ipairs({...})do if rows[id]then return rows[id]end end end
 local function get(acct,...)local r=row(...);return r and (r.values[acct]or 0)end
 local function sum(acct,a,b)local x,y=rows[a],rows[b];if not (x and x.seen or y and y.seen)then return nil end;return (x and x.values[acct]or 0)+(y and y.values[acct]or 0)end
 local breeds={};for id,r in pairs(rows)do if GROUP[r.plugin]and (id:find("^chaos_")or id:find("^cultist_")or id:find("^renegade_"))then breeds[#breeds+1]=r end end
 table.sort(breeds,function(a,b)return a.id<b.id end)
 local catalog=Catalog.catalog and (function()local ok,v=pcall(Catalog.catalog);return ok and type(v)=="table"and v or {}end)()or {}
 local team_damage=run.team_damage or {version=1,members={},basis="other_mods"};team_damage.shield_partition=true
 local party,counts=run.party_records or {version=2,fixed_roles=true,members={}},run.enemy_kill_counts or {members={}}
 local stats=run.incidents
 for _,p in ipairs(players)do local a=p.account;local personal=a==o.own
  if not (mates and personal)then
   local prof=p.i and profiles[p.i]and profile(profiles[p.i])or {}
   local id=prof.character or a;local class=prof.class
   -- a class the save's own profile gives is not one taken from a DOPAMINE copy
   if personal then c.class=class or o.class or "unknown-class";c.character=prof.character or "unknown-character";c.character_name=p.name;if class then run.imported.class_from=nil end;class=c.class end
   c.operative_roster[id]={name=p.name,class=class,level=prof.level,account_id=a,personal=personal,present=true}
   c.operative_identities[id]={name=p.name,class=class,human=true,personal=personal}
   if p.name and p.name~=""then c.teammates[p.name]=class or true end
   -- kills by enemy, from the rows named after each enemy
   local kills={total=0,boss=0,elite=0,special=0,horde_melee=0,horde_ranged=0};local by={};local typed=0
   for _,r in ipairs(breeds)do local n=r.values[a]or 0
    if n>0 then local entry=catalog[r.id];local group=entry and entry.group;group=group=="horde"and "normal"or group or GROUP[r.plugin]
     local ranged=entry and entry.horde_type=="ranged"or false
     local kind=group=="normal"and (Grouping.trash_ranged(r.id,ranged)and "horde_ranged"or "horde_melee")or group
     kills[kind]=(kills[kind]or 0)+n;typed=typed+n
     local sub=Grouping.classify(r.id,group,ranged);local key=r.id..":"..tostring(sub or group)
     by[key]={enemy=r.id,label=Catalog.name(r.id),group=group,subgroup=sub,count=n}
    end
   end
   -- a kill row with no lines at all is left unread, as Scores writes its total kills that way
   local total=sum(a,"melee_kills","ranged_kills")or sum(a,"melee_killed","ranged_killed")or rows.kills and rows.kills.seen and (rows.kills.values[a]or 0)or #breeds>0 and typed or nil
   kills.total=total or typed
   party.members[id]={class=class,personal=personal,kills=kills,best={}}
   if next(by)then counts.members[id]={personal=personal,class=class,enemy_kills=by}end
   if personal then run.kills=total
    local k={};for _,f in ipairs({"horde_melee","horde_ranged","elite","special","boss"})do if kills[f]>0 then k[f]=kills[f]end end
    if #breeds>0 then run.kill_categories=k end
   end
   -- damage: the total, what landed on health and what went past it
   local useful,over=get(a,"actual_damage_dealt"),get(a,"overkill_damage_dealt")
   local dealt=rows.damage_dealt and rows.damage_dealt.seen and rows.damage_dealt.values[a]or useful and over and useful+over
   if dealt then local tp={class=class,personal=personal,groups={other={unknown=bucket(dealt,useful,over)}}}
    local boss=get(a,"boss_damage_dealt");if boss then tp.boss=bucket(boss,boss,0);team_damage.boss_recorded=true end
    local ws,cr=get(a,"weakspot_damaging_hits","weakspot_hits"),get(a,"critical_damaging_hits","critical_hits")
    if ws or cr then tp.hits={weakspot=ws or 0,critical=cr or 0};team_damage.hit_counts=true end
    team_damage.members[id]=tp
    if personal then run.damage={dot_version=1,total={all={total=dealt,useful=useful,overkill=over}}}end
   end
   -- downs and deaths, with the player's own; a squad alone leaves them out, as the player's own come from another save
   if not mates then for field,row_id in pairs({downs="times_downed",deaths="deaths"})do local n=get(a,row_id)
    if n then stats.team[field]=(stats.team[field]or 0)+n
     if personal then stats.personal[field]=n;if n>0 then run.failed[field=="downs"and "knocked_down"or "died"]=true end
     else local mb=stats.members[id]or {class=class,counts={}};stats.members[id]=mb;mb.counts[field]=n end
    end
   end end
  end
 end
 if next(team_damage.members)then run.team_damage=team_damage end
 run.party_records=party;if next(counts.members)then run.enemy_kill_counts=counts end
 return true
end
local function board(e,text,o,pause)
 local m=split(text:match("^[^\r\n]*")or "")
 local challenge,resistance,havoc=tonumber(m[3]),tonumber(m[7]),tonumber(m[8])
 local c=base_context(e,o)
 if havoc and havoc>0 then c.mode="havoc";c.difficulty=tostring(math.floor(havoc))else c.difficulty=danger(challenge,resistance)or tostring(m[3]or "unknown-difficulty")end
 c.circumstance=m[4]~="default"and m[4]~=""and m[4]~="nil"and m[4]or nil
 local mods,maelstrom=modifiers(m[4]);c.modifiers=mods;c.maelstrom=maelstrom or nil
 local run=new_run(e,c)
 if not squad(run,text,o,pause)then return nil,"no own player"end
 return run
end

-- e: a file's head; text: the whole file, for Scores; o: own, the player's account, class, a class to fall back on, patch, and for DOPAMINE
-- squad, the whole of a Scoreboard save of the same mission, whose teammates it gains
function O.convert(e,text,o,pause)
 if type(e)~="table"or e.kind=="scoreboard"or not O.mission(e.map)then return nil,"not a mission"end
 o=o or {}
 if type(o.patch)~="string"then return nil,"no patch"end
 if e.kind=="dopamine"then local run=dopamine(e,o)
  -- the player's own kills stand in the party's records beside the teammates', as DOPAMINE gives them
  if run and o.own and type(o.squad)=="string"then local k=run.kill_categories or {}
   run.party_records={version=2,fixed_roles=true,members={[o.own]={class=run.context.class,personal=true,kills={total=run.kills or 0,boss=k.boss or 0,elite=k.elite or 0,special=k.special or 0,horde_melee=0,horde_ranged=0},best={}}}}
   if squad(run,o.squad,o,pause,true)then run.imported.squad_from="scoreboard"else run.party_records=nil end
  end
  return run
 end
 if type(text)~="string"then return nil,"unreadable"end
 return board(e,text,o,pause)
end
return O
