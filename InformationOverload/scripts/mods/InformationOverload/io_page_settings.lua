-- Information Overload: Settings, bound to the mod's own saved options.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local D=mod:io_dofile(base.."io_view_definitions")
local P=mod:io_dofile(base.."io_data_people")
local Overview=mod:io_dofile(base.."io_overview")
local Nav=mod:io_dofile(base.."dashboard_navigation")
local I=mod:io_dofile(base.."player_identity")
local FriendStats=mod:io_dofile(base.."friend_stats")
local S=mod:io_dofile(base.."scoreboard")
local Screens=mod:io_dofile(base.."io_page_screens")
local Backup=mod:io_dofile(base.."statistics_backup")
local Patch=mod:io_dofile(base.."game_patch")
local Icons=mod:io_dofile(base.."io_icons")
local Popup=mod:io_dofile(base.."io_popup")
local Note=mod:io_dofile(base.."io_note")
local Proximity=mod:io_dofile(base.."squad_proximity")
local Imported=mod:io_dofile(base.."imported_records")
local Private=mod:io_dofile(base.."private_games")
local Attribution=mod:io_dofile(base.."attribution_settings")
-- the switch under Import From Other Mods
local IMPORTED_TITLE="Imported Matches Count For Records"
local IMPORTED_HELP="Lets imported matches from other mods hold records and bests, their estimated times included."
local C,F=D.c,D.font
local X,W=D.left,D.width
local RX=X+W-27
local function opts()return mod.io_display_options and mod.io_display_options()or {}end
local function set_opt(k,v)if mod.io_set_display_option then mod.io_set_display_option(k,v)end end
local function popup(title,body,label,fn)
 if not (Managers.event and Managers.event.trigger)then return fn()end
 Managers.event:trigger("event_show_ui_popup",{title_text_unlocalized=title,description_text_unlocalized=body,
  options={{text=label,no_localization=true,close_on_pressed=true,callback=function()if mod.io_current()then fn()end end},{text="Cancel",no_localization=true,close_on_pressed=true,hotkey="back"}}})
end
-- a row the intro names glows gold, and says where it is so the sheet can bring it into view
local LIT_FILL,LIT_RINGS=D.rgba(221,183,99,.06),{D.rgba(221,183,99,.22),D.rgba(221,183,99,.1)}
local function lit_row(view,cv,y,h,title)
 local hi=view.intro and view.intro.hi;local on=mod.io_report_glow and mod.io_report_glow[title]or false
 for _,t in ipairs(hi or {})do if t==title then on=true end end
 if not on then return end
 local x,w,z=X+1,W-14,cv.z;view.io_lit_at={y,h}
 cv.z=4;cv:rect(x,y,w,h,LIT_FILL);cv.z=6;cv:edges(x,y,w,h,1,C.gold);cv:edges(x-3,y-3,w+6,h+6,3,LIT_RINGS[1]);cv:edges(x-7,y-7,w+14,h+14,4,LIT_RINGS[2]);cv.z=z
end
local function row(view,cv,y,title,desc,msg,ctl,indent,dim,minh)
 local x=X+(indent or 0);cv:rect(X+1,y,W-14,1,C.line,true)
 -- the help wraps short of the row's switch, button or choice, so a long line never runs under it
 local lines=type(desc)=="table"and desc or desc and P.wrap(view,desc,14,ctl and math.min(1000,RX-200-(x+36))or 1000,F.medium)or {}
 local sub=#lines>0 or msg~=nil
 cv:text(title,x+36,y+(sub and 8 or 0),700,sub and 24 or 55,indent and 14 or 16,dim and C.muted or indent and C.label or C.value)
 local ty=y+30
 for i,l in ipairs(lines)do cv:text(l,x+36,ty,1000,22,14,i==lines.hi and C.value or C.muted,"left",F.medium);ty=ty+22 end
 if msg then cv:text("“"..msg.."”",x+36,ty,900,22,14,C.label,"left",F.medium);ty=ty+22 end
 local h=math.max(sub and ty-y+10 or 55,minh or 0)
 lit_row(view,cv,y,h,title)
 if ctl then ctl(y,h)end
 return h
end
-- a shut switch wears the lock a shut tab does
local function toggle(view,cv,on,fn,shut)return function(y,h)local ty=y+math.floor((h-24)/2);P.toggle(view,cv,RX-46,ty,on,fn,shut)
 if shut then cv:icon(Icons.lock,RX-68,ty+5,C.muted,nil,14)end end end
