-- Information Overload: Records, the biggest hits and the most in one mission.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local D=mod:io_dofile(base.."io_view_definitions")
local K=mod:io_dofile(base.."io_data_stats")
local Nav=mod:io_dofile(base.."dashboard_navigation")
local RD=mod:io_dofile(base.."io_records_damage")
local Name=mod:io_dofile(base.."display_name")
local C,DASH,CN=D.c,K.dash,K.class_names
local X,W=D.left,D.width
local ND={{"downs","Downs"},{"pounces","Pox Hound Pounces"},{"nets","Trapper Nets"},{"mutant_charges","Mutant Catches"},{"deaths","Deaths"},{"pickups","Pickups"},{"revives","Revives"},{"saves","Saves"},{"friendly_fire","Friendly Fire Damage"}}
local RES={{"all","All Missions"},{"win","Wins"},{"loss","Losses"}}
-- on All Patches each record names the patch of the mission that set it
local function nondamage(view,cv,tracker,s,res,y,every)
 local sum=Nav.kept_incident_summary(tracker,not every and s.patch or nil,s.mode,res~="all"and res or nil,true)
 if not sum then return K.empty(view,cv,y,"No Non-Damage Records Yet")end
 local b,src,runs=sum.best,sum.sources,sum.record_runs
 local patches={};if every then for _,r in ipairs(tracker.data.run_history or {})do patches[r.id]=r.context and r.context.patch end end
 local function tag(id)return every and runs[id]~=nil and RD.patch_of(patches[runs[id]])or nil end
 local function cell(id,text)local n=b[id];if not n or n<=0 then return {DASH,nil,C.muted}end;return {text or (id:find("friendly_fire",1,true)and K.exact(n)or tostring(n)),tag(id)}end
 local function top(own_id,other_id)local own,other=b[own_id]or 0,b[other_id]or 0;local n=math.max(own,other);if n<=0 then return {DASH,nil,C.muted}end
  local me=own>=other;local source=src[me and own_id or other_id]or {};local mate=Name.shown(source.friend_name);local who=me and " (You)"or mate and " ("..mate..")"or ""
  local num=own_id:find("friendly_fire",1,true)and K.exact(n)or tostring(n);return {num.." · "..(CN[source.class]or "Unknown Class")..who,tag(me and own_id or other_id)}end
 local list={}
 for _,f in ipairs(ND)do local own=f[1]=="mutant_charges"and "mutant_charges_mission"or "personal_"..f[1].."_mission";local team="team_"..f[1].."_mission"
  if (b[own]or 0)>0 or (b[team]or 0)>0 or (b["teammate_"..f[1].."_mission"]or 0)>0 then list[#list+1]={f[2],cell(own),top(own,"teammate_"..f[1].."_mission"),cell(team),act=runs[own]and K.open_run(view,runs[own])or nil}end end
 for _,p in ipairs({{"total","Total Bosses"},{"real","Real Bosses"}})do local own="personal_boss_"..p[1].."_mission";local team="team_boss_"..p[1].."_mission"
  if (b[team]or 0)>0 then list[#list+1]={p[2],cell(own),top(own,"teammate_boss_"..p[1].."_mission"),cell(team),act=runs[team]and K.open_run(view,runs[team])or nil}end end
 if #list==0 then return K.empty(view,cv,y,"No Non-Damage Records Yet")end
 y=y+K.table(view,cv,X,y,W,{{"Most In One Mission",10,"l"},{"You",470},{"Top Operative",940},{"Team",W-10}},list)+10
 local n=b.team_ritual_stops_mission
 if n and n>0 then local L=D.col;view:_card(cv,X,y,L,76,"Team Records")
  local run,p=runs.team_ritual_stops_mission,tag("team_ritual_stops_mission");view:_rows(cv,X,y+45,L,{{"Most Rituals Stopped In A Mission",tostring(n)..(p and " · "..p or ""),run}},run and K.open_run(view,run))
  y=y+86 end
 return y
end
return function(view,cv,popup)
 local tracker=view:_tracker();local m=view.model
 if not tracker or not m or m.empty then view:_card(cv,D.left,D.row2,D.width,92,"No Missions Recorded Yet");return end
 view:_scope(cv,popup,m,true,true)
 local s=view.scope;local every=s.all_patches==true;local tab=view.io_rec_tab=="nd"and "nd"or "damage"
 local reset=function()if view.scroll then view.scroll.records=0 end end
 K.tabs(view,cv,{{"damage","Damage"},{"nd","Non-Damage"}},tab,function(v)view.io_rec_tab=v;reset()end)
 local draw
 do
  if tab=="damage"then
   -- the scope's rows once, the classes played in them in the usual order, and the class picked kept from them
   local all=RD.rows_of(tracker,s,nil,every);local seen={};for _,row in ipairs(all)do seen[row.context.class]=true end
   local played={};for _,c in ipairs(Nav.classes)do if seen[c]and CN[c]then played[#played+1]=c end end
   local cls=view.io_rec_class;if cls and not (seen[cls]and CN[cls])then cls=nil;view.io_rec_class=nil end
   local rows=all;if cls then rows={every=all.every};for _,row in ipairs(all)do if row.context.class==cls then rows[#rows+1]=row end end end
   local dets=RD.details(rows,cls)
   local det=view.io_rec_detail or "overall";local label;for _,d in ipairs(dets)do if d[1]==det then label=d[2]end end;if not label then det="overall";label="Overall"end
   local copts={{value="all",current=cls or "all",label="All Classes"}};for _,c in ipairs(played)do copts[#copts+1]={value=c,current=cls or "all",label=CN[c]}end
   -- the class cut to its box, with room to spare as the game wraps a line a little short of the width measured
   local cw=210-view:_w("Class:",16)-66
   K.dd(view,cv,popup,"rcls",D.right-500,D.top,210,"Class:",D.fit(view,cls and CN[cls]or "All Classes",16,cw),copts,function(v)view.io_rec_class=v~="all"and v or nil end)
   local dopts={};for _,d in ipairs(dets)do dopts[#dopts+1]={value=d[1],current=det,label=d[2]}end
   K.dd(view,cv,popup,"rdet",D.right-280,D.top,280,"Detail:",label,dopts,function(v)view.io_rec_detail=v;reset()end)
   -- a crumb is a link only where it leads somewhere; at the page's start they all lead back to it
   local top=(cls or det~="overall")and function()view.io_rec_class=nil;view.io_rec_detail=nil end or nil
   view.io_crumbs={{"Records",top},{"Damage",top},{cls and CN[cls]or "All Classes",det~="overall"and function()view.io_rec_detail=nil end or nil},{label}}
   draw=function()RD.cards(view,cv,tracker,rows,det,cls,D.sheet)end
  else
   local res=view.io_rec_result or "all";local label="All Missions";for _,r in ipairs(RES)do if r[1]==res then label=r[2]end end
   local opts={};for _,r in ipairs(RES)do opts[#opts+1]={value=r[1],current=res,label=r[2]}end
   K.dd(view,cv,popup,"rres",D.right-280,D.top,280,"Result:",label,opts,function(v)view.io_rec_result=v end)
   view.io_crumbs={{"Records",function()view.io_rec_tab="damage"end},{"Non-Damage",res~="all"and function()view.io_rec_result=nil end or nil},{label}}
   draw=function()nondamage(view,cv,tracker,s,res,D.sheet,every)end
  end
 end
 view:_sheet(cv,D.sheet);draw();view:_sheet_end(cv)
end
