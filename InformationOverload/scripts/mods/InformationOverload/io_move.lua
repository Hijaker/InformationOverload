-- Information Overload: the Move screen. The panel steps aside for one screen of the game at a time, picked by the tabs along the top: In
-- Mission, Holding Tab and Esc Menu, each with the boxes that show there (S.move_screens), listed down one side. The box picked draws as it
-- shows and the rest are named outlines; each can be dragged, snapping to the screen and the other boxes. A click on one picks it and opens its
-- menu, which sets its scale, width and height by slider or typed figure and its place by a typed X and Y.
-- Behind them, with the Game HUD button beside the tabs on, the game's own squad panels, weapons and kill feed are outlined where they show
-- (game_hud.lua), to place the boxes beside them.
-- Figures are in UI units, the game's 1920 by 1080 on a 16:9 screen, the box's top left corner its place.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local D=mod:io_dofile(base.."io_view_definitions")
local S=mod:io_dofile(base.."scoreboard")
local Screens=mod:io_dofile(base.."io_page_screens")
local C,F=D.c,D.font
local W=mod:io_dofile(base.."scoreboard_draw")(S,D)
local GameHud=mod:io_dofile(base.."game_hud")
local Times=mod:io_dofile(base.."mission_times")
local M={}
-- What the squad and Tracker Panels show on Move outside a mission: made-up figures, so each box shows how it looks in game, as the overlays' do.
local SAMPLE_ROWS={{"Your Operative","Psyker","psyker",412880,12,4,"you"},{"Operative Two","Veteran","veteran",331040,9,5},{"Operative Three","Ogryn","ogryn",268120,6,2},{"Operative Four","Zealot","zealot",196410,4,3}}
local function sample_squad()
 local rows,total={},0;for _,e in ipairs(SAMPLE_ROWS)do total=total+e[4]end
 for i,e in ipairs(SAMPLE_ROWS)do
  local kills=320-i*40
  rows[i]={id="sample"..i,you=e[7]=="you",left=false,name=e[1],class=e[2],arch=e[3],damage=e[4],share=e[4]/total,kills=kills,elites=e[5]*3,specials=e[6]*4,downs=i==3 and 1 or 0,deaths=0,
   boss=math.floor(e[4]*.18),weak=600-i*90,crit=420-i*60,lesser=kills-e[5]*3-e[6]*4,monst=i==1 and 1 or 0,melee=kills-90+i*10,ranged=60-i*8,
   revives=4-i+1,saves=i%3,coherency=1500-i*120,coherency_share=.92-i*.07,tracked=1700,blocked=80-i*9,dodged=40-i*5,blitzes=12-i,abilities=9-i,falls={},lifted={}}
 end
 return S.finish_rows(rows)
end
local SAMPLE={squad=sample_squad(),tm={title="Chasm Logistratum · Damnation",mission="Chasm Logistratum",difficulty="Damnation",kills=642,
 cats={{"Melee Horde",401},{"Ranged Horde",118},{"Elite",74},{"Special",46},{"Boss",3}},streak=37,streak_best=112,health_streak=58,health_streak_best=164,downs=1,deaths=0,
 best_clear=1690,kills_best=701,full=true,final=false,won=false},seconds=1234}
-- a pen onto a Move canvas, in screen units; its measures are kept on it between frames, as the HUD's pen keeps its own
local function canvas_pen(view)
 local pen=view.io_move_pen
 if not pen then pen={k=1}
  function pen:rect(x,y,w,h,c,layer)local cv=self.cv;local z=cv.z;cv.z=self.z+(layer or 0)*.05;cv:rect(x-self.ox,y-self.oy,w,h,c);cv.z=z end
  function pen:text(s,x,y,w,h,size,c,align,font)self.cv:text(tostring(s),x-self.ox,y-self.oy,w,h,size,c,align,font)end
  function pen:width(s,size,font)return self.view:_w(s,size,font)end
  view.io_move_pen=pen end
 pen.view=view;return pen