local function button(view,cv,w,label,fn,o)return function(y,h)P.button(view,cv,RX-w,y+math.floor((h-34)/2),w,34,label,fn,o)end end
local function note(cv,y,text)cv:text(text,X+36,y,1100,22,14,C.muted,"left",F.medium)end
local function display(view,cv,popup_cv,y)
 local o=opts()
 local h=45
 local fmt={{value="compact",label="Compact K/M"},{value="separators",label="Full Numbers"}}
 local cur=o.numbers=="separators"and "separators"or "compact";for _,v in ipairs(fmt)do v.current=cur end
 h=h+row(view,cv,y+h,"Number Format","Compact shows 12.3K and 1.2M, Full Numbers shows every digit.",nil,function(ry,rh)
  P.select(view,cv,popup_cv,"set_numbers",RX-280,ry+14,280,cur=="separators"and "Full Numbers"or "Compact K/M",fmt,function(v)set_opt("numbers",v)end)end)
 local fav=o.favorite_class;local classes={{value="none",label="None",current=fav or "none"}}
 for _,c in ipairs(Nav.classes)do classes[#classes+1]={value=c,label=Overview.class_names[c]or c,current=fav or "none"}end
 h=h+row(view,cv,y+h,"Favourite Class","Marked in the Overview classes table.",nil,function(ry)
  P.select(view,cv,popup_cv,"set_favourite",RX-280,ry+14,280,fav and Overview.class_names[fav]or "None",classes,function(v)set_opt("favorite_class",v~="none"and v or nil)end)end)
 local leave=Nav.show_leave_abuse()
 h=h+row(view,cv,y+h,"Name Leave Abusers","Lists who left and rejoined in Havoc to escape a Trapper net, a knock-off or a death, under Team › Fun. Off shows counts only.",nil,
  toggle(view,cv,leave,function()mod:set("show_leave_abuse",not leave,true)end))
 local keep=mod:get("keep_page_place")==true
 h=h+row(view,cv,y+h,"Pages Keep Your Place","Moving to another page and back keeps where you were inside it. Off, a page always opens at its start. Clicking the page you are on takes you to its start either way.",nil,
  toggle(view,cv,keep,function()mod:set("keep_page_place",not keep,true)end))
 local played=mod:get("pages_open_on")~="last_picked";local cur_open=played and "last_played"or "last_picked"
 local open_on={{value="last_played",label="Last Played",current=cur_open},{value="last_picked",label="Last Picked",current=cur_open}}
 h=h+row(view,cv,y+h,"Pages Open On","Last Played opens on the mode of your newest match. Last Picked opens on the mode you last chose.",nil,function(ry)
  P.select(view,cv,popup_cv,"set_pages_open_on",RX-280,ry+14,280,played and "Last Played"or "Last Picked",open_on,function(v)mod:set("pages_open_on",v,true)end)end)
 return h,"Display"
end
-- a screen's own rows, drawn from what its module lists; a row's default stands until it is changed
-- Minute By Minute's picture, 232 by 74 left of its switch: on, a bar a minute of damage over kills with a death marked at its time; off, the two lanes
local CLK={gold={204,221,183,99},kills={115,169,191,153},rust={255,196,96,64},line={255,60,78,57},value={255,216,229,207},label={255,169,191,153},back={230,4,7,5},hole={255,4,7,5}}
local CDMG,CKIL={4,7,9,6,8,10,7,9,11,8,6,9,12,10,8,9},{3,4,5,3,4,6,4,5,6,4,3,5,6,5,4,5}
local function clock_picture(cv,x,y,on)
 cv.z=4;cv:rect(x,y,232,74,CLK.back);cv:rect(x,y,232,1,CLK.line);cv:rect(x,y+73,232,1,CLK.line);cv:rect(x,y,1,74,CLK.line);cv:rect(x+231,y,1,74,CLK.line)
 cv.z=5
 if on then local x0,bw,base=x+10,13,y+50
  cv:rect(x0,base,bw*16,1,CLK.line)
  for i,v in ipairs(CDMG)do cv:rect(x0+(i-1)*bw+1,base-v*3.2,bw-2,v*3.2,CLK.gold)end
  for i,v in ipairs(CKIL)do cv:rect(x0+(i-1)*bw+1,base+1,bw-2,v*1.6,CLK.kills)end
  local dx=x0+11*bw+bw/2;cv:rect(dx-.6,y+8,1.2,base+10-(y+8),CLK.rust);cv:circle(dx,y+8,3.4,CLK.rust)
  cv:text("11:40 · Crusher",dx-130,y+2,124,14,10,CLK.value,"right",F.body)
  cv:text("0:00",x0,y+61,60,12,10,CLK.label,"left",F.body);cv:text("15:00",x0+bw*16-60,y+61,60,12,10,CLK.label,"right",F.body)
 else
  for _,l in ipairs({{26,"You"},{52,"Teammates"}})do cv:text(l[2],x+10,y+l[1]-7,60,14,10,CLK.label,"left",F.body);cv:rect(x+70,y+l[1],150,1,CLK.line)end
  local function ring(px,py)cv:circle(x+px,y+py,3.6,CLK.gold);cv.z=6;cv:circle(x+px,y+py,2.2,CLK.hole);cv.z=5 end
  ring(118,26);cv:circle(x+196,y+26,3.6,CLK.rust);ring(92,52);ring(150,52);cv:circle(x+171,y+52,3.6,CLK.rust)
  cv:text("0:00",x+70,y+61,60,12,10,CLK.label,"left",F.body);cv:text("15:00",x+160,y+61,60,12,10,CLK.label,"right",F.body)
 end
end
local PICTURES={clock=clock_picture}
-- a row of labelled switches, one setting each, laid right to left from the row's edge, five at most to a line and the first line the fullest;
-- the help wraps short of the widest line and the row grows to hold every line
local function toggles_row(view,cv,y,r)
 -- a row may name how many switches each line holds; otherwise at most five a line, the first the fullest
 local n=#r.toggles;local lines=r.lines
 if not lines then local nl=math.ceil(n/5);local per=math.ceil(n/nl);lines={};for l=1,nl do lines[l]=math.min(per,n-per*(l-1))end end
 local nl,set,left,first=#lines,{},RX,1
 for l=1,nl do local x=RX+24;local last=first+lines[l]-1
  for i=last,first,-1 do local t=r.toggles[i];local v=mod:get(t.key);if v==nil then v=t.default end
   local lw=view:_w(t.label,14,F.medium);x=x-24-46;set[i]={t=t,v=v==true,tx=x,lx=x-8-lw,lw=lw,line=l};x=x-8-lw end
  left=math.min(left,x);first=last+1 end
 local block=24+34*(nl-1)
 return row(view,cv,y,r.label,P.wrap(view,r.help,14,left-40-(X+36),F.medium),nil,function(ry,rh)local top=ry+math.floor((rh-block)/2)
  for _,s in ipairs(set)do local ty=top+34*(s.line-1);cv:text(s.t.label,s.lx,ty,s.lw+4,24,14,s.v and C.value or C.label,"left",F.medium)
   P.toggle(view,cv,s.tx,ty,s.v,function()mod:set(s.t.key,not s.v,true)end)end end,nil,nil,block+38)
end
local function screen_rows(view,cv,popup_cv,y,h,id,skip)
 local m=mod.io_screens and mod.io_screens[id]
 if not m then if not skip then note(cv,y+h+8,"Nothing to set here yet.");h=h+38 end;return h end
 for _,r in ipairs(m.rows or {})do if not (skip and r.key and skip[r.key])then local v=r.key and mod:get(r.key);if v==nil then v=r.default end
  if r.kind=="toggles"then h=h+toggles_row(view,cv,y+h,r)
  elseif r.kind=="select"then local list,shown={},tostring(v)
   for _,c in ipairs(r.choices or {})do list[#list+1]={value=c.value,label=c.label,current=v};if c.value==v then shown=c.label end end
   h=h+row(view,cv,y+h,r.label,r.help,nil,function(ry)P.select(view,cv,popup_cv,"set_"..r.key,RX-280,ry+14,280,shown,list,function(x)mod:set(r.key,x,true)end)end)
  elseif r.picture and PICTURES[r.picture]then local sw=toggle(view,cv,v==true,function()mod:set(r.key,v~=true,true)end)
   -- the help wraps short of the picture, which stands left of the switch
   h=h+row(view,cv,y+h,r.label,P.wrap(view,r.help,14,620,F.medium),nil,function(ry,rh)PICTURES[r.picture](cv,RX-46-20-232,ry+math.floor((rh-74)/2),v==true);sw(ry,rh)end)
  else h=h+row(view,cv,y+h,r.label,r.help,nil,toggle(view,cv,v==true,function()mod:set(r.key,v~=true,true)end))end
 end end
 return h
end
local NAME={};for _,s in ipairs(Screens.list)do NAME[s.id]=s.name end
local function screen_tab(id)return function(view,cv,popup_cv,y)return screen_rows(view,cv,popup_cv,y,45,id),NAME[id]end end
local function endscreen(view,cv,popup_cv,y)
 local rating=mod:get("hide_mission_rating")~=false;local h=screen_rows(view,cv,popup_cv,y,45,"endscreen",{hide_game_scoreboard=true})
 h=h+row(view,cv,y+h,"Remove Game's Mission Rating","Hides the thumbs up and down on the end screen that ask you to rate the mission.",nil,
  toggle(view,cv,rating,function()mod:set("hide_mission_rating",not rating,true)end))
 -- Remove Game's Scoreboard comes last, under the rating
 local others={};local E0=mod.io_screens and mod.io_screens.endscreen;for _,r in ipairs(E0 and E0.rows or {})do if r.key~="hide_game_scoreboard"then others[r.key]=true end end
 h=screen_rows(view,cv,popup_cv,y,h,"endscreen",others)
 local E=mod.io_screens and mod.io_screens.endscreen
 if E and E.KEEP then local m,K=E.keep_minutes(),E.KEEP
  -- wrapped short of the slider and the minutes named left of it
  local help=P.wrap(view,"Keeps the end of mission 'Debrief' screen from automatically ending after 1 minute. 0 keeps it up indefinitely. If kept open beyond approx 2 minutes, the server will give up from trying to add you back into your strike team.",14,700,F.medium)
  h=h+row(view,cv,y+h,"Prolong End Screen",help,nil,function(ry,rh)
   P.slider(view,cv,"endscreen_keep_up_minutes",RX-220,ry+math.floor((rh-24)/2),220,m,K.min,K.max,m==0 and "Indefinite"or P.plural(m,"Minute"),function(v)mod:set("endscreen_keep_up_minutes",v,true)end)end)
 end
 return h,NAME.endscreen
end
local function buttons(view,cv,list)return function(y,h)local x=RX;for i=#list,1,-1 do local b=list[i];x=x-b[2];P.button(view,cv,x,y+math.floor((h-34)/2),b[2],34,b[1],b[3]);x=x-10 end end end
local function pct(n)return string.format("%.0f%%",100*n)end
-- the outline of a scoreboard layout, drawn on a 200 by 110 grid and fitted to the right of the box given; gold is your own row
local INK,INK2={255,91,106,82},{255,63,76,57}
local FIRST={30,22,16,12}
local function outline(cv,layout,x,y,w,h)
 local k=math.min(w/200,h/110);local ox,oy=x+w-200*k,y+(h-110*k)/2
 local function r(a,b,c,d,col)cv:rect(ox+a*k,oy+b*k,c*k,d*k,col)end
 local function box(a,b,c,d,col)cv:edges(ox+a*k,oy+b*k,c*k,d*k,math.max(1,1.5*k),col)end
 if layout=="table"then
  for i=0,3 do local ry,you=16+i*22,i==0
   if you then r(0,ry,3,16,C.gold)end;r(8,ry+3,you and 52 or 46,5,you and C.gold or INK);r(8,ry+11,30,3,INK2)
   for j=0,4 do r(78+j*24,ry+4,16,7,j==0 and you and C.gold or INK)end
   if i<3 then r(8,ry+19,192,1/k,INK2)end
  end
 elseif layout=="cards"then
  for i=0,3 do local cx,you=i*50,i==0;local c=you and C.gold or INK
   box(cx+1,1,44,106,c);r(cx+6,8,26,5,c);r(cx+6,24,30,11,c);r(cx+6,42,FIRST[i+1],3,you and C.gold or INK2)
   for j=0,3 do r(cx+6,56+j*11,16,3,INK2);r(cx+28,55+j*11,10,5,INK)end
  end
 elseif layout=="strip"then
  local x0=118;box(x0,1,80,108,INK);r(x0+6,7,36,6,INK)
  for i=0,3 do local ry,you=22+i*21,i==0;local c=you and C.gold or INK
   if you then r(x0+2,ry,2,17,C.gold)end;r(x0+6,ry+2,28,4,c);r(x0+54,ry+1,20,6,c);r(x0+6,ry+10,FIRST[i+1]*2,2.5,you and C.gold or INK2);r(x0+6,ry+15,54,2,INK2)
  end
 end
end
-- the chosen layout is outlined in the row's empty middle, and while its picker is open the one under the pointer; Off shows nothing
local function peek(view,cv,id,current,y,h)
 local hv=view.dd==id and type(view.io_hkey)=="string"and view.io_hkey:match("^"..id.."|(%a+)$")
 outline(cv,hv or current,RX-280-40-170,y+10,170,h-20)
end
-- where each sits, as the share of the screen to its left and above it; Move shows its scene, the key held or the Esc menu
local function places(view,cv,y,h,o,list)
 local sw,sh=view:_screen();local layout=o.layout=="off"and "cards"or o.layout
 local get=function(key)return mod:get(key)end;local key=get("dashboard_key");local tab_key=key==nil or type(key)=="table"and key[1]=="tab"and key[2]==nil
 local sb=mod.io_scoreboard;local live=sb and sb.live and sb.live();local n=live and #live.squad>0 and #live.squad or 4
 for _,e in ipairs(list)do local k=S.KEYS[e[1]]
  -- the box Move shows for it
  local below=e[1]=="squad"and sb and sb.tab_below and sb.tab_below(sw,sh,function(_,s,size,font)return view:_w(s,size,font)end)
  local b=S.move_boxes(e[1],o,tab_key,layout,n,sw,sh,get,below)[1];local x,yy=b.x,b.y
  local desc=(mod:get(k[1])==nil and "Starts "or "Moved to ")..pct(x/sw).." from the left and "..pct(yy/sh).." from the top."
  h=h+row(view,cv,y+h,e[2],desc,nil,buttons(view,cv,{{"Move",110,function()view.io_move=e[1];view.dd=nil end},{"Reset",110,function()mod:set(k[1],nil);mod:set(k[2],nil,true)end}}))
 end
 return h
end
-- what a tap and a hold of I/O's key do, on the Scoreboard tab, or on the Tracker tab while the Scoreboard screen is off
local function key_row(view,cv,popup_cv,y,o)
 local list,shown={},S.KEY_MODES[1][2];for _,l in ipairs(S.KEY_MODES)do list[#list+1]={value=l[1],label=l[2],current=o.key};if l[1]==o.key then shown=l[2]end end
 return row(view,cv,y,"I/O's Key In Missions",{"What a tap and a hold of I/O's key do in a mission.",o.own_key and "A Scoreboard Key is bound in Mod Options, so it shows the scoreboard and I/O's key only opens the panel."or "Uses I/O's key unless a Scoreboard Key is bound in Mod Options."},nil,function(ry)
  P.select(view,cv,popup_cv,"set_scoreboard_key",RX-360,ry+14,360,shown,list,function(v)mod:set("scoreboard_key_mode",v,true)end)end)
end
local function scoreboard(view,cv,popup_cv,y)
 local o=S.options(function(k)return mod:get(k)end);local h=45
 local list,shown={},"Squad Cards";for _,l in ipairs(S.LAYOUTS)do list[#list+1]={value=l[1],label=l[2],current=o.layout};if l[1]==o.layout then shown=l[2]end end
 local elist,eshown={},"Squad Cards";for _,l in ipairs(S.LAYOUTS)do elist[#elist+1]={value=l[1],label=l[2],current=o.end_layout};if l[1]==o.end_layout then eshown=l[2]end end
 h=h+key_row(view,cv,popup_cv,y+h,o)
 local rh=row(view,cv,y+h,"Scoreboard In Missions","Shown in a mission by the key, as set above.",nil,function(ry)
  P.select(view,cv,popup_cv,"set_scoreboard",RX-280,ry+14,280,shown,list,function(v)mod:set("scoreboard_layout",v,true)end)end)
 peek(view,cv,"set_scoreboard",o.layout,y+h,rh);h=h+rh
 rh=row(view,cv,y+h,"Scoreboard On The End Screen","Shown on the end screen by the key, as set above.",nil,function(ry)
  P.select(view,cv,popup_cv,"set_scoreboard_end",RX-280,ry+14,280,eshown,elist,function(v)mod:set("scoreboard_end_layout",v,true)end)end)
 peek(view,cv,"set_scoreboard_end",o.end_layout,y+h,rh);h=h+rh
 h=h+row(view,cv,y+h,"Extra Stats","Adds boss damage, weakspots hit, critical hits and kills by kind to the Squad Table and Squad Cards.",nil,toggle(view,cv,o.extra,function()mod:set("scoreboard_extra",not o.extra,true)end))
 h=h+row(view,cv,y+h,"Live Stats","Shows squad damage, kills and HP lost during missions.",nil,toggle(view,cv,mod:get("scoreboard_live")==true,function()mod:set("scoreboard_live",mod:get("scoreboard_live")~=true,true)end))
 h=h+row(view,cv,y+h,"Boss Damage Popup","Shows damage to each defeated boss for 12 seconds. Captures while enabled; excludes void shields.",nil,toggle(view,cv,mod:get("scoreboard_boss")==true,function()mod:set("scoreboard_boss",mod:get("scoreboard_boss")~=true,true)end))
 h=places(view,cv,y,h,o,{{"squad","Scoreboard Position","held"},{"live","Live Stats Position"},{"boss","Boss Popup Position"}})
 for _,kind in ipairs({"live","boss"})do
  local key="scoreboard_"..kind.."_size";local n=math.floor(S.small_scale(kind,function(k)return mod:get(k)end)*100+.5)
  h=h+row(view,cv,y+h,kind=="live"and "Live Stats Size"or "Boss Popup Size","Scales the whole overlay, including text. Default: 65%.",nil,function(ry,rh)
   P.slider(view,cv,key,RX-220,ry+math.floor((rh-24)/2),220,n,40,120,n.."%",function(v)mod:set(key,v,true)end)end)
 end
 h=screen_rows(view,cv,popup_cv,y,h,"scoreboard",{scoreboard_layout=true,scoreboard_end_layout=true})
 return h,NAME.scoreboard
end
local function tracker_tab(view,cv,popup_cv,y)
 local o=S.options(function(k)return mod:get(k)end);local h=45
 -- the Mission Timer heads the Tracker tab
 local d=mod.io_display_options and mod.io_display_options()or {}
 h=h+row(view,cv,y+h,"Mission Timer","The mission clock in the top left while you play.",nil,toggle(view,cv,d.mission_timer==true,function()set_opt("mission_timer",not d.mission_timer)end))
 if not Screens.on("scoreboard")then h=h+key_row(view,cv,popup_cv,y+h,o)end
 h=h+row(view,cv,y+h,"Tracker Panel On Esc","Your mission time, kill streak, downs and kills beside the Esc menu.",nil,toggle(view,cv,o.esc,function()mod:set("scoreboard_esc",not o.esc,true)end))
 h=h+row(view,cv,y+h,"Tracker Panel On Held","Adds the Esc menu's Tracker Panel to the scoreboard's keybind.",nil,toggle(view,cv,o.this_mission,function()mod:set("scoreboard_this_mission",not o.this_mission,true)end))
 h=h+row(view,cv,y+h,"Tracker Panel While Dead","'Tracker Panel' while you wait to be rescued.",nil,toggle(view,cv,o.dead,function()mod:set("scoreboard_dead",not o.dead,true)end))
 h=h+row(view,cv,y+h,"Tracker Panel On End Screen","Adds the tracker panel above the squad when you hold its key, during the end screen.",nil,toggle(view,cv,o.end_tm,function()mod:set("scoreboard_end_tm",not o.end_tm,true)end))
 h=places(view,cv,y,h,o,{{"tm","Tracker Panel Position","held"},{"tm_esc","Tracker Panel Position In The Esc Menu","esc"}})
 do local sw,sh=view:_screen();local get=function(k)return mod:get(k)end;local _,_,f=S.tab_slot(sw,sh,get);local v=math.floor(100*f+.5);local K=S.TAB_SIZE
  h=h+row(view,cv,y+h,"Tracker Panel Size",P.wrap(view,"How big the Tracker Panel shows.",14,620,F.medium),nil,function(ry,rh)
   P.slider(view,cv,"scoreboard_tab_size",RX-220,ry+math.floor((rh-24)/2),220,math.max(K.min,math.min(K.max,v)),K.min,K.max,v.."%",function(n)mod:set("scoreboard_tab_size",n,true)end)
   P.button(view,cv,RX-480,ry+math.floor((rh-34)/2),90,34,"Reset",function()mod:set("scoreboard_tab_size",nil,true)end,{dis=not S.tab_size(get)})end)
 end
 h=screen_rows(view,cv,popup_cv,y,h,"tracker",{scoreboard_this_mission=true,scoreboard_esc=true,scoreboard_dead=true,scoreboard_end_tm=true})
 return h,NAME.tracker
end
-- one switch shown in two places, Counting and Data
local function imported_row(view,cv,y)local counted=Imported.on();return row(view,cv,y,IMPORTED_TITLE,IMPORTED_HELP,nil,toggle(view,cv,counted,function()mod:set(Imported.KEY,not counted,true)end))end
local function counting(view,cv,popup_cv,y)
 local o=opts();local policy=mod.io_history_policy and mod.io_history_policy()or {}
 note(cv,y+45,"These change what counts toward records and streaks. Statistics are rebuilt once you are back in the Mourningstar.");local h=72
 for _,e in ipairs({{"late_join","Late-Join Partial Missions","Missions you joined after they started."},{"rejoined","Rejoined Partial Missions","Missions you left and came back to."},{"early_leave","Early-Leave Missions","Missions you left before the end."}})do
  h=h+row(view,cv,y+h,e[2],e[3],nil,toggle(view,cv,policy[e[1]]~=false,function()if mod.io_toggle_history_policy then mod.io_toggle_history_policy(e[1])end end))
 end
 h=h+row(view,cv,y+h,"Boss Maps: Time To The Boss Death","On boss maps, the clear time stops when the final boss dies.",nil,toggle(view,cv,o.boss_map_timing==true,function()set_opt("boss_map_timing",not o.boss_map_timing)end))
 local tracked=mod:get("friend_stats_scope")~="off"
 h=h+row(view,cv,y+h,"Stats For Tracked Players","Keep stats for the players you track, as well as for your Steam friends.",nil,toggle(view,cv,tracked,function()mod:set("friend_stats_scope",tracked and "off"or "friends",true)end))
 local separate=not Private.on()
 h=h+row(view,cv,y+h,"Keep Private Games Separate",{"Keeps your private games in their own separate records under Private.","Disabling counts your private matches' records and bests among normal games."},nil,toggle(view,cv,separate,function()mod:set(Private.KEY,not separate,true)end))
 h=h+imported_row(view,cv,y+h)
 return h,"Counting"
end
-- each teammate's missions with you and the newest one's start, under every key a row names them by
local function together(runs,data)
 local out={};I.learn(data)
 for _,run in ipairs(runs)do local c=run.context or {};local seen={}
  local function add(p)if type(p)=="table"and not p.personal then local k=I.key(p);if k then seen[k]=true end;if p.account_id then seen["account:"..tostring(p.account_id)]=true end end end
  for _,p in pairs(c.operative_roster or {})do add(p)end;for _,p in pairs(run.operative_clutches or {})do add(p)end;for _,p in pairs(I.team_accounts(data,c))do add(p)end
  for k in pairs(seen)do local t=out[k];if t then t.n=t.n+1 else out[k]={n=1,last=run.started_at}end end
 end
 return out
end
local function noon(y,m,d)return os.time({year=tonumber(y),month=tonumber(m),day=tonumber(d),hour=12})/86400 end
local function ago(ts)local y,m,d=tostring(ts or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)");if not y then return nil end
 local n=math.floor(noon(os.date("%Y"),os.date("%m"),os.date("%d"))-noon(y,m,d)+.5)
 return n<=0 and "Today"or n==1 and "Yesterday"or n<7 and n.." Days Ago"or "On "..P.day(ts)end
local function shared(t)if not t then return "Not Played Together Yet"end;local when=ago(t.last)
 return (when and "Last Played Together "..when..", "or "")..t.n..(t.n==1 and " Mission Shared"or " Missions Shared")end
local function tracked_players(view,cv,popup_cv,y,tracker)
 local h=45;local ft=tracker and tracker.data.friend_tracking or {};local tracked=ft.tracked or {};local aliases=ft.aliases or {}
 local any=false
 local people=tracker and FriendStats.people(tracker.data)or {}
 local list={};for id,name in pairs(tracked)do local p=I.lookup(people,id);list[#list+1]={id=id,value=name,name=aliases[id]or p and p.name or type(name)=="string"and name or "Steam Name Unavailable"}end
 -- one untracked here keeps its row, greyed with Track, until the list is next opened, so a misclick is one click to undo
 local dropped=view.io_dropped or {}
 for id,e in pairs(dropped)do if I.lookup(tracked,id)==nil then list[#list+1]={id=id,value=e.value,name=e.name,off=true}end end
 table.sort(list,function(a,b)if a.name~=b.name then return a.name<b.name end;return tostring(a.id)<tostring(b.id)end)
 if #list==0 then note(cv,y+45,"No tracked players yet.");h=72 end
 local met=tracker and together(Overview.runs(tracker),tracker.data)or {}
 for _,p in ipairs(list)do any=true
  h=h+row(view,cv,y+h,p.name,shared(I.lookup(met,p.id)),nil,p.off and button(view,cv,110,"Track",function()dropped[p.id]=nil;mod.io_friend_action(p.id,"track",type(p.value)=="string"and p.value or nil)end)
   or button(view,cv,110,"Tracked",function()view.io_dropped=view.io_dropped or {};view.io_dropped[p.id]={name=p.name,value=p.value};mod.io_friend_action(p.id,"untrack")end,{sel=true}),nil,p.off)
 end
 cv:text("Teammates From Your Last Missions",X+36,y+h+4,600,26,16,C.gold);h=h+32
 local seen,recent={},{}
 for _,run in ipairs(tracker and Overview.runs(tracker)or {})do if #recent>=8 then break end
  local team={}
  for _,p in pairs(run.context.operative_roster or {})do local id=I.key(p)
   if id and not p.personal and not seen[id]and I.lookup(tracked,id)==nil and I.lookup(dropped,id)==nil then local name=I.lookup(aliases,id)or p.steam_name or p.friend_name or p.name
    if type(name)=="string"and name~=""then seen[id]=true;team[#team+1]={id=id,name=name,cls=p.class,run=run}end end
  end
  table.sort(team,function(a,b)if a.name~=b.name then return a.name<b.name end;return a.id<b.id end)
  for _,r in ipairs(team)do if #recent<8 then recent[#recent+1]=r end end
 end
 if #recent==0 then cv:rect(X+1,y+h,W-14,1,C.line,true);note(cv,y+h+8,"Unnamed teammates are left out.");h=h+40 end
 -- Steam friends are always kept, so they show as Friend rather than offering Track
 for _,r in ipairs(recent)do local on=I.lookup(tracked,r.id)~=nil;local friend=people[r.id]and people[r.id].friend
  h=h+row(view,cv,y+h,r.name..(r.cls and " ("..(P.class_names[r.cls]or r.cls)..")"or ""),"Last Seen On "..tracker:run_mission_name(r.run.context)..", "..P.day(r.run.started_at),nil,
   friend and button(view,cv,110,"Friend",nil,{sel=true})or button(view,cv,110,on and "Tracked"or "Track",function()mod.io_friend_action(r.id,on and "untrack"or "track",r.name)end,{sel=on}))
 end
 return h,"Tracked Players"
end
-- Auto-Claim Weekly Rewards off until turned on, the rest on until turned off; Let Teammates Start Your Assignment acts only while
-- the board runs, so it alone is dimmed and shut while the board is off
local HAVOC_ROWS={{"havoc_allow_remote_start","Let Teammates Start Your Assignment","Teammates on the Havoc Board can start the mission vote on your Assignment once you have voted for it yourself.",true,true},
 {"havoc_auto_claim","Auto-Claim Weekly Rewards","Claims your Havoc weekly reward cache for you when you reach the Mourningstar.",false},
 {"havoc_map_screenshots","Extra Map Screenshots","Fades through multiple extra screenshots of the currently selected mission, use LMB and RMB to flip through them manually.",true}}
local function havoc_board(view,cv,popup_cv,y)
 -- with the Havoc screen off on the Screens tab all four are shut
 local screen=Screens.on("havoc");local board=mod:get("havoc_board")~=false
 local h=45+row(view,cv,y+45,"Strike Team Sharing","Shares your Havoc Assignment and votes with Strike Team members running I/O, and shows you theirs.",nil,
  toggle(view,cv,board,function()mod:set("havoc_board",not board,true)end,not screen),nil,not screen)
 for _,r in ipairs(HAVOC_ROWS)do local v=mod:get(r[1]);local on=v==true or v==nil and r[4];local open=screen and(board or not r[5])
  h=h+row(view,cv,y+h,r[2],r[3],nil,toggle(view,cv,on,function()mod:set(r[1],not on,true)end,not open),nil,not open)
 end
 return h,NAME.havoc
end
-- Talents & Blessings: what each match records of your own talents and blessings; Customise picks the parts and the classes
local function talents_blessings(view,cv,popup_cv,y)
 local get=function(k)return mod:get(k)end;local track=Attribution.track(get)
 local list,shown={},nil;for _,t in ipairs(Attribution.TRACKS)do list[#list+1]={value=t[1],label=t[2],current=track};if t[1]==track then shown=t[2]end end
 local h=45+row(view,cv,y+45,"Track","What each match records of your own talents and blessings, shown on the mission page's Build tab. Experimental.",nil,function(ry)
  P.select(view,cv,popup_cv,"set_attribution_track",RX-280,ry+14,280,shown,list,function(v)
   if v=="custom"and track~="custom"then view.io_attribution_collapsed=false end
   mod:set(Attribution.TRACK,v,true)
  end)end)
 if track~="custom"then return h end
 local collapsed=view.io_attribution_collapsed
 h=h+row(view,cv,y+h,"Custom Options",nil,nil,
  button(view,cv,160,collapsed and "Expand"or "Collapse",function()view.io_attribution_collapsed=not collapsed end))
 if collapsed then return h end
 for _,p in ipairs(Attribution.PARTS)do local key=Attribution.part_key(p[1]);local on=mod:get(key)~=false
  h=h+row(view,cv,y+h,p[2],nil,nil,toggle(view,cv,on,function()mod:set(key,not on,true)end),24)end
 cv:text("Record When Playing",X+36,y+h+4,600,26,16,C.gold);h=h+32
 for _,c in ipairs(Attribution.CLASSES)do local key=Attribution.class_key(c);local on=mod:get(key)~=false
  h=h+row(view,cv,y+h,Overview.class_names[c]or c,nil,nil,toggle(view,cv,on,function()mod:set(key,not on,true)end),24)end
 return h
end
local function recording(view,cv,popup_cv,y)
 local blo=mod:get("capture_blo")~=false
 local h=45+row(view,cv,y+45,"Burst Limiter Override","Counts the Ogryn's Burst Limiter Override procs for its records.",nil,toggle(view,cv,blo,function()mod:set("capture_blo",not blo,true)end))
 local proximity=Proximity.enabled(mod)
 h=h+row(view,cv,y+h,"Squad Proximity","Record coherency and average distance from teammates for the match overview.",nil,
  toggle(view,cv,proximity,function()mod:set(Proximity.KEY,not proximity,true)end))
 -- Talents & Blessings' rows follow, drawn as its own card drew them
 return h+talents_blessings(view,cv,popup_cv,y+h-45)-45
end
-- a size in whole MB from 1 MB up, else in whole KB
local function size(bytes)local mb=bytes/1048576;if mb>=1 then return string.format("%d MB",math.floor(mb+.5))end;return string.format("%d KB",math.floor(bytes/1024+.5))end
-- Help: a report made on one button after its note is typed, kept in the Reports folder, and sent on another only once its popup is confirmed;
-- both greyed while one is made or sent
local function help(view,cv,popup_cv,y)
 if mod.io_report and mod.io_report.check then mod.io_report.check()end
 local R=mod.io_report;local st=R and R.status()or {stage="idle"};local busy=not R or R.busy();local rep=st.report
 -- drawn again while a report is made or sent, and each second while one is kept, so one deleted from its folder shows as gone
 if R and R.busy()then view.redraw_at=(view.now or 0)+.25 elseif rep and not view.redraw_at then view.redraw_at=(view.now or 0)+1 end
 local dots=string.rep(".",1+math.floor((view.now or 0)*2)%3)
 -- a button that holds I/O's cog, turning, while its report is made or sent, as Import From Other Mods does while it reads
 local function cog(by)view.redraw_at=(view.now or 0)+.05;mod.io_cog_rects=mod.io_cog_rects or mod:io_dofile(base.."io_intro").RECTS
  P.button(view,cv,RX-160,by,160,34,"",nil,{dis=true});cv:cog(mod.io_cog_rects,RX-80,by+17,26,((view.now or 0)*120)%360,C.gold)end
 -- the tutorial first, then the Discord, then the report; Reset Tutorial plays the first-open intro and the End Screen tip again, as /io_intro does
 local h=45+row(view,cv,y+45,"Reset Tutorial",view.io_tutorial_reset and "The intro plays the next time I/O opens, and its tip shows on the next End Screen."or "Plays the first-open intro and the End Screen tip again.",nil,
  button(view,cv,160,"Reset Tutorial",not view.io_tutorial_reset and function()mod:set("intro_seen",nil);mod:set("intro_tour_seen",nil);mod:set("endscreen_debrief_tip_seen",nil);mod.io_intro_broken=nil;view.io_tutorial_reset=true end or nil,{dis=view.io_tutorial_reset==true}))
 h=h+row(view,cv,y+h,"Discord","Ask for help, report a problem or follow I/O's news on its Discord.",nil,
  button(view,cv,160,"Open Discord",R and R.discord and function()R.discord()end or nil,{dis=not (R and R.discord)}))
 h=h+row(view,cv,y+h,"Make Report",{st.stage=="make"and "Making the report"..dots or "If something looks wrong, make a report and send it.",
  "A report holds your last five matches and game logs. Plus an optional note.","Players' names and account ids are taken out and not sent to the cloud."},nil,
  st.stage=="make"and function(ry,rh)cog(ry+math.floor((rh-34)/2))end or button(view,cv,160,"Make Report",not busy and function()
   if mod.io_report_glow then mod.io_report_glow["Make Report"]=nil end
   -- with saving off the report already says what went wrong, so no note is asked for
   if mod.io_storage and mod.io_storage.unavailable then local ok,why=R.make();if not ok and mod.io_notify then mod.io_notify(why)end;return end
   view.io_modal=Note.new(view,{make=function(note)local ok,why=R.make(note);if not ok and mod.io_notify then mod.io_notify(why)end end})end or nil,{dis=busy}))
 local first=st.stage=="send"and "Sending the report"..dots or rep and rep.name..", "..size(rep.size).."."or "No report made yet."
 local second=st.said or "Send report file to cloud and receive a code you can quote if you would like to chase the issue."
 -- wrapped short of both buttons
 local lines={};for _,s in ipairs({first,second})do for _,l in ipairs(P.wrap(view,s,14,math.min(1000,RX-370-(X+36)),F.medium))do lines[#lines+1]=l end end
 local can=rep and not busy and not st.sent
 h=h+row(view,cv,y+h,"Send Report",lines,nil,function(ry,rh)local by=ry+math.floor((rh-34)/2)
  if st.stage=="send"then cog(by)
  else
  P.button(view,cv,RX-160,by,160,34,"Send Report",can and function()
   if not (Managers.event and Managers.event.trigger)then return end
   Managers.event:trigger("event_show_ui_popup",{title_text_unlocalized="Send Report",
    description_text_unlocalized="Send this report to the I/O report server?\nIt holds "..R.describe(rep)..".\nIts size is "..size(rep.size)..".",
    options={{text="Send",no_localization=true,close_on_pressed=true,callback=function()if mod.io_current()then if mod.io_report_glow then mod.io_report_glow["Send Report"]=nil end;R.send()end end},{text="Cancel",no_localization=true,close_on_pressed=true,hotkey="back"}}})
  end or nil,{dis=not can})
  end
  if R and R.folder and R.folder()then P.button(view,cv,RX-330,by,160,34,"Open Folder",not busy and function()R.open()end or nil,{dis=busy})end end)
 return h,"Help"
end
local TITLE="Import From Other Mods"
-- each mod's count, richest first, and the name of the one mod when only one gave any
local SOURCES={{"power_di","Power DI"},{"scores","Scores"},{"dopamine","DOPAMINE"}}
local function sources(counts)local t,one={},nil;for _,s in ipairs(SOURCES)do local n=counts and counts[s[1]]or 0;if n>0 then t[#t+1]=n.." "..s[2];one=s[2]end end;return t,#t==1 and one or nil end
-- Import From Other Mods: its button reads Power DI's list of missions and the other mods' saves, then I/O's own popup asks; while it runs the row shows how far it has got
local function powerdi_row(view,cv,y)
 local st=mod.io_powerdi_status and mod.io_powerdi_status()
 local desc={"Import & convert completed missions from Power DI, Scores and DOPAMINE into I/O.","Their files are left unchanged. Your current matches will not be overwritten."}
 local start=function()local ok,why=mod.io_powerdi_request();if not ok and mod.io_notify then mod.io_notify(why)end end
 if st and (st.stage=="run"or st.stage=="save")then view.redraw_at=(view.now or 0)+.25
  local done,n=st.stage=="save"and not st.part and st.n or st.i,math.max(1,st.n)
  -- Abort until a save begins, the final one or a batch saved on the way; while one runs it shows greyed out, as the save must not be cut
  local abort=not st.held and function()if mod.io_powerdi_abort then mod.io_powerdi_abort()end end or nil
  return row(view,cv,y,TITLE,{"You will notice some stutter until it finishes.",""},nil,function(ry,rh)
   -- the bar runs along the row's foot from under the title and stops short of Abort, the count sitting on its right end
   local bx,by=X+36,ry+rh-10;local bw=RX-126-bx
   cv:rect(bx,by,bw,6,C.fill);cv:rect(bx,by,math.floor(bw*math.min(1,done/n)+.5),6,C.gold,true)
   cv:text(done.." of "..st.n,bx+bw-200,by-22,200,20,13,C.label,"right",F.medium)
   -- the button centred at the row's right, past the bar's end
   P.button(view,cv,RX-110,ry+math.floor((rh-34)/2),110,34,st.held and "Saving"or "Abort",abort,{dis=st.held})end)
 end
 -- reading the saves can take a while before the popup, so the row says so, its dots counting up
 if st and st.stage=="index"then desc={"Reading saves from other mods"..string.rep(".",1+math.floor((view.now or 0)*2)%3),""}end
 -- while the list is read the button holds I/O's cog, turning
 if st and st.stage=="index"then view.redraw_at=(view.now or 0)+.05
  -- kept on mod, as io_dofile runs a file again on every call
  mod.io_cog_rects=mod.io_cog_rects or mod:io_dofile(base.."io_intro").RECTS;local rects=mod.io_cog_rects
  return row(view,cv,y,TITLE,desc,nil,function(ry,rh)local by=ry+math.floor((rh-34)/2)
   P.button(view,cv,RX-160,by,160,34,"",nil,{dis=true});cv:cog(rects,RX-80,by+17,26,((view.now or 0)*120)%360,C.gold)end)
 end
 if st and st.stage~="done"and st.stage~="said"then view.redraw_at=(view.now or 0)+.25;return row(view,cv,y,TITLE,desc,nil,button(view,cv,160,"Import…",nil,{dis=true}))end
 -- the result in two lines, what came in and from which mods and what to do next, so the row keeps the height it has in every stage
 if st and st.stage=="done"then
  local t,one=sources(st.counts);local total=Backup.matches(st.imported).." imported"
  local limit=math.min(1000,RX-200-(X+36));local function fits(s)return #P.wrap(view,s,14,limit,F.medium)<=1 end
  local said=#t>1 and total..": "..table.concat(t,", ").."."or one and total.." from "..one.."."or total.."."
  if not fits(said)then said=total.."."end;local a={said}
  -- saves left out for too little saved, then the sizes, each only where it still fits the line
  if (st.thin or 0)>0 and mod.io_powerdi_said then local s=mod.io_powerdi_said.thin(st.thin);if fits(table.concat(a," ").." "..s)then a[#a+1]=s end end
  if st.pdi_bytes and st.io_bytes then local s=size(st.pdi_bytes).." of saves converted into I/O's format at "..size(st.io_bytes).."."
   if fits(table.concat(a," ").." "..s)then a[#a+1]=s end end
  -- missions whose files would not fit in the memory left were left out
  if (st.toobig or 0)>0 and mod.io_powerdi_said then a[#a+1]=mod.io_powerdi_said.toobig(st.toobig)end
  local list=mod.io_backups and mod.io_backups()or {};local latest=list[#list]
  local z={};if latest and latest.powerdi and latest.powerdi[1]then z[#z+1]="Restore Latest Backup takes them back out."end;z[#z+1]="Importing again adds only missions that are new."
  desc={table.concat(a," "),table.concat(z," ")}
 end
 -- nothing to import: the row says what the popup says, until it is dismissed
 if st and st.stage=="said"and type(st.lines)=="table"then desc={st.lines[1]or "",st.lines[2]or ""}end
 local resume=mod.io_powerdi_resumable and mod.io_powerdi_resumable()
 return row(view,cv,y,TITLE,desc,nil,button(view,cv,160,resume and "Resume…"or "Import…",start))
end
-- the popup's four lines, counted from Power DI's list and the other mods' saves, each mod's count when more than one has any
-- resume: an import cut short is picked up, so its missions go into the backup it made rather than a new one
local function powerdi_lines(n,m,resume,counts)
 local t,one=sources(counts);one=one or "Power DI"
 return {#t>1 and n.." completed missions found: "..table.concat(t,", ").."."or n==1 and "1 completed "..one.." mission found."or n.." completed "..one.." missions found.",m==1 and "1 incomplete mission cannot be imported."or m.." incomplete missions cannot be imported.",resume and "They are added to the backup the stopped import made."or "A backup will be made first.","If encountering any issues, use Restore Latest Backup."}
end
local function powerdi_popup(view)
 local st=mod.io_powerdi_status and mod.io_powerdi_status()
 if not st or view.io_modal then return end
 -- nothing to import: the same popup, with what it found and one button
 if st.stage=="said"then local dismiss=function()if mod.io_powerdi_dismiss then mod.io_powerdi_dismiss()end end
  -- the memory popup offers Try Anyway, which starts the import regardless, and Abort; the others a single OK
  local buttons={{"OK",dismiss}}
  if st.said=="memory"then buttons={{"Try Anyway",function()dismiss();local ok,why=mod.io_powerdi_request(true);if not ok and mod.io_notify then mod.io_notify(why)end end},{"Abort",dismiss}}end
  view.io_modal=Popup.new(view,{title=TITLE,lines=st.lines,buttons=buttons,cancel=dismiss});return
 end
 if st.stage~="confirm"then return end
 view.io_modal=Popup.new(view,{title=TITLE,lines=powerdi_lines(st.n,st.m,st.resume,st.counts),
  buttons={{"Import",function()if mod.io_current()then mod.io_powerdi_confirm()end end},{"Cancel",function()mod.io_powerdi_cancel()end}},
  cancel=function()if mod.io_powerdi_cancel then mod.io_powerdi_cancel()end end})
end
-- which: "import" for the Import card under Your Data, its rows the imports
local function your_data(view,cv,y,which)
 -- while an import from other mods runs, Reset, Restore and Delete Backups are greyed out with a line saying why
 local busy=mod.io_powerdi_busy and mod.io_powerdi_busy()or nil
 -- while it runs, the row's help is replaced by the line saying why
 -- padded to as many lines as its help takes, so no row changes height while the import runs
 local function held(text)if not busy then return text end;view.redraw_at=math.min(view.redraw_at or math.huge,(view.now or 0)+.5)
  local n=type(text)=="table"and #text or #P.wrap(view,text,14,math.min(1000,RX-200-(X+36)),F.medium)
  local l={"Unavailable while an import from other mods runs."};for i=2,n do l[i]=""end;return l end
 local h=45;local say=function(ok,reason)mod.io_notify(ok and (reason or "Statistics rebuilt.")or tostring(reason))end
 local reconstruct=function(import)return function()
  if import and mod.io_start_history_import then
   local ok,reason=mod.io_start_history_import()
   if ok then mod.io_notify("Importing match history.")else say(ok,reason)end
  elseif mod.io_reconstruct_history then say(mod.io_reconstruct_history(import))end
 end end
 if which=="import"then
 h=h+row(view,cv,y+h,"Import I/O Match History",held("Copy I/O match files into AppData\\Roaming\\Fatshark\\Darktide\\InformationOverload\\Import."),nil,button(view,cv,160,"Import…",not busy and function()
  popup("Import I/O Match History","Add the matches from the Import folder that are not already on this PC, and rebuild statistics?\nA backup is made first, which Restore Latest Backup uses to take them back out.","Import",reconstruct(true))end or nil,{dis=busy}))
 if mod.io_powerdi_request then h=h+powerdi_row(view,cv,y+h)end
 h=h+imported_row(view,cv,y+h)
  return h
 end
 local st=mod.io_storage
 if st and st.unavailable then h=h+row(view,cv,y+h,"Saving Is Off",{"Saved data could not be opened, so nothing will be saved until this is fixed.","Your files were left as they are.",tostring(st.error or ""):sub(1,120),hi=1})end
 -- Split Patch Records, after a No to a newer patch: the new patch's matches move to it with records of its own
 local new_patch,day,old_patch;if mod.io_patch_split_offer then new_patch,day,old_patch=mod.io_patch_split_offer()end
 if new_patch then local nd,od=Patch.display(new_patch),Patch.display(old_patch);if nd==od then nd,od=new_patch,old_patch end
  local said=day and "Matches from "..day.." on, when Patch "..nd.." came out, move to Patch "..nd.." with their own records, as if you had picked Yes on the day.\nMatches before it stay on Patch "..od.."."
   or "Matches from now on go to Patch "..nd.." with their own records.\nMatches so far stay on Patch "..od.."."
  h=h+row(view,cv,y+h,"Split Patch Records",held("Give the new patch its own records."),nil,button(view,cv,160,"Split",not busy and function()
   popup("Split Patch Records",said,"Split",function()local ok,n=mod.io_split_patch();mod.io_notify(ok and Backup.matches(n).." moved to Patch "..nd.."."or tostring(n))end)end or nil,{dis=busy}))
 end
 if mod.io_request_reset then
  h=h+row(view,cv,y+h,"Reset Statistics",held("Moves all saved statistics into a backup. Settings are kept."),nil,button(view,cv,160,"Reset…",not busy and mod.io_request_reset or nil,{dis=busy}))
 end
 local backups=mod.io_backups and mod.io_backups()or {}
 -- Restore Latest Backup and Delete Backups are always there, greyed out until there is a backup
 if not backups[1]and mod.io_request_restore then
  h=h+row(view,cv,y+h,"Restore Latest Backup",held("There is no backup to restore."),nil,button(view,cv,160,"Restore…",nil,{dis=true}))
  h=h+row(view,cv,y+h,"Restore All Backups",held("There are no backups to restore."),nil,button(view,cv,160,"Restore All…",nil,{dis=true}))
  h=h+row(view,cv,y+h,"Delete Backups",held("There are no backups to delete."),nil,button(view,cv,160,"Delete…",nil,{dis=true}))
 end
 if backups[1]and mod.io_request_restore then
  local effect=function(all)return mod.io_restore_effect and mod.io_restore_effect(backups,all)or "Matches played since are kept."end
  -- a Power DI import's backup says only how many matches it takes out, and how many played since stay
  local latest=backups[#backups];local say="Brings back "..Backup.describe(backups,false)..". "..effect(false)
  if type(latest.powerdi)=="table"and latest.powerdi[1]then local since=mod.io_played_since and mod.io_played_since(latest)or 0
   local gone=mod.io_powerdi_held and mod.io_powerdi_held(latest)or #latest.powerdi
   say="Will remove "..Backup.matches(gone).."."..(since>0 and " "..Backup.matches(since).." played since "..(since==1 and "is"or "are").." kept."or "")end
  h=h+row(view,cv,y+h,"Restore Latest Backup",held(say),nil,button(view,cv,160,"Restore…",not busy and function()mod.io_request_restore(false)end or nil,{dis=busy}))
  -- always there once there is a backup, so a second backup made mid-import adds no row
  if not backups[2]then h=h+row(view,cv,y+h,"Restore All Backups",held("There is only one backup, which Restore Latest Backup brings back."),nil,button(view,cv,160,"Restore All…",nil,{dis=true}))end
  if backups[2]then h=h+row(view,cv,y+h,"Restore All Backups",held("Brings back "..Backup.describe(backups,true)..". "..effect(true)),nil,button(view,cv,160,"Restore All…",not busy and function()mod.io_request_restore(true)end or nil,{dis=busy}))end
  h=h+row(view,cv,y+h,"Delete Backups",held("Deletes "..(backups[2]and "all "..#backups.." backups"or "the backup").." for good. Your current statistics are kept."),nil,button(view,cv,160,"Delete…",not busy and mod.io_request_delete_backups or nil,{danger=true,dis=busy}))
 end
 h=h+row(view,cv,y+h,"Rebuild Statistics",held("Recount every record and streak from your saved Match History."),nil,button(view,cv,160,"Rebuild",not busy and function()
  popup("Rebuild Statistics","Rebuild statistics from your saved Match History?\nYour matches are not changed.","Rebuild",reconstruct(false))end or nil,{dis=busy}))
 return h
end
return function(view,cv,popup_cv)
 local tracker=view:_tracker();local part=view.part or "screens"
 if view.io_set_part~=part then view.io_set_part=part;view.io_dropped=nil;view.scroll=view.scroll or {};view.scroll.settings=0 end
 if part=="screens"then return Screens.draw(view,cv)end
 view.io_lit_at=nil
 view:_sheet(cv,D.top)
 local noop=function()end;local ghost=setmetatable({_jump=noop,_hit=noop,_ctl=noop},{__index=view})
 local function card(fn,y,...)local h,title=fn(ghost,D.canvas(),D.canvas(),y,...);view:_card(cv,X,y,W,h,title);cv.z=5;fn(view,cv,popup_cv,y,...);return h end
 local y=D.top
 local tab=part=="display"and display or part=="counting"and counting or part=="scoreboard"and scoreboard or part=="tracker"and tracker_tab or part=="endscreen"and endscreen or part=="havoc"and havoc_board or NAME[part]and screen_tab(part)
 if tab then card(tab,y)
 elseif part=="tracked"then card(tracked_players,y,tracker)
 elseif part=="help"then card(help,y)
 else
  local rh=recording(ghost,D.canvas(),D.canvas(),y);view:_card(cv,X,y,W,rh,"Recording");cv.z=5;recording(view,cv,popup_cv,y);y=y+rh+10
  local h=your_data(ghost,D.canvas(),y);view:_card(cv,X,y,W,h,"Your Data");cv.z=5;your_data(view,cv,y);y=y+h+10
  local ih=your_data(ghost,D.canvas(),y,"import");view:_card(cv,X,y,W,ih,"Import");cv.z=5;your_data(view,cv,y,"import")
  powerdi_popup(view)
 end
 view:_sheet_end(cv)
 -- the sheet brings the rows the intro names into view, once each step
 local intro,at=view.intro,view.io_lit_at
 if intro and intro.hi and at and intro.hi_shown~=intro.hi then intro.hi_shown=intro.hi
  local sc=view.scroll or {};local top=sc.settings or 0;local y0,y1=D.top-2,D.bottom
  local want=at[1]+at[2]-top>y1-8 and at[1]+at[2]-y1+24 or at[1]-top<y0 and at[1]-y0-24 or nil
  if want then sc.settings=math.max(0,math.min(view.scroll_max or 0,want));view.scroll=sc;view.io_dirty=true end
 end
end
