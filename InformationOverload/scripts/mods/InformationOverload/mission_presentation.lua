local mod=get_mod("information_overload")
local Roster=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/operative_roster")
local Identity=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/player_identity")
local Catalog=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/enemy_catalog")
local P={}
-- the oldest matches saved no identities, only each teammate's character name and class: a class held by one teammate and one listed player names that player, and a teammate no listed player can be is listed by name
local function teammates(c,members)
    local named,extra,names,held={},{},{},{}
    if type(c.teammates)~="table"or next(c.operative_identities or {})or next(c.operative_roster or {})then return named,extra end
    for name,class in pairs(c.teammates)do if type(name)=="string"and name~=c.character_name and type(class)=="string"and not Identity.is_bot({name=name})then names[class]=names[class]or {};table.insert(names[class],name)end end
    for id,m in pairs(members or {})do id=tostring(id);if type(m)=="table"and type(m.class)=="string"and id~="unknown_operative"and not id:find("bot_%d+$")then held[m.class]=held[m.class]or {};table.insert(held[m.class],id)end end
    for class,list in pairs(names)do local ids=held[class]
        if not ids then for _,name in ipairs(list)do extra[name]=class end elseif #ids==1 and #list==1 then named[ids[1]]=list[1]end
    end
    return named,extra
