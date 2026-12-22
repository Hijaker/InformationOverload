-- Information Overload: Biggest Single-Target Hits saved too high, put right once. A swing or shot through several enemies of one body
-- was saved as one hit on one of them. A match's own file holds every hit the server reported for the player (combat_timeline), by the
-- damage profile that dealt it: where that list is whole, a weapon's biggest hit is the biggest of its own profiles' there, and an armour's
-- the biggest no higher than what was saved. The list names no enemy, so an enemy's figure comes down to the most its hit can have been.
-- Where the list is missing or not whole, the figures come down to the biggest hit the server reported for the player with any weapon,
-- which the match keeps on its own (party_records). Nothing else in the match changes, and nothing goes below what was truly dealt.
return function(History,PartyWeapon,Blitz,template)
 local S={}
 -- a match begun since each enemy of an attack is told apart has this on its context, and is left as it is
 S.MARK="single_hits_v1"
 -- the highest match number looked at, and that a match was changed and the statistics are to be counted again
 S.DONE,S.OWED="single_hits_checked","single_hits_recount"
 -- Weapons whose one attack can truly hit one enemy more than once, so the sum may stand above any one report and nothing in the match
 -- tells it from a cleave: shotgun shells, blades that stick and saw, two blades in one swing, a slash that follows the swing, a beam.
 local SEVERAL={"^shotgun_","^shotpistol_","^ogryn_rippergun_","^ogryn_thumper_","^chainaxe_","^chainsword_","^combataxe_p3_","^crowbar_","^saw_",
  "^forcesword_","^powermaul_p1_","^dual_shivs_","^transonic_","^cryptic_transonic_claw","^meltagun_"}
 local EXECUTION="\0execution"
 local function several(weapon)
  if type(weapon)~="string"then return true end
  for _,p in ipairs(SEVERAL)do if weapon:find(p)then return true end end
  return false
 end
 local function figure(e)return e.name=="single_hit"and type(e.value)=="number"and not several(e.context and e.context.weapon)end
 -- true when a match may hold one; read from its line alone
 function S.wants(run)
  local c=type(run)=="table"and run.context
  if type(c)~="table"or c[S.MARK]or run.imported or run.collector_faults or type(run.contributions)~="table"then return false end
  for _,e in ipairs(History.entries(run.contributions,"best",true))do if figure(e)then return true end end
  return false
 end
 -- the biggest hit the server reported for the player, with what it was, nil when the match does not hold it
 local function reported(run)
  local p,c=run.party_records,run.context;local members=type(p)=="table"and p.members;if type(members)~="table"then return nil end
  local top
  for id,m in pairs(members)do
   if tostring(id)==tostring(c.character)or type(m)=="table"and m.personal==true then
    local b=type(m)=="table"and type(m.best)=="table"and m.best.single_hit;local v=type(b)=="table"and b.value
    if type(v)=="number"and v>0 and v==v and v<math.huge and (not top or v>top.value)then top=b end
   end
  end
  return top
 end
 -- The match's hits as {profile, attack type, how often each figure was dealt}, and whether every hit is there: none dropped, lost to a
 -- clock that ran back or left out for want of its enemy, every part of a rejoin's, and the player's biggest among them
 local function hits_of(run,top,pause)
  local t=run.combat_timeline;local segments=type(t)=="table"and t.segments;if type(segments)~="table"or not segments[1]then return nil,false end
  local kinds,by,whole,walked,found={},{},#segments>=(tonumber(run.segments)or 1),0,top==nil
  for _,s in ipairs(segments)do
   local c,h,names,types,results=s.coverage or {},s.hits,s.profiles or {},s.attack_types or {},s.results or {}
   local events=type(s.events)=="table"and s.events;local d,k,list
   if not events then
    if type(h)~="table"or type(h.d)~="table"or type(h.k)~="table"or type(h.kinds)~="table"then return nil,false end
    d,k,list=h.d,h.k,h.kinds
   end
   local n=#(events or d)
   if c.reports~=n or c.dropped~=0 or c.clock_errors~=0 or (c.unresolved_target_reports or 0)~=0 then whole=false end
   local function kind(p,a,r,flags)
    local name,attack=names[p],types[a]
    -- an execution is reported at all the enemy's health, and is no hit of any weapon
    if results[r]=="died"and attack=="melee"and (name=="killing_blow"or name=="default"and math.floor((flags or 0)/2)%2==1)then name=EXECUTION end
    local key=tostring(name).."|"..tostring(attack);local x=by[key]
    if not x then x={profile=name,attack=attack,n={}};by[key]=x;kinds[#kinds+1]=x end
    return x.n
   end
   local at={};if list then for i,x in ipairs(list)do at[i]=kind(x[1],x[2],x[3],x[4])end end
   for i=1,n do
    local v,to
    if events then local e=events[i];v,to=e[2],kind(e[4],e[5],e[6],e[7])else v,to=d[i],at[k[i]]end
    if type(v)~="number"or not to then return nil,false end
    to[v]=(to[v]or 0)+1
    if not found and math.abs(v-top.value)<=.5 then found=true end
    walked=walked+1;if pause and walked%10000==0 then pause()end
   end
  end
  return kinds,whole and found
 end
 -- true when a kind of hit may be a weapon's in a melee or ranged attack: left out only when it is known to be something else's
 local function sets_of(name)local t=template and template(name);if type(t)=="table"then return PartyWeapon.profiles(t),PartyWeapon.slot(t)end end
 local function may_be(weapon,category,x,others)
  if x.attack~="melee"and x.attack~="ranged"or x.profile==EXECUTION then return false end
  local own,slot=sets_of(weapon);if not own then return true end
  if own[x.profile]then return slot~="ranged"or x.attack==category end
  if Blitz.profiles[x.profile]and not Blitz.templates[weapon]then return false end
  for name in pairs(others)do if name~=weapon then local set=sets_of(name);if set and set[x.profile]then return false end end end
  return true
 end
 local function group_of(x)return table.concat({tostring(x.weapon),tostring(x.category),tostring(x.explosive),tostring(x.grenade)},"|")end
 local function highest(list)local n;for _,e in ipairs(list)do if e.name=="single_hit"and type(e.value)=="number"then n=math.max(n or 0,e.value)end end;return n end
 local function named(e,enemy)local x={};for k,v in pairs(e.context)do x[k]=v end;if enemy~=x.enemy then x.enemy_id=nil end;x.enemy=enemy;return x end
 -- one match put right, its file read; true when a figure moved. pause is called now and then while its hits are read, and the match is only
 -- changed after the last. A changed part is a new table, as a save tells a change by its table
 function S.fix(run,pause)
  if not S.wants(run)then return false end
  local top=reported(run);local kinds,whole=hits_of(run,top,pause)
  if not top and not whole then return false end
  local old=run.contributions;local best,armour=History.entries(old,"best"),History.entries(old,"armour")
  local others={};for _,e in ipairs(best)do local w=e.context and e.context.weapon;if type(w)=="string"then others[w]=true end end
  -- a weapon's profiles are looked for once, each in a step of its own
  for name in pairs(others)do sets_of(name);if pause then pause()end end
  -- each weapon's attacks of one category: the figures its hits can have, highest first, and who took the highest where that is known
  local groups={}
  local function group(x)
   local id=group_of(x);local g=groups[id];if g then return g end
   g={values={}};groups[id]=g
   local n={};for _,k in ipairs(kinds or {})do if may_be(x.weapon,x.category,k,others)then for v,times in pairs(k.n)do if v>0 then n[v]=(n[v]or 0)+times end end end end
   for v in pairs(n)do g.values[#g.values+1]=v end;table.sort(g.values,function(a,b)return a>b end)
   -- the player's biggest reported hit is this weapon's when only one hit in the match was that big and the weapon's own profile dealt it
   if top and (top.category=="melee"or top.category=="ranged")and top.category==x.category and type(top.enemy)=="string"and top.enemy~="Unknown Enemy"then
    local times,mine=0,false;local own=sets_of(x.weapon)
    for _,k in ipairs(kinds or {})do if k.attack=="melee"or k.attack=="ranged"then for v,c in pairs(k.n)do if math.abs(v-top.value)<=.5 then times=times+c;mine=own~=nil and own[k.profile]and k.attack==x.category and k.profile end end end end
    if mine then for name in pairs(others)do local set=name~=x.weapon and sets_of(name);if set and set[mine]then mine=false;break end end end
    if times==1 and mine and math.abs((g.values[1]or 0)-top.value)<=.5 then g.owner=top.enemy end
   end
   return g
  end
  for _,list in ipairs({best,armour})do for _,e in ipairs(list)do if figure(e)and whole and not group(e.context).values[1]then whole=false end end end
  if not top and not whole then return false end
  local function below(g,v)for _,x in ipairs(g.values)do if x<=v+.5 then return x end end end
  local moved_best,moved_armour=false,false
  local function most(e,g,exact)
   local v=e.value
   if not whole then return v>top.value+.5 and top.value or v end
   local high=g.values[1]
   -- another enemy took the one hit that big
   if not exact and g.owner and v>=high-.5 and e.context.enemy~=g.owner then return math.min(v,g.values[2]or high)end
   if v>high+.5 then return high end
   -- an armour's saved figure is never below its best, so one that is no hit in the list comes down to the next that is. An enemy's can be:
   -- enemies of one body shared a name in a swing
   local x=exact and below(g,v);return x and x<v-.5 and x or v
  end
  -- the match's list with the figures that moved after those that did not, as the first of equals names a record; where only moved ones are left
  -- at a weapon's highest, its enemy is the one the server reported, or none
  local first,heads,blank,rest,tops={},{},{},{},{}
  for _,e in ipairs(best)do
   if figure(e)then
    local g=group(e.context);local v=most(e,g);local to=e
    if v<e.value-.5 then to={context=e.context,name=e.name,value=v};moved_best=true;rest[#rest+1]=to else first[#first+1]=e end
    local t=tops[g];if not t then t={was=e.value,stays=0};tops[g]=t;tops[#tops+1]=g end
    t.was,t.any=math.max(t.was,e.value),e
    -- a record goes to the higher figure however close, so the two are told apart to the last digit
    if to==e then t.stays=math.max(t.stays,v)else if not t.moved or v>t.moved.value then t.moved=to end;if g.owner and e.context.enemy==g.owner then t.owned=to end end
   else first[#first+1]=e end
  end
  for _,g in ipairs(tops)do local t=tops[g];local high=math.max(t.stays,t.moved and t.moved.value or 0)
   -- the biggest was saved under another enemy's name alone
   if moved_best and g.owner and t.was>=top.value-.5 and high<top.value-.5 then heads[#heads+1]={context=named(t.any,g.owner),name="single_hit",value=top.value}
   elseif t.moved and t.moved.value>t.stays then
    if t.owned then for i,e in ipairs(rest)do if e==t.owned then table.remove(rest,i);break end end;heads[#heads+1]=t.owned
    elseif g.owner and math.abs(high-top.value)<=.5 then heads[#heads+1]={context=named(t.moved,g.owner),name="single_hit",value=high}
    else blank[#blank+1]={context=named(t.moved,nil),name="single_hit",value=high}end
   end
  end
  -- an armour's record keeps its enemy only while its figure stands, or when no other armour can have taken the hit
  local reach={}
  for _,e in ipairs(armour)do if figure(e)then local g=group(e.context);local high=whole and g.values[1]or top.value;if e.value>=high-.5 then if reach[g]==nil then reach[g]=e.armour elseif reach[g]~=e.armour then reach[g]=false end end end end
  local plates={}
  for i,e in ipairs(armour)do plates[i]=e
   if figure(e)then local g=group(e.context);local v=most(e,g,true)
    if v<e.value-.5 then moved_armour=true
     plates[i]={context=named(e,g.owner and reach[g]and math.abs(v-top.value)<=.5 and g.owner or nil),armour=e.armour,name=e.name,value=v}
    end
   end
  end
  if not moved_best and not moved_armour then return false end
  local list=first;for _,part in ipairs({heads,blank,rest})do for _,e in ipairs(part)do list[#list+1]=e end end
  local c={};for k,v in pairs(old)do c[k]=v end
  c.best,c.armour=moved_best and list or best,plates
  if old.version==2 or old.version==3 then c.version=1;for _,k in ipairs({"shared","contexts","context_keys","best_entries","armour_entries"})do c[k]=nil end;c=History.pack(c)end
  -- the match's own best is the highest of its entries, so it follows them
  local was,now,r=highest(History.entries(old,"best",true)),highest(c.best or History.entries(c,"best",true)),run.records
  if moved_best and type(r)=="table"and type(r.single_hit)=="number"and was and now and math.abs(r.single_hit-was)<=.5 and now<r.single_hit then
   local x={};for k,v in pairs(r)do x[k]=v end;x.single_hit=now;run.records=x
  end
  run.contributions=c
  return true
 end
 return S
end