end
local function pressed(input,name)local ok,v=pcall(input.get,input,name);return ok and v==true end
local function down(input,name)local ok,v=pcall(input.get,input,name);return ok and (v==true or type(v)=="number"and v>0)end
local function get(k)return mod:get(k)end
local function set(k,v,tell)mod:set(k,v,tell)end
local function round(v)return math.floor(v+.5)end
-- the menu's size, and its rows' tops under its title
local PW,PH=440,318
local ROWS={scale=58,wide=102,tall=146,place=196}
local FIELDS={scale="Scale",wide="Width",tall="Height",x="X",y="Y"}
-- px as a width or height share of a box's own px_1 at scale f, kept to a hundredth of a percent
local function share(px,px_1,f)local v=100*px/(px_1*f);return math.floor(math.max(S.STRETCH.min,math.min(S.STRETCH.max,v))*100+.5)/100 end
-- What keeps box b the size it shows once its size or place is set by hand, nil for nothing: the scale it fits itself to where none is
-- picked, and the width a Squad Table stretched across to Penances runs to.
local function pins(kind,b)
 if S.scale_pick(kind,get)~=nil then return nil end
 local p=math.max(S.SCALE.min,math.min(S.SCALE.max,round(b.f*100)))
 local keys={[S.SIZE_KEYS[kind]]=p};if b.wide then keys["scoreboard_"..kind.."_wide"]=share(b.wide,b.nw,p/100)end
 return keys
end
-- only an unmoved squad fitted under the Tab overlay changes size when it is moved
local function place_pins(kind,b)if kind=="squad"and b.f<1 then return pins(kind,b)end end
local function set_all(keys)for k,v in pairs(keys or {})do mod:set(k,v)end end
local function set_place(kind,x,y,sw,sh,b,keys)
 set_all(keys or place_pins(kind,b))
 local k=S.KEYS[kind];local fx,fy=S.fraction(x,y,sw,sh,b.w,b.h);mod:set(k[1],fx);mod:set(k[2],fy,true)
end
-- a box back to where and as big as it starts
local function reset_box(kind)if not kind then return end;S.reset_place(kind,set);S.reset_size(kind,set)end
-- a width or height picked for a box whose scale fits itself pins that scale first, and works out from it, so the size typed is the size it keeps
local function set_stretch(kind,axis,px,b)
 local px_1=axis=="wide"and b.nw or b.nh;if px_1<=0 or b.f<=0 then return end
 set_all(pins(kind,b));local fp=S.scale_pick(kind,get)/100
 mod:set("scoreboard_"..kind.."_"..axis,share(px,px_1,fp),true)
end
-- What one field's figure does once set: the scale as a whole percent, the width and height in UI units, and the place's X and Y.
local function apply(view,field,v)
 local m=view.io_menu;if not m or not v then return end
 if field=="scale"then
  -- a squad stretched across to Penances keeps the width it shows, scaled from there
  if S.scale_pick(m.kind,get)==nil and m.b.wide then mod:set("scoreboard_"..m.kind.."_wide",share(m.b.wide,m.b.nw,m.b.f))end
  mod:set(S.SIZE_KEYS[m.kind],math.max(S.SCALE.min,math.min(S.SCALE.max,round(v))),true)
 elseif field=="wide"or field=="tall"then set_stretch(m.kind,field,math.min(v,field=="wide"and m.sw or m.sh),m.b)
 elseif field=="x"then set_place(m.kind,v,m.b.y,m.sw,m.sh,m.b)
 elseif field=="y"then set_place(m.kind,m.b.x,v,m.sw,m.sh,m.b)end
end
M.apply=apply
-- a typed figure is kept as it is typed, and set when Enter is pressed or anything else is clicked; Esc lets it go
local function commit(view)local t=view.io_type;view.io_type=nil;if t and t.text~=""then apply(view,t.field,tonumber(t.text))end end
M.commit=commit
-- the keys typed this frame on the figure being typed: digits up to five, Backspace, Enter to set it; the first key after the click replaces the figure
function M.type(t,keys)
 local enter=false
 for _,k in ipairs(keys or {})do
  if k==8 or k=="\b"then if t.fresh then t.text=""else t.text=t.text:sub(1,-2)end;t.fresh=nil
  elseif k==13 or k=="\r"or k=="\n"then enter=true
  elseif type(k)=="string"and k:match("^%d$")then if t.fresh then t.text=""end;t.fresh=nil;if #t.text<5 then t.text=t.text..k end end
 end
 return enter
