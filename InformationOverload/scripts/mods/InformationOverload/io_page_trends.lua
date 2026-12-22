-- Information Overload: Trends, the scope's missions as charts and tables.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local D=mod:io_dofile(base.."io_view_definitions")
local K=mod:io_dofile(base.."io_data_stats")
local G=mod:io_dofile(base.."enemy_grouping")
local E=mod:io_dofile(base.."enemy_catalog")
local Times=mod:io_dofile(base.."mission_times")
local Imported=mod:io_dofile(base.."imported_records")
local C,KC,DASH,CN=D.c,K.c,K.dash,K.class_names
local function cname(c)return CN[c]or "Unknown Class"end
local TABS={{"results","Results"},{"damage","Damage"},{"kills","Kills"},{"deaths","Deaths"},{"times","Clear Times"},{"share","Team Share"},{"classes","Classes"}}
local X,W,CX,CW=D.left,D.width,D.left+25,D.width-50
local function name_of(tracker,r)return tracker:run_mission_name(r.context)end
local function result(r)return r.victory and "Victory"or "Defeat"end
-- cap: a table longer than this shows its first rows and Show All for the rest, Show Fewer to take them back
local function vcard(view,cv,y,id,title,sub,chart_h,chart,tabled,jump,cap)
 local tbl=K.view_of(view,id)=="table";local cols,rows,more,all
 if tbl then cols,rows=tabled()
  if cap and #rows>cap then more=#rows;all=view.io_trend_all==id;if not all then local r={};for i=1,cap do r[i]=rows[i]end;rows=r end end
 end
 local h=tbl and 46+K.table_h(rows)+14+(more and 44 or 0)or chart_h
 local left=K.card(view,cv,X,y,W,h,id,title,sub,jump)
 if tbl then K.table(view,cv,X+25,y+46,W-38,cols,rows)
  if more then local bx,by=X+W-13-150,y+h-14-36
   local k=view:_ctl(cv,"base",bx,by,150,30,function()view.io_trend_all=not all and id or nil end,{hv={bg=C.fill_s,edge=C.sel}})
   cv:text(all and "Show Fewer"or "Show All "..more,bx,by,150,30,16,C.value,"center",nil,k)
  end
 else chart(y,left)end
 return y+h+10
end
local function legend_right(view,cv,y,text)local w=view:_w(text,14);cv:text(text,X+W-13-w-4,y,w+4,18,14,C.label)end
-- the per-mission bars sit at a set width, newest at the right; wider than the chart, they slide sideways when dragged or by the bar beneath
local BW,SW=12,14
local function strip(view,id,n,x0,x1)
 local max=math.max(0,n*SW-(x1-x0));local o=view.io_trend_off or {};view.io_trend_off=o;local off=math.max(0,math.min(max,o[id]or 0));o[id]=off
 local s={id=id,x0=x0,x1=x1,max=max,off=off,left=x1-n*SW+off}
 if max>0 then s.grab=function(dx)o[id]=math.max(0,math.min(max,(o[id]or 0)+dx))end end
 return s
end
-- the canvas cut to the chart's sides: a rect or line trimmed, a label dropped unless it sits inside
local function clipped(cv,a,b)return setmetatable({
 line=function(_,x,y,x2,y2,...)local k=(y2-y)/(x2-x);if x<a then x,y=a,y+k*(a-x)end;if x2>b then x2,y2=b,y2-k*(x2-b)end;if x2>x then cv:line(x,y,x2,y2,...)end end,
 rect=function(_,x,y,w,h,...)if x<a then w=w-(a-x);x=a end;if x+w>b then w=b-x end;if w>0 then cv:rect(x,y,w,h,...)end end,
 text=function(_,t,x,y,w,...)local m=x+w/2;if m-22>=a and m+22<=b then cv:text(t,x,y,w,...)end end},{__index=cv,__newindex=cv})end
-- past MANY dots in a chart, those of one colour on nearly the same spot of a row are drawn as one, the newest; n is the chart's dots, runs are oldest first
local MANY,CELL=200,4
local function dots(n,runs,at,kind)
 if n<=MANY then return runs end
 local seen,out={},{};for i=#runs,1,-1 do local r=runs[i];local x=at(r);if x then local key=math.floor(x/CELL)*2+(kind and kind(r)and 1 or 0);if not seen[key]then seen[key]=true;table.insert(out,1,r)end end end
 return out
end
local function hits(view,s,list,top,h,below,tip)
 local function hit(x,y,w,hh,fn,hv,t)local a=view:_hit("base",x,y,w,hh,fn,hv,nil,t);if a then a.grab=s.grab end end
 if s.grab then hit(s.x0,top,s.x1-s.x0,h+below)end
 for i,r in ipairs(list)do local xa,xb=math.max(s.x0,s.left+SW*(i-1)),math.min(s.x1,s.left+SW*i)
  if xb>xa then local fn,t=K.open_run(view,r.id),tip(r);hit(xa,top,xb-xa,h,fn,{bg=C.row_h},t);hit(xa,top+h,xb-xa,below,fn,nil,t)end end
end
local function scrollbar(view,cv,s,y)
 if s.max<=0 then return end;local vw=s.x1-s.x0;local tw=math.max(30,vw*vw/(vw+s.max));local key="trendbar|"..s.id
 local on=view.io_hkey==key or type(view.io_slide)=="table"and view.io_slide.key==key
 cv:rect(s.x0,y,vw,4,KC.track,true);cv:rect(s.x0+(vw-tw)*(s.max-s.off)/s.max,y,tw,4,on and C.gold or C.hover,true)
 local o=view.io_trend_off;local a=view:_hit("base",s.x0,y-3,vw,10,function()view.io_slide={key=key,x=s.x0+tw/2-7,w=vw-tw+14,min=0,max=s.max,v=s.max-s.off,set=function(v)o[s.id]=s.max-v end,fresh=true};return true end,nil,nil,nil,key)