end
function P.people(run,R)
    local c=run.context;local stats=R.incident_counts and R.incident_counts(run)or run.incidents or {personal={},members={}}
    local named,extra=teammates(c,stats.members)
    local list={{name=c.character_name or "Your operative",counts=stats.personal or {},personal=true}}
    for id,person in pairs(stats.members or {}) do
        local identity=c.operative_identities and c.operative_identities[id]
        if not identity or not Identity.is_bot(identity)then list[#list+1]={name=identity and identity.name or named[tostring(id)]or R.class_name(person.class),counts=person.counts or {},id=id,class=person.class,character=named[tostring(id)]}end
    end
    local known={};for _,p in ipairs(list) do if p.id then known[p.id]=true end end
    for id,identity in pairs(c.operative_identities or {}) do if not identity.personal and not known[id] and not Identity.is_bot(identity)then list[#list+1]={name=identity.name or R.class_name(identity.class),id=id,counts={}} end end
    for name,class in pairs(extra)do list[#list+1]={name=name,id=name,class=class,counts={},character=name}end
    for _,p in ipairs(list)do p.name=P.name(c,p.personal and tostring(c.character)or p.id,R,p.class,p.character)end
    table.sort(list,function(a,b)if a.personal~=b.personal then return a.personal==true end;return a.name<b.name end)
    return list
end
function P.name(c,id,R,fallback,character)
 id=tostring(id or "");if id=="unknown_operative"then return "Unknown Operative"end;local saved=c.operative_identities and c.operative_identities[id]or {};local roster=c.operative_roster and c.operative_roster[id]or {};local identity={}
 for k,v in pairs(roster)do identity[k]=v end;for k,v in pairs(saved)do identity[k]=v end
 identity.name=identity.name or character or id==tostring(c.character)and c.character_name or nil
 if not (identity.name or identity.steam_name or identity.friend_name)then identity.name=id==tostring(c.character)and "Your Operative"or "Name Unavailable"end
 identity.class=identity.class or fallback or (id==tostring(c.character)and c.class)
 -- a tracked player goes by Steam name as a friend does, as Match History's Played With names them, Steam read by the id another match tied their account to
 local data=type(R)=="table"and R.data;if data then Identity.learn(data)end
 local key=Identity.key(identity);if key then identity.steam_id=identity.steam_id or Identity.steam_id(key)end
 local tracked=data and data.friend_tracking and data.friend_tracking.tracked
 return Roster.label(identity,R,key and tracked and Identity.lookup(tracked,key)and true)
end
-- a match's friendly fire for the mission page: each operative's total, murders and suicides, and whom they hit
local function whole(n)return tonumber(string.format("%.0f",n or 0))end
function P.friendly_fire_data(R,index)
 local out={people={},notes={}};local run=R.data.run_history[tonumber(index)];if not run then return out end
 local c=run.context;local people=P.people(run,R)
 if run.friendly_fire_pairs and run.friendly_fire_pairs.unknown_operative then local counts={friendly_fire=0,murders=0,suicides=0};for _,row in pairs(run.friendly_fire_pairs.unknown_operative)do counts.friendly_fire=counts.friendly_fire+(row.damage or 0);counts.murders=counts.murders+(row.murders or 0);counts.suicides=counts.suicides+(row.suicides or 0)end;people[#people+1]={id="unknown_operative",name="Unknown Operative",counts=counts}end
 local incomplete=run.resumed==true or run.interrupted==true or run.detail_incomplete and run.detail_incomplete.friendly_fire
 for _,p in ipairs(people)do local id=p.personal and tostring(c.character)or p.id;local sums={damage=0,murders=0,suicides=0};for _,pair in pairs(run.friendly_fire_pairs and run.friendly_fire_pairs[id]or {})do for field in pairs(sums)do sums[field]=sums[field]+(pair[field]or 0)end end
 if (p.counts.friendly_fire or 0)>sums.damage+.01 or (p.counts.murders or 0)>sums.murders or (p.counts.suicides or 0)>sums.suicides then incomplete=true end end
 local pair_damage=0;for _,victims in pairs(run.friendly_fire_pairs or {})do for _,row in pairs(victims)do pair_damage=pair_damage+(row.damage or 0)end end;if (run.incidents and run.incidents.team and run.incidents.team.friendly_fire or 0)>pair_damage+.01 then incomplete=true end
 if incomplete then out.notes[1]="Friendly Fire data is incomplete for this match."end
 for _,p in ipairs(people)do
  local id=p.personal and tostring(c.character)or p.id
  local cur={name=p.name,ff=whole(p.counts.friendly_fire),murders=0,suicides=0,rows={}};out.people[#out.people+1]=cur
  local rows={};for victim,row in pairs(run.friendly_fire_pairs and run.friendly_fire_pairs[id]or {})do rows[#rows+1]={name=P.name(c,victim,R),row=row}end;table.sort(rows,function(a,b)return a.name<b.name end)
  for _,e in ipairs(rows)do local row=e.row;local r={name=e.name};cur.rows[#cur.rows+1]=r
   if (row.damage or 0)>0 then r.Damage=whole(row.damage)end;if (row.murders or 0)>0 then r.Murders=row.murders end;if (row.suicides or 0)>0 then r.Suicides=row.suicides end end
  if #rows==0 then cur.murders=p.counts.murders or 0;cur.suicides=p.counts.suicides or 0 end
 end
 return out
end
-- a match's downs, deaths and pickups for the mission page: what downed each operative, who picked up whom, and what has no known cause or teammate
function P.deaths_data(R,index)
 local out={notes={},deaths={},pickups={},unknown={}};local run=R.data.run_history[tonumber(index)];if not run then return out end
 local c=run.context;local grouped,unknown,seen={},{},{}
 local function missing(name,field,n)if n>0 then unknown[name]=unknown[name]or {};unknown[name][field]=(unknown[name][field]or 0)+n end end
 for _,e in ipairs(run.lethality_events or {})do
  local name=P.name(c,e.personal and tostring(c.character)or e.victim,R,e.class);local known=false
  local id=e.personal and ""or tostring(e.victim);local at=seen[id]or {downs=0,deaths=0};seen[id]=at;local field=e.outcome=="down"and "downs"or "deaths";at[field]=at[field]+1
  local named={}
  for _,source in ipairs(e.sources or {})do local saved=source.label or "Unknown Cause";local label=Catalog.current(source.enemy,saved);local is_unknown=source.group=="unknown"or source.enemy=="unknown_cause"or saved:lower()=="unknown cause"
   if is_unknown then elseif named[label]then known=true else named[label]=true;known=true;grouped[name]=grouped[name]or {};local group=grouped[name];local counts=group[label]or {downs=0,deaths=0};group[label]=counts;if e.outcome=="down"then counts.downs=counts.downs+1 else counts.deaths=counts.deaths+1 end end
  end
  if not known then missing(name,e.outcome=="down"and "downs"or "deaths",1)end
 end
 local people=P.people(run,R);local pickups=run.incidents and run.incidents.team and run.incidents.team.pickups or 0
 local capture=c.detail_capture and c.detail_capture.pickups;local incomplete=run.resumed==true or run.interrupted==true or run.detail_incomplete and run.detail_incomplete.pickups
 local linked,known_states=0,0
 for actor,targets in pairs(run.pickup_pairs or {})do for victim,n in pairs(targets)do linked=linked+n;local state=run.pickup_states and run.pickup_states[actor]and run.pickup_states[actor][victim];known_states=known_states+(state and ((state.knocked_down or 0)+(state.hogtied or 0)+(state.unknown or 0))or 0)end end
 local bots=run.incidents and run.incidents.bot_pickups or 0
 local unattributed=run.incidents and run.incidents.unattributed_pickups or 0
 if pickups>0 and (known_states<linked or linked+bots+(capture and unattributed or 0)<pickups)then incomplete=true end
 if incomplete then out.notes[1]="Pickup data is incomplete for this match."end
 local names={};for name in pairs(grouped)do names[#names+1]=name end;table.sort(names)
 for _,name in ipairs(names)do local cur={name=name,rows={}};out.deaths[#out.deaths+1]=cur;local enemies={};for enemy in pairs(grouped[name])do enemies[#enemies+1]=enemy end;table.sort(enemies)
  for _,enemy in ipairs(enemies)do local e=grouped[name][enemy];cur.rows[#cur.rows+1]={label=enemy,Downs=e.downs>0 and e.downs or nil,Deaths=e.deaths>0 and e.deaths or nil}end
 end
 out.total=pickups..(bots>0 and " ("..bots.." By Bot)"or "")
 local actors={};for actor in pairs(run.pickup_pairs or {})do actors[#actors+1]=actor end;table.sort(actors,function(a,b)return P.name(c,a,R)<P.name(c,b,R)end)
 for _,actor in ipairs(actors)do local actor_name=P.name(c,actor,R);local targets={}
  for target,n in pairs(run.pickup_pairs[actor])do local state=run.pickup_states and run.pickup_states[actor]and run.pickup_states[actor][target];local identified=c.operative_identities and c.operative_identities[target]or c.operative_roster and c.operative_roster[target]or tostring(target)==tostring(c.character)
   if not identified or state and (state.unknown or 0)==n then missing(actor_name,"pickups",n)else targets[#targets+1]={name=P.name(c,target,R),count=n,state=state}end
  end
  table.sort(targets,function(a,b)return a.name<b.name end)
  local cur={name=actor_name,rows={}};if #targets>0 then out.pickups[#out.pickups+1]=cur end
  for _,target in ipairs(targets)do local r={name=target.name};cur.rows[#cur.rows+1]=r;local st=target.state
   if st then if (st.knocked_down or 0)>0 then r["Down Pickups"]=st.knocked_down end;if (st.hogtied or 0)>0 then r["Hogtie Pickups"]=st.hogtied end;if (st.unknown or 0)>0 then missing(actor_name,"pickups",st.unknown)end else r.Pickups=target.count end end
 end
 for _,person in ipairs(people)do local id=person.personal and tostring(c.character)or person.id;local paired=0;for _,n in pairs(run.pickup_pairs and run.pickup_pairs[id]or {})do paired=paired+n end;missing(person.name,"pickups",math.max(0,(person.counts.pickups or 0)-paired))end
 -- downs and deaths counted with no event kept to say what did them, as an import or an older match has them; one its save never counted is not known
 for _,person in ipairs(people)do local at=seen[person.personal and ""or tostring(person.id)]or {}
  for _,field in ipairs({"downs","deaths"})do local n=person.counts[field]or 0;missing(person.name,field,math.max(0,n-(at[field]or 0)))
   if R.incident_count and R.incident_count(run,person.counts,field)==nil then out.unsaved=true;if unknown[person.name]then unknown[person.name][field]=false end end end
 end
 out.no_pickups=type(run.imported)=="table"and R.incident_count and R.incident_count(run,run.incidents and run.incidents.team,"pickups")==nil
 missing("Unknown Operative","pickups",run.incidents and run.incidents.unattributed_pickups or 0)
 local names2={};for name in pairs(unknown)do names2[#names2+1]=name end;table.sort(names2)
 for _,name in ipairs(names2)do local cur={name=name,rows={}};out.unknown[#out.unknown+1]=cur;local values=unknown[name]
  for _,field in ipairs({{"downs","Downs"},{"deaths","Deaths"},{"pickups","Pickups"}})do local n=values[field[1]]or 0;if values[field[1]]==false then cur.rows[#cur.rows+1]={l=field[2],v="Not Recorded"}elseif n>0 then cur.rows[#cur.rows+1]={l=field[2],v=tostring(n)}end end end
 return out
end
return P