end
local function keystrokes()if not Keyboard then return {}end;local ok,keys=pcall(Keyboard.keystrokes);return ok and type(keys)=="table"and keys or {}end
local function key_hit(name)if not Keyboard then return false end;local ok,v=pcall(function()local i=Keyboard.button_index(name);return i~=nil and Keyboard.pressed(i)==true end);return ok and v end
local function key_down(name)if not Keyboard then return false end;local ok,v=pcall(function()local i=Keyboard.button_index(name);return i~=nil and Keyboard.button(i)>.5 end);return ok and v end
local function shift()return key_down("left shift")or key_down("right shift")end
-- shift or ctrl held drags without snapping
local function free()return shift()or key_down("left ctrl")or key_down("right ctrl")end
function M.leave(view)view.io_move=nil;view.io_drag=nil;view.io_sel=nil;view.io_type=nil;view.io_mslide=nil;view.io_menu=nil;view.io_game=nil;view.io_mtab=nil;view.io_reset_ask=nil end
-- the tabs, the list of boxes and the bar, in UI units
local TAB_W,TAB_H,TAB_Y=200,40,16
local LIST_W,ROW_H,LIST_Y=280,40,80
local BAR_W,BAR_H=720,96
local SNAP=10
-- a press that moves less than this is a click, and leaves the box where it is
local DRAG_MIN=3
local function overlap(a,b)return a and b and a.x<b.x+b.w and b.x<a.x+a.w and a.y<b.y+b.h and b.y<a.y+a.h end
-- an edge or the centre of a box within SNAP of a line lands on it; returns where it lands and the line, nil for none
local function snap_axis(v,size,lines)
 local best,at,line
 for _,t in ipairs(lines)do for _,off in ipairs({0,size/2,size})do local gap=math.abs(v+off-t);if gap<=SNAP and (not best or gap<best)then best,at,line=gap,t-off,t end end end
 return at or v,line