end
local function mission_tip(tracker,r,lines)local t={name_of(tracker,r),"Date: "..K.date(r),"Result: "..result(r)};for _,l in ipairs(lines)do t[#t+1]=l end;return t end
local function to_class(view,c)return function()view.io_params=view.io_params or {};view.io_params.class=c;view.io_cls_tab=nil;view:_go("classes")end end
-- the shade under the win-rate line from lo to hi, in 1-unit columns merged where the line runs flat
local function area(cv,xa,sw,pts,yy,yB,lo,hi)
 local z=cv.z;cv.z=6;local xb=math.min(hi,xa+sw*(#pts-1));local x,rx,rt=math.max(lo,xa)
 while x<xb do local w=math.min(1,xb-x);local f=(x+w/2-xa)/sw;local i=math.min(#pts-1,math.floor(f));local a=pts[i+1].rate;local t=yy(a+(pts[i+2].rate-a)*(f-i))
  if rt and math.abs(t-rt)>.5 then cv:rect(rx,rt,x-rx,yB-rt,C.gold,false,.09);rx=nil end
  if not rx then rx,rt=x,t end;x=x+w end
 if rx then cv:rect(rx,rt,xb-rx,yB-rt,C.gold,false,.09)end;cv.z=z
end
-- the least width a day, week or month is given on the first chart
local DAYW=8
local function results(view,cv,ms,y,tracker)
 local n=#ms;local roll=view.io_trend_roll or 5;local won,pts=0,{}
 for i,r in ipairs(ms)do local win=K.info(r).win;if win then won=won+1 end
  local a=roll>0 and math.max(1,i-roll+1)or 1;local w2=0;if roll>0 then for k=a,i do if K.info(ms[k]).win then w2=w2+1 end end else w2=won end;pts[i]={rate=w2/(i-a+1),win=win}end
 -- Missions Per Day first, then Win Rate Over Time; a chart too long for a bar a day takes one a week, then a month, and its table keeps the days
 local px0,px1=CX+52,CX+CW-12;local first,last=K.day_span(ms);local unit,bars,under=K.spans(first,last,(px1-px0)/DAYW)
 local function count(key)local per,keys={},{};for _,r in ipairs(ms)do local f=K.info(r);if f.day then local k=key(f.day);local d=per[k];if not d then d={w=0,l=0};per[k]=d;keys[#keys+1]=k end;if f.win then d.w=d.w+1 else d.l=d.l+1 end end end;return per,keys end
 y=vcard(view,cv,y,"perday",K.view_of(view,"perday")=="table"and "Missions Per Day"or "Missions Per "..unit,nil,236,function(cy)
  K.legend(view,cv,X+25,cy+46,{{"sq",KC.win,"Wins"},{"sq",KC.loss,"Losses"}})
  local top=cy+70;local max=1;local per=count(under);for _,p in pairs(per)do max=math.max(max,p.w+p.l)end
  local nt,ticks=K.nice(max,math.min(max,4),true);local x0,x1=px0,px1;local yT,yB=top+12,top+128;local sw=(x1-x0)/#bars;local bw=math.min(24,sw*.55)
  local function scale(v)return (yB-yT)*v/nt end
  K.axis_y(cv,x0,x1,function(v)return yB-scale(v)end,ticks,function(v)return tostring(math.floor(v+.5))end)
  local lastx=-1e9
  local lw=0;for _,d in ipairs(bars)do lw=math.max(lw,#d.label>5 and view:_w(d.label,14)or 42)end
  for i,d in ipairs(bars)do local cx=x0+sw*(i-.5);local p=per[d.key]
   if cx-lw/2>=lastx+5 then cv:text(d.label,cx-lw/2-9,top+141,lw+18,18,14,C.muted,"center");lastx=cx+lw/2 end
   if p then K.stack(cv,cx-bw/2,yB,bw,{{p.w,KC.win},{p.l,KC.loss}},scale)end
  end
 end,function()
  local per,keys=count(function(d)return d end);table.sort(keys);local rows={};for i=#keys,1,-1 do local d=keys[i];local p=per[d];rows[#rows+1]={K.dmy(d),tostring(p.w+p.l),tostring(p.w),tostring(p.l)}end
  return {{"Day",10,"l"},{"Missions",500},{"Wins",800},{"Losses",W-48}},rows
 end)
 -- the missions fill the card while they fit, then slide as the Damage chart's do
 local wx0,wx1=CX+52,CX+CW-50;local s=n*SW>wx1-wx0 and strip(view,"winrate",n,wx0,wx1)or {x0=wx0,x1=wx1,max=0,left=wx0}
 return vcard(view,cv,y,"winrate","Win Rate Over Time",(K.mode_names[view.scope.mode]or DASH).." · "..K.plural(n,"Mission"),318+(s.max>0 and 14 or 0),function(cy,left)
  if roll then K.seg(view,cv,left-8,cy+13,{{5,"Last 5"},{10,"Last 10"},{0,"All So Far"}},roll,function(v)view.io_trend_roll=v end)end
  K.legend(view,cv,X+25,cy+46,{{"ln",C.gold,roll>0 and "Win Rate Over The Last "..roll.." Missions"or "Win Rate Over Every Mission So Far"},{"sq",KC.win,"Win"},{"sq",KC.loss,"Loss"}})
  -- the figure for every mission, apart from the buttons, which only change the line
  legend_right(view,cv,cy+46,"All "..K.plural(n,"Mission")..": "..K.pc(won/n,0))
  local top=cy+70;local x0,x1,l=s.x0,s.x1,s.left;local yT,yB,yChip=top+14,top+176,top+190;local sw=s.max>0 and SW or (x1-x0)/n
  local q=s.max>0 and clipped(cv,x0,x1)or cv;local from,to=1,n;if s.max>0 then from,to=math.max(1,math.floor((x0-l)/sw)),math.min(n,math.ceil((x1-l)/sw)+1)end
  local function yy(v)return yB-(yB-yT)*v end
  K.day_axis(q,ms,l,sw,yT-8,yB,top+230)
  K.axis_y(cv,x0,x1,yy,{0,.25,.5,.75,1},function(v)return math.floor(v*100+.5).."%"end)
  if n>1 then area(cv,l+sw*.5,sw,pts,yy,yB,x0,x1)end
  for i=from,to do local p=pts[i];local cx=l+sw*(i-.5)
   if i>1 then q:line(l+sw*(i-1.5),yy(pts[i-1].rate),cx,yy(p.rate),2,C.gold)end
   q:rect(cx-6,yChip,12,12,p.win and KC.win or KC.loss,true)
  end
  for i=from,to do K.dot(q,l+sw*(i-.5),yy(pts[i].rate),4,C.gold)end
  -- the dot under the pointer, and the results it counts picked out along the strip under the chart: drawn over the page by the panel when
  -- the pointer is on it, scrolled and cut as the page is, with the dots after it that sit over it drawn again
  local sc=cv.sc
  local function lit(o,h)local hk=h.lit_at;local a=roll>0 and math.max(1,hk-roll+1)or 1
   if sc then o:scroll(sc.dy,sc.y0,sc.y1)end
   o.z=6;if s.max>0 then o=clipped(o,x0,x1)end;o:rect(l+sw*(a-1),yChip-4,sw*(hk-a+1),20,C.gold,false,.22)
   K.dot(o,l+sw*(hk-.5),yy(pts[hk].rate),7,C.gold_hi)
   for i=hk+1,#pts do if sw*(i-hk)>=13 then break end;K.dot(o,l+sw*(i-.5),yy(pts[i].rate),4,C.gold)end
  end
  if l+sw*(n-.5)<=x1 then cv:text(K.pc(pts[n].rate,0),l+sw*(n-.5)+10,yy(pts[n].rate)-9,60,18,14,C.value)end
  if s.grab then local h=view:_hit("base",x0,yT-8,x1-x0,yChip+18-yT+8);if h then h.grab=s.grab end end
  for i=from,to do local r=ms[i];local xa,xb=math.max(x0,l+sw*(i-1)),math.min(x1,l+sw*i);if xb>xa then local a=roll>0 and math.max(1,i-roll+1)or 1;local k=i-a+1
   local tip={i==a and "Mission "..i or "Missions "..a.." To "..i,math.floor(pts[i].rate*k+.5).." Of "..k.." Won · "..K.pc(pts[i].rate,0),"","Click to open the mission."}
   local h=view:_hit("base",xa,yT-8,xb-xa,yChip+18-yT+8,K.open_run(view,r.id),{bg=C.row_h},nil,tip,"winrate|"..i);if h then h.lit,h.lit_at,h.grab=lit,i,s.grab end
  end end
  scrollbar(view,cv,s,top+242)
 end,function()
  local rows,w={},0;for i,r in ipairs(ms)do if K.info(r).win then w=w+1 end
   table.insert(rows,1,{K.date(r),name_of(tracker,r),CN[r.context.class]or DASH,result(r),{K.pc(w/i,0),w.." Of "..i},act=K.open_run(view,r.id)})end
  return {{"Date",10,"l"},{"Map",250,"l"},{"Class",600,"l"},{"Result",750,"l"},{"Win Rate So Far",W-48}},rows
 end,nil,20)
end
local function damage(view,cv,ms,y,tracker)
 -- a match imported from Power DI is drawn and averaged, and is the most only while Imported Matches Count For Records is on
 local rec,peak,max,best,sum,n={},0,0,nil,0,0
 for i,r in ipairs(ms)do local f=K.info(r);if f.dmg then rec[#rec+1]=r;peak=math.max(peak,f.dmg);if not f.fb then sum=sum+f.dmg;n=n+1;if Imported.ranked(r)and (not best or f.dmg>max)then max=f.dmg;best=i end end end end
 if #rec==0 then return K.empty(view,cv,y,"No Damage Recorded Yet")end
 local avg=n>0 and sum/n or nil;local s=strip(view,"dmg",#ms,CX+58,CX+CW-12)
 y=vcard(view,cv,y,"dmg","Damage Per Mission","Yours",352+(s.max>0 and 14 or 0),function(cy)
  K.stats(view,cv,X+36,cy+46,{{"Most",best and K.exact(max)or DASH},{"Average",avg and K.exact(avg)or DASH,avg and "Over "..K.plural(n,"Mission")},{"Missions",tostring(#rec)}})
  K.legend(view,cv,X+25,cy+100,{{"sq",KC.win,"Most Damage"},{"sq",KC.bar,"Other Missions"},{"ln",KC.ref,"Average"}})
  local top=cy+124;local nt,ticks=K.nice(peak*1.08,5);local x0,x1,l=s.x0,s.x1,s.left;local yT,yB=top+14,top+186;local q=clipped(cv,x0,x1)
  local function yy(v)return yB-(yB-yT)*v/nt end
  K.day_axis(q,ms,l,SW,yT-6,yB,top+210);K.axis_y(cv,x0,x1,yy,ticks,K.tick)
  for i,r in ipairs(ms)do local v=K.info(r).dmg;local cx=l+SW*(i-.5)
   if v then q:rect(cx-BW/2,yy(v),BW,yB-yy(v),i==best and KC.win or KC.bar,true)else q:rect(cx-4,yB-4,8,2,C.muted,true)end end
  if avg then cv:rect(x0,yy(avg),x1-x0,1,KC.ref,true)end
  if best then local bx=l+SW*(best-.5);if bx>=x0 and bx<=x1 then cv:text(K.exact(max),math.max(x0,math.min(bx-80,x1-160)),yy(max)-27,160,18,14,C.gold_hi,"center")end end
  hits(view,s,ms,yT-6,yB-yT+6,8,function(r)local f=K.info(r);return mission_tip(tracker,r,{"Damage: "..(f.dmg and K.exact(f.dmg)or DASH),f.fb_tip})end)
  scrollbar(view,cv,s,top+222)
 end,function()
  local rows={};for i=#ms,1,-1 do local r=ms[i];local f=K.info(r);rows[#rows+1]={K.date(r),name_of(tracker,r),CN[r.context.class]or DASH,result(r),f.dmg and {K.exact(f.dmg),f.fb_note}or {DASH,nil,C.muted},act=K.open_run(view,r.id)}end
  return {{"Date",10,"l"},{"Map",250,"l"},{"Class",600,"l"},{"Result",750,"l"},{"Damage",W-48}},rows
 end)
 local wait=K.warm(view,ms);local agg,with,tot={},0,0
 for _,r in ipairs(ms)do local a=K.info(r).armour;if a then local any=false
  -- damage never split into useful and overkill is left out
  for key,x in pairs(a)do if x.useful+x.over>0 then any=true;local g=agg[key]or {t=K.ARM_NAME[key]or key,v=0,dmg=0,over=0,unc=x.unc};agg[key]=g;g.v=g.v+x.useful;g.dmg=g.dmg+x.dmg;g.over=g.over+x.over end end;if any then with=with+1 end end end
 local list={};for _,g in pairs(agg)do list[#list+1]=g;tot=tot+g.v end
 if #list==0 then return y end
 local top=0;for _,g in ipairs(list)do g.share=tot>0 and g.v/tot or 0;top=math.max(top,g.share)end;if top==0 then top=1 end
 table.sort(list,function(a,b)if a.unc~=b.unc then return b.unc end;return a.share>b.share end)
 return vcard(view,cv,y,"armour","Your Useful Damage By Armour","Overkill Left Out, "..(wait>0 and "Counting "..K.plural(wait,"More Mission")or K.plural(with,"Mission")),46+#list*28+14,function(cy)
  local x0,x1=CX+130,CX+CW-150
  for i,a in ipairs(list)do local yc=cy+46+(i-1)*28+14;local bx=x0+(x1-x0)*a.share/top
   cv:text(a.t,CX,yc-13,128,26,16,a.unc and C.muted or C.label);cv:rect(x0,yc-8,x1-x0,16,KC.track,true);cv:rect(x0,yc-8,math.max(1,bx-x0),16,a.unc and KC.bar or C.gold,true)
   local pw=view:_w(K.pc(a.share),14);cv:text(K.pc(a.share),bx+10,yc-9,pw+4,18,14,C.value);cv:text(K.mod(a.v),bx+18+pw,yc-9,100,18,14,C.muted)
  end
 end,function()
  local rows={};for _,a in ipairs(list)do rows[#rows+1]={a.unc and {a.t,"No Armour Split"}or a.t,K.pc(a.share),K.exact(a.v),a.unc and DASH or K.pc(a.dmg>0 and a.over/a.dmg or 0)}end
  return {{"Armour",10,"l"},{"Share",500},{"Useful Damage",800},{"Overkill %",W-48}},rows
 end)
end
-- Horde is a DOPAMINE match's horde count, which has no melee and ranged split; it and No Type show only where a match has some
local KT={{"ho","Horde","k0"},{"mh","Melee Horde","k1"},{"rh","Ranged Horde","k2"},{"el","Elites","k3"},{"sp","Specials","k4"},{"bo","Bosses","k5"},{"no","No Type","untyped"}}
local function kills(view,cv,ms,y,tracker)
 local with={};local some={};for _,r in ipairs(ms)do local t=K.info(r).types;if t then with[#with+1]=r;if t.no>0 then some.no=true end;if t.ho>0 then some.ho=true end end end
 if #with==0 then return K.empty(view,cv,y,"No Kills By Type Yet")end
 local kt={};for _,k in ipairs(KT)do if (k[1]~="no"and k[1]~="ho")or some[k[1]]then kt[#kt+1]=k end end;local s=strip(view,"kills",#with,CX+52,CX+CW-12)
 y=vcard(view,cv,y,"kills","Kills By Enemy Type",#with==#ms and "Every Mission"or #with.." Of "..#ms.." Missions Have Types",312+(s.max>0 and 14 or 0),function(cy)
  local items={};for _,k in ipairs(kt)do items[#items+1]={"sq",KC[k[3]],k[2]}end;K.legend(view,cv,X+25,cy+46,items)
  local top=cy+70;local max,bi=0,1;for i,r in ipairs(with)do local a=K.info(r).types.all;if a>max then max=a;bi=i end end
  local nt,ticks=K.nice(max*1.08,4);local x0,x1,l=s.x0,s.x1,s.left;local yT,yB=top+14,top+200;local q=clipped(cv,x0,x1)
  local function scale(v)return (yB-yT)*v/nt end
  K.day_axis(q,with,l,SW,yT-6,yB,top+224);K.axis_y(cv,x0,x1,function(v)return yB-scale(v)end,ticks,K.tick)
  for i,r in ipairs(with)do local t=K.info(r).types;local parts={};for _,k in ipairs(KT)do parts[#parts+1]={t[k[1]],KC[k[3]]}end;K.stack(q,l+SW*(i-.5)-BW/2,yB,BW,parts,scale)end
  local bx=l+SW*(bi-.5);if bx>=x0 and bx<=x1 then cv:text(K.exact(max),math.max(x0,math.min(bx-60,x1-120)),yB-scale(max)-27,120,18,14,C.value,"center")end
  hits(view,s,with,yT-6,yB-yT+6,8,function(r)local t=K.info(r).types;local lines={"Kills: "..K.exact(t.all)};for _,k in ipairs(kt)do if t[k[1]]>0 then lines[#lines+1]=k[2]..": "..K.exact(t[k[1]])end end;return mission_tip(tracker,r,lines)end)
  scrollbar(view,cv,s,top+236)
 end,function()
  local cols={{"Date",10,"l"},{"Map",90,"l",max=300}};local step=(W-48-430)/#kt
  for i,k in ipairs(kt)do cols[#cols+1]={k[2],math.floor(430+step*(i-.5))}end;cols[#cols+1]={"All",W-48}
  local rows={};for i=#with,1,-1 do local r=with[i];local t=K.info(r).types;local row={K.dm(K.info(r).day),name_of(tracker,r),act=K.open_run(view,r.id)};local lacks=K.info(r).lacks;for _,k in ipairs(kt)do row[#row+1]=lacks and lacks[k[1]]and {DASH,nil,C.muted}or K.exact(t[k[1]])end;row[#row+1]=K.exact(t.all);rows[#rows+1]=row end
  return cols,rows
 end)
 -- each row is over the matches that hold its kind
 local tot,held,sum={},{},0;for _,k in ipairs(KT)do tot[k[1]],held[k[1]]=0,0 end;for _,r in ipairs(with)do local f=K.info(r);for _,k in ipairs(KT)do local id=k[1];tot[id]=tot[id]+f.types[id];if not (f.lacks and f.lacks[id])then held[id]=held[id]+1 end end end;for _,k in ipairs(KT)do sum=sum+tot[k[1]]end
 local rows={};for _,k in ipairs(kt)do local t,n=tot[k[1]],held[k[1]];rows[#rows+1]={k[2],n>0 and K.exact(t)or DASH,n>0 and sum>0 and K.pc(t/sum)or DASH,n>0 and {string.format("%.1f",t/n),n<#with and "Over "..n or nil}or DASH,key=KC[k[3]]}end
 local h=80+K.table_h(rows)+14
 view:_card(cv,X,y,W,h,"Kill Mix",K.exact(sum).." Kills Over "..K.plural(#with,"Mission"))
 if sum>0 then local parts={};for _,k in ipairs(KT)do parts[#parts+1]={tot[k[1]],KC[k[3]]}end;K.hstack(cv,X+25,y+46,22,parts,function(v)return (W-50)*v/sum end)end
 for _,r in ipairs(rows)do local c=r.key;r.under=function(ry)cv:rect(X+35,ry+10,12,12,c,true)end end
 K.table(view,cv,X+25,y+80,W-38,{{"Enemy Type",30,"l"},{"Kills",620},{"Share",800},{"Per Mission",W-48}},rows)
 return y+h+10
end
local SUBW={ranged="Ranged",bruiser="Bruiser",horde="Horde",melee="Melee",monstrosity="Monstrosity",captain="Captain",daemonhost="Daemonhost"}
local function deaths(view,cv,ms,y,tracker)
 local data=G.build(tracker,not view.scope.all_patches and view.scope.patch or nil,view.scope.mode,E,nil)
 local list={}
 if data then for gid,g in pairs(data.groups)do if gid~="unknown"then for sub,s in pairs(g.subgroups or {})do for _,e in pairs(s.enemies)do if e.total>0 then
  list[#list+1]={e=e.label,g=G.label(gid),sub=sub~=gid and sub or nil,d=e.downs,x=e.deaths,t=e.total}end end end end end end
 table.sort(list,function(a,b)if a.t~=b.t then return a.t>b.t end;if a.x~=b.x then return a.x>b.x end;return a.e<b.e end)
 if #list==0 then return K.empty(view,cv,y,"Nothing Has Downed You Yet")end
 local function own(n,games)if (games or 0)>0 then return tostring(n),string.format("%.1f Per Game",n/games)end;return DASH end
 local dn,dper=own(data.all.downs,data.downs_games);local xn,xper=own(data.all.deaths,data.deaths_games)
 return vcard(view,cv,y,"deaths","What Downed Or Killed You",(K.mode_names[view.scope.mode]or DASH)..", Every Mission",124+#list*24+12,function(cy)
  K.stats(view,cv,X+36,cy+46,{{"Downs",dn,dper},{"Deaths",xn,xper}})
  K.legend(view,cv,X+25,cy+100,{{"sq",KC.down,"Downs"},{"sq",KC.death,"Deaths"}});legend_right(view,cv,cy+100,"Worst First")
  local x0,x1=CX+196,CX+CW-60;local max=5;for _,e in ipairs(list)do max=math.max(max,e.t)end
  local function scale(v)return (x1-x0)*v/max end
  for i,e in ipairs(list)do local yc=cy+124+(i-1)*24+12
   cv:text(e.e,CX,yc-12,190,24,16,C.label);K.hstack(cv,x0,yc-7,14,{{e.d,KC.down},{e.x,KC.death}},scale);cv:text(tostring(e.t),x0+scale(e.t)+10,yc-9,60,18,14,C.value)
  end
 end,function()
  local rows={};for _,e in ipairs(list)do rows[#rows+1]={e.e,e.g..(e.sub and SUBW[e.sub]and ", "..SUBW[e.sub]or ""),tostring(e.d),tostring(e.x),tostring(e.t)}end
  return {{"Enemy",10,"l"},{"Group",320,"l"},{"Downs",800},{"Deaths",950},{"Together",W-48}},rows
 end)
end
-- a clear time follows the Boss Maps switch and a time typed in, so it is worked out each draw rather than kept
local function times(view,cv,ms,y,tracker)
 local done,by,maps,tm={},{},{},{};local backend_maps={}
 -- an imported match's estimate, counted while Imported Matches Count For Records is on, reads with its ~
 local function shown(r,t,backend)if Times.estimate(r)then return Times.estimate_text(t)end;return (backend and Times.format or K.mmss)(t)end
 -- a time counts here only where Speedrunning counts it, so a late join or an unverified clock adds none
 local function counted(r)local t=r.victory and Times.completion(r);return t and t.source=="backend"and Times.counts(r,t)end
 -- as Speedrunning keeps them, a server time drops the mission-clock ones of its own map and difficulty only
 local function where(r)return Times.dkey(r.context)..":"..tostring(r.context.mission_name)end
 for _,r in ipairs(ms)do if counted(r)then backend_maps[where(r)]=true end end
 for _,r in ipairs(ms)do local t=Times.clear_time(r,Times.basis(mod));local b=t~=nil and Times.completion(r).source=="backend";if t and Times.counts(r,Times.completion(r))and (not backend_maps[where(r)]or b)then tm[r]=t;done[#done+1]=r;local name=name_of(tracker,r);local m=by[name];if not m then m={map=name,runs={},fast=t,fast_run=r,backend=b};by[name]=m;maps[#maps+1]=m end;m.runs[#m.runs+1]=r;if (b and not m.backend)or (b==m.backend and t<m.fast)then m.fast,m.fast_run,m.backend=t,r,b end end end
 if #done==0 then return K.empty(view,cv,y,"No Clear Times Yet")end
 -- a server time ranks ahead of a clock one, within a map as Speedrunning ranks them and from map to map: the two clocks' seconds are never
 -- set side by side, so the maps the server timed come first, fastest first, then the ones only the mission clock timed
 local mixed=false;for _,m in ipairs(maps)do if m.backend~=maps[1].backend then mixed=true end end
 table.sort(maps,function(a,b)if a.backend~=b.backend then return a.backend end;if a.fast~=b.fast then return a.fast<b.fast end;return a.map<b.map end)
 -- a server clear ranked over a faster clock clear of its map is marked as one, so the faster dot beside it reads as meant
 for _,m in ipairs(maps)do if m.backend then for _,r in ipairs(m.runs)do if tm[r]<m.fast then m.ahead=true end end end end
 local first,fast=maps[1],maps[1].fast_run
 local function own(r)return shown(r,tm[r],Times.completion(r).source=="backend")end
 local ch=#maps*35+6+30;local bm=(mod.io_display_options and mod.io_display_options()or {}).boss_map_timing
 y=vcard(view,cv,y,"times","Clear Time By Map",next(backend_maps)and "Wins Only, Match Times Where Recorded"or bm and "Wins Only, To The Boss Death On Boss Maps"or "Wins Only, To The Victory Sequence",70+ch+10,function(cy)
  K.legend(view,cv,X+25,cy+46,{{"dot",C.gold,"Fastest On The Map"},{"dot",KC.bar_h,"Slower Clears"}})
  legend_right(view,cv,cy+46,K.plural(#done,"Clear").." On "..K.plural(#maps,"Map")..(mixed and ", Match Times First"or ", Fastest First"))
  local top=cy+70+6;local x0,x1=CX+250,CX+CW-96;local maxT=0;for _,r in ipairs(done)do maxT=math.max(maxT,tm[r])end
  local span=math.ceil(maxT*1.03/300)*300;local step=span>1800 and 600 or 300;local function sx(s)return x0+(x1-x0)*s/span end
  for s=0,span,step do cv:rect(sx(s),top,1,#maps*35,s==0 and C.axis or KC.grid,true);cv:text(s==0 and "0"or (s/60).." min",sx(s)-40,top+#maps*35+8,80,18,14,C.muted,"center")end
  for i,m in ipairs(maps)do local yc=top+(i-1)*35+17
   cv:text(m.map,CX,yc-13,240,26,16,C.value);cv:rect(x0,yc,sx(m.fast)-x0,1,KC.grid,true)
   local shown=dots(#done,m.runs,function(r)return sx(tm[r])end);local kept=false;for _,r in ipairs(shown)do if r==m.fast_run then kept=true end end;if not kept then shown[#shown+1]=m.fast_run end
   for _,r in ipairs(shown)do local t=tm[r];local cx=sx(t);local isf=r==m.fast_run
    K.dot(cv,cx,yc,isf and 6 or 4,isf and C.gold or KC.bar_h);view:_hit("base",cx-12,yc-12,24,24,K.open_run(view,r.id),{bg=C.row_h})end
   cv:text(own(m.fast_run),sx(m.fast)-114,yc-9,100,18,14,m==first and C.gold or C.value,"right")
   if m==first and #m.runs==1 then cv:text("Fastest Of All",sx(m.fast)+14,yc-9,160,18,14,C.muted)end
   if m.ahead then cv:text("Match Time, Ranked First",sx(m.fast)+14,yc-9,240,18,14,C.muted)end
  end
 end,function()
  local rows={};for _,m in ipairs(maps)do local rs={};for _,r in ipairs(m.runs)do rs[#rs+1]=r end;table.sort(rs,function(a,b)return tm[a]<tm[b]end)
   for _,r in ipairs(rs)do rows[#rows+1]={m.map,K.date(r),CN[r.context.class]or DASH,r==m.fast_run and {own(r),m.ahead and "Fastest, Match Time"or "Fastest"}or own(r),act=K.open_run(view,r.id)}end end
  return {{"Map",10,"l"},{"Date",400,"l"},{"Class",650,"l"},{"Clear Time",W-48}},rows
 end)
 local backend=Times.completion(fast).source=="backend"
 view:_card(cv,X,y,W,100,backend and "Your Fastest Match Time"or "Your Fastest Clear",name_of(tracker,fast).." · "..K.date(fast),K.open_run(view,fast.id))
 cv:text(own(fast),CX+12,y+48,CW-24,32,22,C.gold_hi)
 return y+110
end

local function share(view,cv,ms,y,tracker)
 local wait=K.warm(view,ms);local with={};for _,r in ipairs(ms)do if K.info(r).team then with[#with+1]=r end end
 if #with==0 then return K.empty(view,cv,y,wait>0 and "Counting Missions"or "No Team Damage Yet")end
 local function ratio(rs)local m,t=0,0;for _,r in ipairs(rs)do local x=K.info(r).team;m=m+x.mine;t=t+x.total end;return t>0 and m/t or 0 end
 -- a mission is measured against an even split for the players in it; a solo one is all yours, so it counts for none of the numbers
 local team={};for _,r in ipairs(with)do if #K.info(r).team.ops>1 then team[#team+1]=r end end
 -- a squad is four at most: one who left and the one who took their place are one seat
 local function size(t)return math.min(4,#t.ops)end
 local s=strip(view,"share",#with,CX+52,CX+CW-12)
 local best,above=nil,0;for _,r in ipairs(team)do local t=K.info(r).team;local n=size(t);if Imported.ranked(r)and(not best or t.share*n>best.share*size(best))then best=t end;if t.share>1/n then above=above+1 end end
 y=vcard(view,cv,y,"share","Your Share Of Useful Team Damage",wait>0 and "Counting "..K.plural(wait,"More Mission")or #with==#ms and "Every Mission"or #with.." Of "..#ms.." Missions",358+(s.max>0 and 14 or 0),function(cy)
  K.stats(view,cv,X+36,cy+46,{{"Share, Team Missions",#team>0 and K.pc(ratio(team))or DASH},{"Best Mission",best and K.pc(best.share,0).." Of "..size(best).." Players"or DASH},{"Above An Even Split",#team>0 and above.." Of "..#team or DASH}})
  K.legend(view,cv,X+25,cy+100,{{"sq",C.gold,"You"},{"sq",KC.mate1,"Each Teammate"},{"ln",KC.ref,"Even Split For That Team"}})
  local top=cy+124;local x0,x1,l=s.x0,s.x1,s.left;local yT,yB=top+14,top+192;local q=clipped(cv,x0,x1)
  local function scale(v)return (yB-yT)*v end
  K.day_axis(q,with,l,SW,yT-6,yB,top+216);K.axis_y(cv,x0,x1,function(v)return yB-scale(v)end,{0,.25,.5,.75,1},function(v)return math.floor(v*100+.5).."%"end)
  local function faded(c)return {math.floor(c[1]*.35+.5),c[2],c[3],c[4]}end
  for i,r in ipairs(with)do local t=K.info(r).team;local n=size(t);local bx=l+SW*(i-.5)-BW/2;local parts={{t.share,n>1 and C.gold or faded(C.gold)}};local k=0
   for _,o in ipairs(t.ops)do if not o.me then k=k+1;parts[#parts+1]={o.v/t.total,k%2==1 and KC.mate1 or KC.mate2}end end
   K.stack(q,bx,yB,BW,parts,scale)
   if n>1 then q:rect(bx-1,yB-scale(1/n)-1,BW+2,2,KC.ref,true)end
  end
  hits(view,s,with,yT-6,yB-yT+6,8,function(r)local t=K.info(r).team;local n=size(t);return mission_tip(tracker,r,{"Your Share: "..K.pc(t.share),n>1 and "Even Split: "..K.pc(1/n,0)or "Solo Mission"})end)
  scrollbar(view,cv,s,top+228)
 end,function()
  local rows={};for i=#with,1,-1 do local r=with[i];local t=K.info(r).team;rows[#rows+1]={K.dm(K.info(r).day),name_of(tracker,r),CN[r.context.class]or DASH,K.exact(t.mine),K.exact(t.total),K.pc(t.share),act=K.open_run(view,r.id)}end
  return {{"Date",10,"l"},{"Map",90,"l"},{"Class",420,"l"},{"Your Useful Damage",760},{"Team Useful Damage",980},{"Your Share",W-48}},rows
 end)
 local byc,order={},{};for _,r in ipairs(team)do local c=r.context.class;if not byc[c]then byc[c]={c=c,rs={}};order[#order+1]=byc[c]end;table.insert(byc[c].rs,r)end
 for _,c in ipairs(order)do c.avg=ratio(c.rs);c.even=0;for _,r in ipairs(c.rs)do local t=K.info(r).team;c.even=c.even+1/size(t)/#c.rs;if Imported.ranked(r)and(not c.best or t.share*size(t)>c.best.share*size(c.best))then c.best=t end end end
 table.sort(order,function(a,b)return a.avg>b.avg end)
 if #order==0 then return y end
 return vcard(view,cv,y,"classshare","Share By Class",nil,46+#order*28+26+10,function(cy)
  local x0,x1=CX+130,CX+CW-170;local max=.5;for _,c in ipairs(order)do max=math.max(max,c.avg)end;local function sx(v)return x0+(x1-x0)*v/max end
  local top=cy+46
  for i,c in ipairs(order)do local yc=top+(i-1)*28+14
   view:_hit("base",X+12,yc-14,W-24,28,to_class(view,c.c),{bg=C.row_h})
   cv:text(cname(c.c),CX,yc-13,128,26,16,C.label);cv:rect(x0,yc-8,sx(c.avg)-x0,16,C.gold,true);cv:rect(sx(c.even)-1,yc-12,2,24,KC.ref,true)
   local pw=view:_w(K.pc(c.avg),14);cv:text(K.pc(c.avg),sx(c.avg)+10,yc-9,pw+4,18,14,C.value);cv:text(K.plural(#c.rs,"Mission"),sx(c.avg)+18+pw,yc-9,120,18,14,C.muted)
  end
 end,function()
  local rows={};for _,c in ipairs(order)do rows[#rows+1]={cname(c.c),tostring(#c.rs),K.pc(c.avg),c.best and K.pc(c.best.share,0).." Of "..size(c.best).." Players"or DASH,act=to_class(view,c.c)}end
  return {{"Class",10,"l"},{"Missions",500},{"Share",800},{"Best Mission",W-48}},rows
 end)
end
local ORDER={veteran=1,zealot=2,psyker=3,ogryn=4,adamant=5,broker=6,cryptic=7,dauntless=8}
local function classes(view,cv,ms,y,tracker)
 local by,rows={},{}
 for _,r in ipairs(ms)do local c=r.context.class;local x=by[c];if not x then x={c=c,runs={},g=0,w=0,ds={},ks={}};by[c]=x;rows[#rows+1]=x end
  local f=K.info(r);x.runs[#x.runs+1]=r;x.g=x.g+1;if f.win then x.w=x.w+1 end;if f.dmg and not f.fb then x.ds[#x.ds+1]=f.dmg end;if f.kills then x.ks[#x.ks+1]=f.kills end end
 local function avg(t)if #t==0 then return nil end;local s=0;for _,v in ipairs(t)do s=s+v end;return s/#t end
 for _,x in ipairs(rows)do x.avgD=avg(x.ds);x.avgK=avg(x.ks)end
 table.sort(rows,function(a,b)if a.g~=b.g then return a.g>b.g end;return (ORDER[a.c]or 99)<(ORDER[b.c]or 99)end)
 local maxD,maxK=0,0;for _,x in ipairs(rows)do maxD=math.max(maxD,x.avgD or 0);maxK=math.max(maxK,x.avgK or 0)end
 y=vcard(view,cv,y,"classes","Class Comparison",K.mode_names[view.scope.mode]or DASH,46+26+#rows*32+2+12,function(cy,left)
  local kw=view:_w("Win",14)+view:_w("Loss",14)+58;K.legend(view,cv,left-kw-12,cy+16,{{"sq",KC.win,"Win"},{"sq",KC.loss,"Loss"}})
  local top=cy+46;local cw=CW-102;local cols={g=CX+150,wr=CX+178,d=CX+178+math.floor((352-178)*(cw-178)/(704-178)),k=CX+178+math.floor((550-178)*(cw-178)/(704-178)),m=CX+cw}
  local function wid(w)return math.floor(w*(cw-178)/(704-178))end
  cv:text("Class",CX,top,100,20,14,C.muted);cv:text("Games",cols.g-100,top,100,20,14,C.muted,"right");cv:text("Win Rate",cols.wr,top,150,20,14,C.muted)
  cv:text("Average Damage",cols.d,top,200,20,14,C.muted);cv:text("Average Kills",cols.k,top,200,20,14,C.muted);cv:text("Last Missions",cols.m,top,110,20,14,C.muted)
  cv:rect(CX,top+25,CW,1,C.axis,true)
  local function cell(x,w,v,max,label,n,yc)local room=n and 110 or 60;local bw=math.max(0,(w-room)*v/(max>0 and max or 1))
   cv:rect(x,yc-7,w-room,14,KC.track,true);if bw>0 then cv:rect(x,yc-7,bw,14,C.gold,true)end
   local lw=view:_w(label,14);cv:text(label,x+bw+8,yc-9,lw+4,18,14,C.value);if n then cv:text("Over "..n,x+bw+16+lw,yc-9,80,18,14,C.muted)end end
  for i,x in ipairs(rows)do local yy=top+26+(i-1)*32;local yc=yy+16
   view:_hit("base",CX-6,yy,CW+12,32,to_class(view,x.c),{bg=C.row_h})
   cv:text(cname(x.c),CX,yy,140,32,16,C.value);cv:text(tostring(x.g),cols.g-60,yy,60,32,16,C.value,"right")
   cell(cols.wr,wid(148),x.w/x.g,1,K.pc(x.w/x.g,0),nil,yc)
   if x.avgD then cell(cols.d,wid(172),x.avgD,maxD,K.mod(x.avgD),#x.ds,yc)end
   if x.avgK then cell(cols.k,wid(130),x.avgK,maxK,tostring(math.floor(x.avgK+.5)),#x.ks,yc)end
   local show={};for _,r in ipairs(x.runs)do show[#show+1]=r end;local from=math.max(1,#show-5)
   for k=from,#show do cv:rect(cols.m+(k-from)*17,yc-6,12,12,K.info(show[k]).win and KC.win or KC.loss,true)end
   cv:rect(CX,yy+31,CW,1,KC.grid,true)
  end
 end,function()
  local out={};for _,x in ipairs(rows)do out[#out+1]={cname(x.c),tostring(x.g),tostring(x.w),K.pc(x.w/x.g),x.avgD and {K.exact(x.avgD),"Over "..#x.ds}or DASH,x.avgK and {string.format("%.1f",x.avgK),"Over "..#x.ks}or DASH,act=to_class(view,x.c)}end
  return {{"Class",10,"l"},{"Games",300},{"Wins",450},{"Win Rate",600},{"Average Damage",900},{"Average Kills",W-48}},out
 end)
 local drawn=0;for _,x in ipairs(rows)do for _,r in ipairs(x.runs)do if K.info(r).dmg then drawn=drawn+1 end end end
 if drawn==0 then return y end
 return vcard(view,cv,y,"classdots","Damage Per Mission By Class",drawn<=MANY and "One Dot Per Mission"or nil,70+4+#rows*26+28+10,function(cy)
  K.legend(view,cv,X+25,cy+46,{{"dot",KC.win,"Win"},{"dot",KC.loss,"Loss"},{"tk",C.value,"Average"}})
  local top=cy+74;local x0,x1=CX+118,CX+CW-110;local mx=0;for _,x in ipairs(rows)do for _,r in ipairs(x.runs)do mx=math.max(mx,K.info(r).dmg or 0)end end
  local nt,ticks=K.nice(mx*1.02,5);local function sx(v)return x0+(x1-x0)*v/nt end
  for _,v in ipairs(ticks)do cv:rect(sx(v),top,1,#rows*26,v==0 and C.axis or KC.grid,true);cv:text(K.tick(v),sx(v)-40,top+#rows*26+8,80,18,14,C.muted,"center")end
  for i,x in ipairs(rows)do local yc=top+(i-1)*26+13
   cv:text(cname(x.c),CX,yc-13,116,26,16,C.value)
   if x.avgD then cv:rect(sx(x.avgD)-1,yc-9,2,18,C.value,true);cv:text("Avg "..K.mod(x.avgD),x1+16,yc-9,100,18,14,C.muted)end
   for _,r in ipairs(dots(drawn,x.runs,function(r)local v=K.info(r).dmg;return v and sx(v)end,function(r)return K.info(r).win end))do local f=K.info(r);if f.dmg then local cx=sx(f.dmg);K.dot(cv,cx,yc,4,f.win and KC.win or KC.loss);view:_hit("base",cx-10,yc-10,20,20,K.open_run(view,r.id),{bg=C.row_h})end end
  end
 end,function()
  local out={};for _,x in ipairs(rows)do local rs={};for _,r in ipairs(x.runs)do if K.info(r).dmg then rs[#rs+1]=r end end;table.sort(rs,function(a,b)return K.info(a).dmg>K.info(b).dmg end)
   for _,r in ipairs(rs)do local f=K.info(r);out[#out+1]={cname(x.c),K.dm(f.day),name_of(tracker,r),result(r),{K.exact(f.dmg),f.fb_note},act=K.open_run(view,r.id)}end end
  return {{"Class",10,"l"},{"Date",200,"l"},{"Map",320,"l"},{"Result",750,"l"},{"Damage",W-48}},out
 end)
end
local DRAW={results=results,damage=damage,kills=kills,deaths=deaths,times=times,share=share,classes=classes}
return function(view,cv,popup)
 local tracker=view:_tracker();local m=view.model
 if not tracker or not m or m.empty then view:_card(cv,D.left,D.row2,D.width,92,"No Missions Recorded Yet");return end
 if view.io_params and view.io_params.trends then view.io_trend_tab=view.io_params.trends;view.io_params.trends=nil end
 local tab=view.io_trend_tab;if not DRAW[tab]then tab="results";view.io_trend_tab=tab end
 -- Deaths counts every difficulty, so on that tab Difficulty is dimmed
 view:_scope(cv,popup,m,true,tab=="deaths")
 local label;for _,t in ipairs(TABS)do if t[1]==tab then label=t[2]end end
 view.io_crumbs={{"Trends",tab~="results"and function()view.io_trend_tab="results"end or nil},{label}}
 K.tabs(view,cv,TABS,tab,function(v)view.io_trend_tab=v;if view.scroll then view.scroll.trends=0 end end)
 local ms=K.chron(view)
 view:_sheet(cv,D.sheet)
 if #ms==0 and tab~="deaths"then K.empty(view,cv,D.sheet,"No Missions In This View")
 else DRAW[tab](view,cv,ms,D.sheet,tracker)end
 view:_sheet_end(cv)
end
