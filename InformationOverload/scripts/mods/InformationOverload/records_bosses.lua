-- Existing boss reducers, composed into the shared Records facade.
return function(Records,Private)
function Records:class_bosses(patch,mode,class)
 self.data.class_boss_tallies=self.data.class_boss_tallies or {};local g=self.data.class_boss_tallies;g[patch]=g[patch] or {};g[patch][mode]=g[patch][mode] or {};g[patch][mode][class]=g[patch][mode][class] or {};return g[patch][mode][class]
end
function Records:boss_defeated(id,label,token,weakened)
 local m=self.mission;if not m then return false end
 m.boss_seen=m.boss_seen or {};if m.boss_seen[token] then return false end;m.boss_seen[token]=true
 local mode=Private.mode(m.context);local scoped=self:class_bosses(m.context.patch,mode,m.context.class);local c=scoped[id] or {label=label,count=0};scoped[id]=c;c.count=c.count+1;if weakened then c.weakened=(c.weakened or 0)+1 end
 m.boss_kills=m.boss_kills or {};local event=m.boss_kills[id] or {label=label,count=0};m.boss_kills[id]=event;event.count=event.count+1;if weakened then event.weakened=(event.weakened or 0)+1 end
 self.data.boss_tallies=self.data.boss_tallies or {};local groups=self.data.boss_tallies;local patch=m.context.patch;groups[patch]=groups[patch] or {};groups[patch][mode]=groups[patch][mode] or {};local totals=groups[patch][mode]
 local value=totals[id] or {label=label,count=0};totals[id]=value;value.count=value.count+1;if weakened then value.weakened=(value.weakened or 0)+1 end;self.dirty=true;return true
end
function Records:boss_killing_blow(id,label,token,weakened)
 local m=self.mission;if not m or id=="hexbound_ritual" then return false end
 m.boss_credit_seen=m.boss_credit_seen or {};if m.boss_credit_seen[token] then return false end;m.boss_credit_seen[token]=true
 -- Death reports and team death notifications can arrive in either order.
 m.boss_kills=m.boss_kills or {};local e=m.boss_kills[id] or {label=label,count=0};m.boss_kills[id]=e
 e.personal=(e.personal or 0)+1;if weakened then e.personal_weakened=(e.personal_weakened or 0)+1 end
 self.dirty=true;return true
end
function Records:boss_operative_killing_blow(actor,class,personal,identity,id,label,token,weakened)
 local m=self.mission;if not m or id=="hexbound_ritual"then return false end
 m.boss_operative_seen=m.boss_operative_seen or {};if m.boss_operative_seen[token]then return false end;m.boss_operative_seen[token]=true
 m.boss_operatives=m.boss_operatives or {};local row=m.boss_operatives[actor]or {class=class,personal=personal,friend_name=identity and identity.friend_name,total=0,real=0,weakened=0};m.boss_operatives[actor]=row
 row.total=row.total+1;local kind=weakened and "weakened"or "real";row[kind]=row[kind]+1;Records.mark_reached(m.boss_operatives,row,"total");Records.mark_reached(m.boss_operatives,row,kind)
 if personal then self:boss_killing_blow(id,label,token,weakened)end
 self.dirty=true;return true
end
function Records:complete_boss_records(m)
 local totals={personal={total=0,real=0,weakened=0},team={total=0,real=0,weakened=0}};local rituals=0
 for id,e in pairs(m.boss_kills or {})do
  if id=="hexbound_ritual"then rituals=rituals+(e.count or 0)
  else
   local t,p=e.count or 0,e.personal or 0;local tw,pw=e.weakened or 0,e.personal_weakened or 0
   totals.team.total=totals.team.total+t;totals.team.weakened=totals.team.weakened+tw;totals.team.real=totals.team.real+t-tw
   totals.personal.total=totals.personal.total+p;totals.personal.weakened=totals.personal.weakened+pw;totals.personal.real=totals.personal.real+p-pw
  end
 end
 for scope,values in pairs(totals)do for kind,n in pairs(values)do self:best(m.context,scope.."_boss_"..kind.."_mission",n)end end
 self:best(m.context,"team_ritual_stops_mission",rituals)
 for _,kind in ipairs({"total","real","weakened"})do local name="teammate_boss_"..kind.."_mission"
  for _,id in ipairs(Records.reach_order(m.boss_operatives,kind,m.record_credits and m.record_credits[name]))do local person=m.boss_operatives[id];if not person.personal then self:incident_record(name,person[kind]or 0,person.class,person)end end
 end
end
end
