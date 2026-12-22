-- Information Overload: the Classes page, one class at a time.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local D=mod:io_dofile(base.."io_view_definitions")
local Overview=mod:io_dofile(base.."io_overview")
local K=mod:io_dofile(base.."io_data_career")
local X=mod:io_dofile(base.."io_class_tabs")
local BuildHistory=mod:io_dofile(base.."io_build_history")
local RD=mod:io_dofile(base.."io_records_damage")
local C,DASH=D.c,K.dash
local TABS={{"overview","Overview"},{"damage","Damage"},{"streaks","Streaks"}}
local MORE={{"blitz","Blitz"},{"pbb","PBB"},{"blo","BLO"},{"cw","Crystalline Will"}}
local L,R,W=D.left,D.col2,D.col
local function linked(view,list)local out={};for _,r in ipairs(list)do out[#out+1]={r[1],r[2],fn=r.run and K.open_run(view,r.run)or nil}end;return out end
local function chart(view,cv,y,name,mode,bars)
 local x,w=D.left,D.width;view:_card(cv,x,y,w,221,"Missions As "..name,mode.." · Oldest First")
 local lw=view:_w("Compare Classes",14)+35;local lx=x+w-13-lw
 view:_ctl(cv,"base",lx,y+13,lw,26,function()view.io_params=view.io_params or {};view.io_params.trends="classes";view:_go("trends")end,{hv={bg=C.fill_s,edge=C.sel}})
 cv:text("Compare Classes",lx+10,y+13,lw,26,14,C.value);cv:chevron(lx+lw-19,y+22,"right",8,C.value)
 local n=#bars;local x0,top,zone=x+25,y+67,90;local axis=top+zone;local sw=math.min(64,(w-50)/math.max(n,1));local bw=math.min(24,sw*.62);local max=0
 for _,b in ipairs(bars)do if b.damage and b.damage>max then max=b.damage end end
 cv:rect(x0,axis,sw*n,1,C.axis,true);local step=math.max(1,math.ceil(44/sw));local peak
 for i,b in ipairs(bars)do local cx=x0+sw*(i-.5)
  if b.damage and max>0 then local h=math.max(1,zone*b.damage/max);cv:rect(cx-bw/2,axis-h,bw,h,b.win and C.gold or C.bad,true);if b.damage==max and not peak then peak={cx,axis-h}end
  else cv:rect(cx-4,axis-4,8,2,C.muted,true)end
  if (n-i)%step==0 then cv:text(b.date,cx-30,axis+4,60,18,14,C.muted,"center")end
  if b.id then view:_hit("base",x0+sw*(i-1),top-4,sw,zone+6,K.open_run(view,b.id),{bg=C.row_h})end
 end
 if peak then local cx=math.min(math.max(peak[1],x0+30),x0+sw*n-30);cv:text(Overview.compact(max),cx-60,peak[2]-21,120,16,14,C.value,"center")
  local over,with=0,0;for _,b in ipairs(bars)do if b.damage then with=with+1;if b.over then over=over+1 end end end
  local note=over>0 and Overview.overkill_note(over,with);if note then view:_tip("base",cx-60,peak[2]-21,120,16,{note})end
 end
 local ky=y+193;cv:rect(x+36,ky+3,12,12,C.gold,true);cv:text("Win",x+55,ky,60,18,14,C.label)
 local lx2=x+55+view:_w("Win",14)+16;cv:rect(lx2,ky+3,12,12,C.bad,true);cv:text("Loss",lx2+19,ky,60,18,14,C.label)
 cv:text("Bar Height: Your Damage",lx2+19+view:_w("Loss",14)+16,ky,300,18,14,C.label)
end
local function overview(view,cv,tracker,cls,name)
 local m=K.kept(view,tracker,"overview|"..cls,function()return K.class_overview(tracker,view.scope,cls)end)
 local mode=Overview.mode_names[view.scope.mode]or DASH;local y=D.sheet
 if #m.bars>0 then chart(view,cv,y,name,mode,m.bars);y=y+231 end
 local col={y,y}
 local function place(side,title,sub,rows)if #rows==0 then return end;if side==nil then side=col[1]<=col[2]and 1 or 2 end
  local h=K.card(view,cv,side==1 and L or R,col[side],W,title,sub,rows);col[side]=col[side]+h+10 end
 place(1,"Results",mode,m.results)
 place(2,"Mission Bests",m.span,linked(view,m.bests))
 place(1,"Most Kills By Type In A Mission",m.span,linked(view,m.kills))
 place(2,"Bosses And Clutches",mode,m.other)
 place(nil,"Revives And Saves",mode,m.support or {})
 place(nil,"Hyper-Critical",nil,m.hyper)
 place(nil,"Perils Of The Warp",nil,m.perils)
end
-- the Damage tab: the Records page's cards for this one class, its three biggest hits side by side with their best against each armour
local function damage(view,cv,popup,tracker,cls)
 local all=view.scope.all_patches
 local rows=RD.rows_of(tracker,view.scope,cls,all);local dets=RD.details(rows,cls);local opts={}
 for _,d in ipairs(dets)do opts[#opts+1]={value=d[1],label=d[2]}end
 local det,label="overall","Overall";for _,d in ipairs(dets)do if d[1]==view.io_cls_det then det,label=d[1],d[2]end end
 K.dropdown(view,cv,popup,"io_cdet",D.right-280,D.row2,280,"Detail:",label,det,opts,function(v)view.io_cls_det=v;if view.scroll then view.scroll[view.page]=0 end end)
 view:_sheet(cv,D.sheet);RD.cards(view,cv,tracker,rows,det,cls,D.sheet);view:_sheet_end(cv)
end
-- the extra tabs' figures, kept until the model is rebuilt or the scope or class changes
local function extras(view,tracker,cls)
 local s,c=view.scope,view.io_cls_x;local all=s.all_patches==true
 if c and c.model==view.model and c.patch==s.patch and c.all==all and c.mode==s.mode and c.cls==cls then return c.x end
 local ok,x=pcall(X.build,tracker,s.patch,s.mode,cls,all);if not ok then mod:error("I/O class tabs: %s",tostring(x));x={}end
 view.io_cls_x={model=view.model,patch=s.patch,all=all,mode=s.mode,cls=cls,x=x};return x
end
local DRAW={}
function DRAW.blitz(view,cv,list)
 local hit,kills=false,false;for _,b in ipairs(list)do hit=hit or b.hit~=nil;kills=kills or b.game~=nil or b.total~=nil end
 local keys={};if hit then keys[#keys+1]={"hit","Biggest Explosion"}end;if kills then keys[#keys+1]={"game","Most Kills In A Mission"};keys[#keys+1]={"total","Total Kills"}end
 local edges,cols,rows={760,1020,D.right-10},{{"Blitz"}},{};for i,k in ipairs(keys)do cols[i+1]={k[2],edges[3-#keys+i]}end
 for _,b in ipairs(list)do local r={b.label,fn=b.run and K.open_run(view,b.run)or nil};for i,k in ipairs(keys)do r[i+1]=b[k[1]]and X.tag(b[k[1]],b[k[1].."_at"])or nil end;rows[#rows+1]=r end
 K.table(view,cv,D.left,D.sheet,D.width,cols,rows)
end
function DRAW.pbb(view,cv,p)
 local top=p.value and {{"Most Ammo Returned In A Mission, Any Weapon",X.tag(p.value,p.at),fn=p.run and K.open_run(view,p.run)or nil}}or {}
 local rows={};for _,w in ipairs(p.list)do rows[#rows+1]={D.fit(view,w.label,16,700),w.value and X.tag(w.value,w.at)or nil,fn=w.run and K.open_run(view,w.run)or nil}end
 local y=D.sheet;local ty=y+45+K.rows_h(top);local h=ty-y+(#rows>0 and 30+32*#rows or 0)+10
 view:_card(cv,D.left,y,D.width,h,"Point-Blank Barrage");K.rows(view,cv,D.left,y+45,D.width,top)
 if #rows>0 then K.table(view,cv,D.left+26,ty,D.width-39,{{"Weapon"},{"Most Ammo Returned In A Mission",D.right-13}},rows)end
end
function DRAW.blo(view,cv,cards)
 local y=D.sheet
 for _,c in ipairs(cards)do y=y+K.card(view,cv,D.left,y,D.width,c.label,"Every Mode",c.rows)+10 end
end
function DRAW.cw(view,cv,rows)K.card(view,cv,L,D.sheet,W,"Crystalline Will",Overview.mode_names[view.scope.mode],rows)end
return function(view,cv,popup)
 local tracker=view:_tracker();local model=view.model
 if not tracker or not model or model.empty then K.empty(view,cv);return end
 view:_scope(cv,popup,model,true,true);local s=view.scope;local all=s.all_patches
 if view.io_params and view.io_params.class then view.io_cls=view.io_params.class;view.io_params.class=nil end
 local played,known={},{};for i,c in ipairs(K.kept(view,tracker,"played",function()return K.played(tracker,s.patch,s.mode,all)end))do played[i]=c;known[c.id]=true end
 -- the page opens on a class you have played; a class picked stays picked, on a tab or in a scope with nothing for it too
 local own,default,pick=#played,played[1],view.io_cls
 local history=(view.io_cls_tab or "build_history")=="build_history" and BuildHistory.data(view,tracker)
 if history then
  for id in pairs(history.classes)do
   if not known[id] then known[id]=true;played[#played+1]={id=id,name=Overview.class_name(id)}end
  end
 end
 local reading=history and BuildHistory.loading(history)
 local what=s.mode=="expedition" and "Expedition" or s.mode=="mortis" and "Mortis Trial" or Overview.mode_names[s.mode] or ""
 local where=s.patch and not all and "In This Patch" or "Yet"
 if pick and not known[pick] and (#played>0 or reading)then known[pick]=true;played[#played+1]={id=pick,name=Overview.class_name(pick)}end
 if #played>own then table.sort(played,function(a,b)return a.name<b.name end)end
 -- with no class of your own and none picked, the first of your teammates' once every match is read, as the list can still grow
 if not default and not reading then default=played[1]end
 if not default and not (pick and known[pick])then
  local tab=history and "build_history" or "overview"
  K.tabs(view,cv,{{"build_history","Build History"},TABS[1]},tab,function(v)view.io_cls_tab=v end)
  view.io_crumbs={{"Classes"}}
  view:_card(cv,D.left,D.sheet,D.width,92,history and (reading or "No "..what.." Builds Recorded "..where) or "No Missions Recorded Yet")
  -- the panel draws only when something changes, so the next frame is asked for while matches are read
  if reading then view.redraw_at=math.min(view.redraw_at or math.huge,view.now or 0)end
  return
 end
 local cur=default;local opts={}
 for _,c in ipairs(played)do opts[#opts+1]={value=c.id,label=c.name,n=c.games and c.games..(c.games==1 and " Run"or " Runs")};if c.id==pick then cur=c end end
 local cls,name=cur.id,cur.name
 K.dropdown(view,cv,popup,"io_ccls",D.right-250,D.top,250,"Class:",name,cls,opts,function(v)view.io_cls=v;if view.scroll then view.scroll[view.page]=0 end end)
 local x=extras(view,tracker,cls);local list={{"build_history","Build History"},TABS[1],TABS[2]}
 -- Blitz, when there is one, then Streaks, then the rest that have figures
 if x.blitz then list[#list+1]=MORE[1]end;list[#list+1]=TABS[3]
 for i=2,#MORE do if x[MORE[i][1]]then list[#list+1]=MORE[i]end end
 local tab=view.io_cls_tab or "build_history";local tl;for _,t in ipairs(list)do if t[1]==tab then tl=t[2]end end;if not tl then tab,tl="overview","Overview"end
 local function set(v)
  view.io_cls=cls
  view.io_cls_tab=v
  if view.scroll then view.scroll[view.page]=0 end
 end
 K.tabs(view,cv,list,tab,set)
 local up=tab~="build_history"and function()set("build_history")end or nil
 view.io_crumbs={{"Classes",up},{name,up},{tl}}
 if tab~="build_history"and not DRAW[tab]and not cur.games then view:_card(cv,D.left,D.sheet,D.width,92,"No "..what.." Missions As "..name.." "..where)
 elseif tab=="build_history"then BuildHistory.draw(view,cv,popup,history,cls)
 elseif tab=="damage"then damage(view,cv,popup,tracker,cls)
 elseif DRAW[tab]then view:_sheet(cv,D.sheet);DRAW[tab](view,cv,x[tab]);view:_sheet_end(cv)
 elseif tab=="streaks"and all then
  view:_card(cv,D.left,D.sheet,D.width,100,"Streaks Count Within One Patch")
  cv:text("Pick a patch to see them.",D.left+36,D.sheet+48,D.width-72,22,16,C.label)
 elseif tab=="streaks"then
  local mine,team=K.streaks(tracker,s.patch,s.mode,cls)
  view:_sheet(cv,D.sheet);K.streak_table(view,cv,D.sheet,mine,team);view:_sheet_end(cv)
 else view:_sheet(cv,D.sheet);overview(view,cv,tracker,cls,name);view:_sheet_end(cv)end
end