end
-- a dragged box snaps to the screen's edges and centre lines and to the edges and centres of the other boxes on its screen
function M.snap(x,y,w,h,sw,sh,others)
 local xs,ys={0,sw/2,sw},{0,sh/2,sh}
 for _,b in ipairs(others or {})do xs[#xs+1]=b.x;xs[#xs+1]=b.x+b.w/2;xs[#xs+1]=b.x+b.w;ys[#ys+1]=b.y;ys[#ys+1]=b.y+b.h/2;ys[#ys+1]=b.y+b.h end
 local nx,gx=snap_axis(x,w,xs);local ny,gy=snap_axis(y,h,ys)
 -- a snap that would put it off the screen is let go
 if nx<-1e-6 or nx>sw-w+1e-6 then nx,gx=x,nil end;if ny<-1e-6 or ny>sh-h+1e-6 then ny,gy=y,nil end
 return nx,ny,gx,gy
end
-- the menu beside the picked box: to its right where there is room, else to its left, else over or under it, kept on the screen and off the
-- tabs, the bar and the list (avoid)
local function menu_at(b,sw,sh,avoid)
 local x=b.x+b.w+16;if x+PW>sw-8 then x=b.x-16-PW end
 local y=math.max(8,math.min(sh-PH-8,b.y))
 if x<8 then x=math.max(8,math.min(sw-PW-8,b.x));y=b.y+b.h+16;if y+PH>sh-8 then y=b.y-16-PH end;y=math.max(8,math.min(sh-PH-8,y))end
 for _=1,2 do for _,r in ipairs(avoid)do if overlap({x=x,y=y,w=PW,h=PH},r)then
  if r.y+r.h/2<sh/2 then y=r.y+r.h+8 else y=r.y-PH-8 end;y=math.max(8,math.min(sh-PH-8,y))end end end
 return x,y
end
local function field(view,cv,name,x,y,w,shown,unit)
 local t=view.io_type;local on=t and t.field==name
 local text=on and t.text or shown
 view:_ctl(cv,"base",x,y,w,30,function()commit(view);view.io_type={field=name,text=tostring(shown),fresh=true};return true end,{sel=on})
 cv:text(text..(on and "|"or "")..(unit or ""),x+6,y,w-12,30,15,on and C.gold_hi or C.value,"right",F.medium)
end
local function slider(view,cv,name,x,y,w,v,min,max)
 local k=max>min and math.max(0,math.min(1,(v-min)/(max-min)))or 0;local kx=x+math.floor(k*(w-14)+.5)
 local held=view.io_mslide and view.io_mslide.field==name
 cv.z=4;cv:rect(x,y+14,w,2,C.frame);cv:rect(x,y+14,kx-x+7,2,C.gold)
 cv.z=5;cv:rect(kx,y+8,14,14,held and C.gold_hi or C.gold)
 view:_hit("base",x-8,y,w+16,30,function()commit(view);view.io_mslide={field=name,x=x,w=w,min=min,max=max,v=v,fresh=true};return true end,nil,nil,nil,"io_mslide|"..name)
end
local function button(view,cv,x,y,w,text,fn,opt)local k=view:_ctl(cv,"base",x,y,w,32,fn,opt);cv:text(text,x,y,w,32,15,C.value,"center",nil,k)end
local function draw_menu(view,cv,m,ox,oy)
 local x,y=m.x-ox,m.y-oy;local b=m.b
 cv.z=1;cv:rect(x,y,PW,PH,C.pop);cv.z=2;cv:edges(x,y,PW,PH,1,C.gold);cv:corners(x-1,y-1,PW+2,PH+2,C.gold)
 -- the menu takes every click on it, so none falls through to a box under it
 view:_hit("base",x,y,PW,PH,function()return true end)
 cv:text(S.MOVE_NAMES[m.kind],x+18,y+10,PW-36,30,20,C.gold,"left",F.title)
 cv:text("Drag it, or set it here.",x+18,y+34,PW-36,20,13,C.muted,"left",F.medium)
 local lx,sx,sw_,fx_,fw=x+18,x+100,190,x+306,100
 local nw,nh=b.nw*b.f,b.nh*b.f
 -- no wider or taller than the screen
 local rows={{"scale",round(b.f*100),S.SCALE.min,S.SCALE.max,"%"},{"wide",round(b.w),round(nw*S.STRETCH.min/100),math.min(round(nw*S.STRETCH.max/100),math.floor(m.sw))},
  {"tall",round(b.h),round(nh*S.STRETCH.min/100),math.min(round(nh*S.STRETCH.max/100),math.floor(m.sh))}}
 for _,r in ipairs(rows)do local ry=y+ROWS[r[1]]
  cv:text(FIELDS[r[1]],lx,ry,80,30,15,C.label,"left",F.medium)
  slider(view,cv,r[1],sx,ry,sw_,r[2],r[3],r[4]);field(view,cv,r[1],fx_,ry,fw,r[2],r[5])
 end
 local py=y+ROWS.place;cv:rect(x+18,py-10,PW-36,1,C.line)
 cv:text("X",lx,py,30,30,15,C.label,"left",F.medium);field(view,cv,"x",lx+26,py,110,round(b.x))
 cv:text("Y",lx+170,py,30,30,15,C.label,"left",F.medium);field(view,cv,"y",lx+196,py,110,round(b.y))
 cv:text(m.sw==1920 and m.sh==1080 and "In pixels at 1920 × 1080, from the top left."or string.format("In UI units, %d × %d on this screen, from the top left.",round(m.sw),round(m.sh)),lx,py+34,PW-36,20,13,C.muted,"left",F.medium)
 local by=y+PH-48
 button(view,cv,x+18,by,126,"Reset Size",function()commit(view);S.reset_size(m.kind,set)end)
 button(view,cv,x+157,by,126,"Reset Place",function()commit(view);S.reset_place(m.kind,set)end)
 button(view,cv,x+296,by,126,"Close",function()commit(view);view.io_sel=false end)
end
-- the boxes are read as the HUD reads them, a drag's place standing in for the saved one once it moves, so each lands where it would draw
function M.render(view)
 view:_drop(view.rows);view:_drop(view.leaving)
 view.hits={};view.sheet=nil;view.sheet_span=nil;view.io_bar=nil;view.rail_span=nil;view.rows={};view.leaving=nil
 local sw,sh,ox,oy=view:_screen();view.io_screen={sw,sh,ox,oy}
 local o=S.options(get);local layout=o.layout=="off"and "cards"or o.layout;local label="Squad Cards"
 for _,l in ipairs(S.LAYOUTS)do if l[1]==layout then label=l[2]end end
 -- the HUD's module, nil where it failed to load
 local sb=mod.io_scoreboard;local live=sb and sb.live();local n=live and #live.squad>0 and #live.squad or 4
 local key=get("dashboard_key");local tab_key=key==nil or type(key)=="table"and key[1]=="tab"and key[2]==nil
 -- one screen at a time, the first with a box unless another is picked
 local opts=mod.io_display_options and mod.io_display_options();local timer=type(opts)=="table"and opts.mission_timer==true
 local screens=S.move_screens(S.active(o,get,Screens.on("scoreboard"),Screens.on("tracker"),timer),o,tab_key)
 local cur=screens[1];for _,s in ipairs(screens)do if s.id==view.io_mtab then cur=s end end;view.io_mtab=cur and cur.id or nil
 local kinds=cur and cur.kinds or {}
 -- it opens with nothing picked
 if view.io_sel==nil then view.io_sel=false end
 local sel=view.io_sel;local any_sel=false;for _,k in ipairs(kinds)do if k==sel then any_sel=true end end;if not any_sel then sel=false;view.io_sel=false end
 view.io_kinds=kinds;view.io_boxes={}
 local below=sb and sb.tab_below(sw,sh,function(_,s,size,font)return view:_w(s,size,font)end)
 local d=view.io_drag
 local function reader(kind)
  local prev=view.io_prev and view.io_prev[kind]
  -- a box that fitted itself keeps the size it had as it is dragged, as it does once let go
  if d and d.kind==kind and d.moved and prev then local k,pin=S.KEYS[kind],d.pins;local fx,fy=S.fraction(d.x,d.y,sw,sh,prev.w,prev.h)
   return function(key)if key==k[1]then return fx end;if key==k[2]then return fy end;if pin and pin[key]~=nil then return pin[key]end;return get(key)end end
  return get
 end
 -- the squad in the shape it takes on this screen, with the Tab overlay up or without it
 local shape=cur and cur.id=="tab"and "With The Tab Overlay"or "Without The Tab Overlay"
 for _,kind in ipairs(kinds)do local list=S.move_boxes(kind,o,tab_key,layout,n,sw,sh,reader(kind),kind=="squad"and below or nil);local b=list[1]
  if kind=="squad"then for _,g in ipairs(list)do if g.label==shape then b=g end end end
  view.io_boxes[kind]=b end
 view.io_prev=view.io_boxes
 local function name_of(kind)return kind=="squad"and "Scoreboard ("..label..")"or S.MOVE_NAMES[kind]end
 local cv,top,menu=D.canvas(),D.canvas(),D.canvas()
 cv.z=0;cv:rect(-ox,-oy,sw,sh,D.rgba(0,0,0,.35))
 -- a faint stand-in for the Esc menu's own buttons, where the Esc menu's Tracker Panel is placed beside them
 if cur and cur.id=="esc"then local m=S.ESC_MENU;local mx,my=S.canvas(m[1],m[2],sw,sh);mx,my=mx-ox,my-oy
  cv.z=.5;cv:rect(mx,my,m[3],m[4],C.card);cv:edges(mx,my,m[3],m[4],1,C.line);cv:text("Esc Menu",mx,my+m[4]/2-20,m[3],40,24,C.muted,"center",F.title)end
 -- the game's own HUD with Game HUD on, outlined in a mission and under the Tab overlay where it shows; they take no clicks
 view.io_game={}
 if o.game_hud and cur and cur.id~="esc"then local ok,game=pcall(GameHud.boxes,sw,sh,view._render_scale or RESOLUTION_LOOKUP.scale or 1);view.io_game=ok and game or {}end
 cv.z=.5;for _,g in ipairs(view.io_game)do local gx,gy=g.x-ox,g.y-oy;cv:rect(gx,gy,g.w,g.h,C.card_h);cv:edges(gx,gy,g.w,g.h,1,C.hover)
  cv:text(g.name,gx,gy+g.h/2-14,g.w,28,math.max(12,math.min(20,g.h*.3)),C.label,"center",F.medium)end
 -- the box picked, or held, draws its panel as it shows; every other box is an outline with its name in the middle
 local function draw_box(c,kind,full)
  local b=view.io_boxes[kind];local x,y,w,h=b.x-ox,b.y-oy,b.w,b.h
  if not full then
   c.z=1;c:rect(x,y,w,h,C.fill);c.z=2;c:edges(x,y,w,h,2,C.hover);c:corners(x-1,y-1,w+2,h+2,C.corner)
   local size=math.max(14,math.min(22,h*.3));c:text(name_of(kind),x+4,y+h/2-size,w-8,size*2,size,C.value,"center",F.medium)
   return
  end
  c.z=1;c:rect(x,y,w,h,C.panel);c.z=2;c:edges(x,y,w,h,2,C.gold);c:corners(x-1,y-1,w+2,h+2,C.gold)
  -- the overlays draw through their own module, loaded with the HUD's
  if kind=="live"or kind=="boss"then local small=mod.io_small_boards;if not small then return end
   local pen=canvas_pen(view);pen.cv,pen.ox,pen.oy,pen.z=c,ox,oy,1.2
   small.preview(pen,kind,b.x,b.y,sw,sh)
  else
   -- the panel itself as the HUD draws it at this size: this mission's figures in a mission, made-up ones anywhere else
   local pen=canvas_pen(view);pen.cv,pen.ox,pen.oy,pen.z=c,ox,oy,1.2
   -- both values are taken before falling back, since a call inside an and gives only its first
   local model,seconds;if sb then model,seconds=sb.live()end;if not model then model,seconds=SAMPLE,SAMPLE.seconds end
   if kind=="squad"then local rows=#model.squad>0 and model.squad or SAMPLE.squad
    W.squad(pen,layout,b.x,b.y,rows,seconds,S.extra(o,layout),b.f,"combat",nil,b.wide,b.wx,b.hy)
   elseif kind=="tm"then W.tab(pen,b.x,b.y,model.tm,seconds,b.f,nil,b.f*b.wx,b.f*b.hy)
   elseif kind=="timer"then pen:text(Times.format(seconds or 0),b.x,b.y,b.w,b.h,22*b.f,C.value,"left",F.body)
   else W.esc_tm(pen,b.x,b.y,model.tm,seconds,reader(kind),sw,sh)end
   -- its name on a tag over its top edge
   local name=name_of(kind);local nw=view:_w(name,16,F.medium)+20;local ty=y>=28 and y-28 or y+h
   c.z=2;c:rect(x,ty,nw,28,C.gold);c:text(name,x+10,ty,nw-10,28,16,C.pop,"left",F.medium)
  end
 end
 for _,kind in ipairs(kinds)do if kind~=sel then draw_box(cv,kind,d~=nil and d.kind==kind)end end
 if sel then draw_box(top,sel,true)end
 -- a thin line where a drag snaps
 if d and d.moved then top.z=8;if d.gx then top:rect(d.gx-ox,-oy,1,sh,C.gold_hi)end;if d.gy then top:rect(-ox,d.gy-oy,sw,1,C.gold_hi)end end
 local picked=sel and view.io_boxes[sel];local held=d and view.io_boxes[d.kind]
 -- the bar: Done and the resets, at the foot of the screen, or at its top while the box picked or held is under it
 local bar={x=sw/2-BAR_W/2,y=sh-16-BAR_H,w=BAR_W,h=BAR_H}
 if overlap(held or picked,bar)then bar.y=TAB_Y+TAB_H+12 end
 -- the tabs, one a screen, and the Game HUD button after them, along the top, or beside the bar while the box picked or held is under them
 local tw=#screens>0 and (#screens+1)*TAB_W+#screens*8 or 0;local tx=sw/2-tw/2;local ty=TAB_Y
 for _,y in ipairs({TAB_Y,bar.y<sh/2 and bar.y+BAR_H+8 or bar.y-8-TAB_H,sh-16-TAB_H})do
  local r={x=tx,y=y,w=tw,h=TAB_H};if not overlap(held or picked,r)and not overlap(r,bar)then ty=y;break end end
 for i,s in ipairs(screens)do local x=tx+(i-1)*(TAB_W+8)-ox;local on=s.id==view.io_mtab
  view:_ctl(menu,"base",x,ty-oy,TAB_W,TAB_H,function()commit(view);view.io_mtab=s.id;view.io_reset_ask=nil;return true end,{sel=on})
  menu:text(s.name,x,ty-oy,TAB_W,TAB_H,18,on and C.gold_hi or C.value,"center",F.medium)end
 if #screens>0 then local x=tx+#screens*(TAB_W+8)-ox;local on=o.game_hud
  view:_ctl(menu,"base",x,ty-oy,TAB_W,TAB_H,function()commit(view);set("scoreboard_move_game_hud",not on,true);return true end,{sel=on})
  menu:text("Game HUD",x,ty-oy,TAB_W,TAB_H,18,on and C.gold_hi or C.value,"center",F.medium)end
 local tabs=#screens>0 and {x=tx,y=ty,w=tw,h=TAB_H}or nil
 -- this screen's boxes down one side, the picked one marked and a second click on it closing it; it moves to the other side from under the picked box
 local lh=#kinds*(ROW_H+6)-6;local list={x=16,y=LIST_Y,w=LIST_W,h=lh}
 if overlap(picked,{x=list.x-8,y=list.y-8,w=list.w+16,h=lh+16})then list.x=sw-16-LIST_W end
 if #kinds>0 then menu.z=1;menu:rect(list.x-8-ox,list.y-8-oy,list.w+16,lh+16,C.pop);menu.z=2;menu:edges(list.x-8-ox,list.y-8-oy,list.w+16,lh+16,1,C.hover)
  view:_hit("base",list.x-8-ox,list.y-8-oy,list.w+16,lh+16,function()return true end)end
 for i,kind in ipairs(kinds)do local ry=LIST_Y+(i-1)*(ROW_H+6)-oy;local on=kind==sel
  view:_ctl(menu,"base",list.x-ox,ry,LIST_W,ROW_H,function()commit(view);view.io_sel=not on and kind;return true end,{sel=on})
  menu:text(name_of(kind),list.x-ox+14,ry,LIST_W-28,ROW_H,16,on and C.gold_hi or C.value,"left",F.medium)end
 local bx,by,cx=bar.x-ox,bar.y-oy,sw/2-ox
 menu.z=1;menu:rect(bx,by,BAR_W,BAR_H,C.pop);menu.z=2;menu:edges(bx,by,BAR_W,BAR_H,1,C.hover);view:_hit("base",bx,by,BAR_W,BAR_H,function()return true end)
 local say=view.io_reset_ask and "Reset every box on every screen to where it starts?"or #kinds==0 and "Nothing to place: turn on the Scoreboard, a Tracker Panel or an overlay in Settings."or "Drag a box to move it. Click one to set its size and place."
 menu:text(say,bx+10,by+8,BAR_W-20,30,16,C.value,"center",F.medium)
 if view.io_reset_ask then
  button(view,menu,cx-168,by+50,160,"Yes",function()commit(view);view.io_reset_ask=nil;for _,k in ipairs(S.MOVE_ORDER)do reset_box(k)end end)
  button(view,menu,cx+8,by+50,160,"No",function()view.io_reset_ask=nil;return true end)
 else
  button(view,menu,cx-256,by+50,160,"Done",function()commit(view);M.leave(view)end)
  button(view,menu,cx-80,by+50,160,"Reset Box",function()commit(view);reset_box(view.io_sel)end,{dis=not sel})
  button(view,menu,cx+96,by+50,160,"Reset All",function()commit(view);view.io_reset_ask=true;return true end,{dis=#kinds==0})
 end
 view.io_menu=nil
 if sel then local b=view.io_boxes[sel];local mx,my=menu_at(b,sw,sh,{tabs,bar,#kinds>0 and list or nil})
  view.io_menu={kind=sel,b=b,x=mx,y=my,sw=sw,sh=sh}
  draw_menu(view,menu,view.io_menu,ox,oy)
 end
 local layers={}
 for i,c in ipairs({cv,top,menu})do local under,over=c:widgets("io_move"..i,10+30*(i-1));layers[#layers+1]={g="base",z=10+30*(i-1),under=under,over=over}end
 view:_drop(view.layers);view.layers=layers
end
-- a held slider follows the pointer along its track until let go anywhere; the press that took it sets it too
function M.slide(view,input,x)
 local sl=view.io_mslide
 if not sl.fresh and not down(input,"left_hold")then view.io_mslide=nil;return view:_render()end
 if x then sl.fresh=nil;local v=math.floor(sl.min+(sl.max-sl.min)*math.max(0,math.min(1,(x-sl.x-7)/math.max(1,sl.w-14)))+.5)
  if v~=sl.v then sl.v=v;apply(view,sl.field,v);view:_render()end end
end
-- A press on a box picks it and starts a drag; let go, it is placed, a click that moved nothing only picking it. A press on nothing lets the
-- picked box go. A held slider follows the pointer; a typed figure takes the keyboard.
function M.input(view,input,x,y)
 local d,sc=view.io_drag,view.io_screen
 local t=view.io_type
 if t then
  local enter=M.type(t,keystrokes())or key_hit("enter")or key_hit("numpad enter")
  if enter then commit(view);return view:_render()end
  if pressed(input,"back")or pressed(input,"right_pressed")then view.io_type=nil;return view:_render()end
  if t.drawn~=t.text then t.drawn=t.text;view:_render()end
 end
 local sl=view.io_mslide
 if sl then return M.slide(view,input,x)end
 if d then
  local b=view.io_boxes[d.kind];local sw,sh,ox,oy=sc[1],sc[2],sc[3],sc[4]
  if x and (d.moved or math.abs(x-d.cx)+math.abs(y-d.cy)>DRAG_MIN)then d.moved=true;d.x=math.max(0,math.min(sw-b.w,x+ox-d.dx));d.y=math.max(0,math.min(sh-b.h,y+oy-d.dy));d.gx,d.gy=nil,nil
   if not free()then local others={};for _,k in ipairs(view.io_kinds)do if k~=d.kind then others[#others+1]=view.io_boxes[k]end end
    d.x,d.y,d.gx,d.gy=M.snap(d.x,d.y,b.w,b.h,sw,sh,others)end end
  -- let go: the place is kept as a fraction of the screen, and a click that moved nothing keeps the place it had
  if not down(input,"left_hold")then view.io_drag=nil
   if d.moved then set_place(d.kind,d.x,d.y,sw,sh,b,d.pins)end
  end
  return view:_render()
 end
 -- the arrow keys nudge the picked box by 1, or 10 with Shift, and save it as a drag does
 if view.io_sel and not t then local b=view.io_boxes[view.io_sel];local step=shift()and 10 or 1
  local dx=(key_hit("right")and step or 0)-(key_hit("left")and step or 0);local dy=(key_hit("down")and step or 0)-(key_hit("up")and step or 0)
  if b and (dx~=0 or dy~=0)then set_place(view.io_sel,b.x+dx,b.y+dy,sc[1],sc[2],b);return view:_render()end
 end
 if pressed(input,"left_pressed")then
  local hit=view:_top(x,y)
  if hit and hit.fn then if t then commit(view)end;hit.fn();if view.io_mslide then return M.slide(view,input,x)end;return view:_render()end
  if t then commit(view)end
  if not x then return end
  local px,py=x+sc[3],y+sc[4]
  local order={};if view.io_sel then order[1]=view.io_sel end
  for i=#view.io_kinds,1,-1 do local k=view.io_kinds[i];if k~=view.io_sel then order[#order+1]=k end end
  for _,kind in ipairs(order)do local b=view.io_boxes[kind]
   if b and px>=b.x and px<b.x+b.w and py>=b.y and py<b.y+b.h then view.io_sel=kind;view.io_drag={kind=kind,x=b.x,y=b.y,cx=x,cy=y,dx=px-b.x,dy=py-b.y,pins=place_pins(kind,b)};return view:_render()end
  end
  view.io_sel=false;return view:_render()
 elseif not t and (pressed(input,"right_pressed")or pressed(input,"back"))then M.leave(view);view:_refresh()end
end
return M
