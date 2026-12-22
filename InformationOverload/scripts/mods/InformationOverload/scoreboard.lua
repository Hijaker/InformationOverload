-- Information Overload: the in-mission scoreboard's settings, places and numbers, read from what the mission already records.
local S={}
-- what S.model reads, with the incident counts it is given: one set for the held scoreboard and the saved End Screen card, its modules loaded once
local Deps
function S.deps(mod,incident_counts)
 if not Deps then local base="InformationOverload/scripts/mods/InformationOverload/"
  local Overview=mod:io_dofile(base.."io_overview")
  Deps={Team=mod:io_dofile(base.."team_damage"),Times=mod:io_dofile(base.."mission_times"),Imported=mod:io_dofile(base.."imported_records"),clean=mod:io_dofile(base.."display_name").clean,enemy_label=mod:io_dofile(base.."enemy_catalog").label,class_names=Overview.class_names,runs=Overview.runs,mode_of=Overview.mode_of,
   title=function(tracker,c)return tracker:run_mission_name(c).." · "..Overview.diff_label(c)end,parts=function(tracker,c)return tracker:run_mission_name(c),Overview.diff_label(c)end}
 end
 local d={incident_counts=incident_counts};for k,v in pairs(Deps)do d[k]=v end;return d
end
S.HOLD=.25
S.LAYOUTS={{"off","Off"},{"table","Squad Table"},{"cards","Squad Cards"},{"strip","Strip"}}
local VALID={off=true,table=true,cards=true,strip=true}
-- the layouts Extra Stats adds its figures to; the Strip stays as it is
S.EXTRA={table=true,cards=true}
function S.extra(o,layout)if o.extra then return S.EXTRA[layout]==true end;return false end
-- what a tap and a hold of the key do in a mission
S.KEY_MODES={{"hold_board","Hold For Scoreboard, Tap For I/O"},{"tap_board","Tap For Scoreboard, Hold For I/O"},{"hold_only","Hold For Scoreboard Only"},{"tap_only","Tap For Scoreboard Only"}}
local KEY_VALID,HOLDS={hold_board=true,tap_board=true,hold_only=true,tap_only=true},{hold_board=true,hold_only=true}
-- tm is the Tracker Panel with the key held or while dead, tm_esc the one beside the Esc menu
S.KEYS={live={"scoreboard_live_x","scoreboard_live_y"},boss={"scoreboard_boss_x","scoreboard_boss_y"},tm={"scoreboard_tm_x","scoreboard_tm_y"},tm_esc={"scoreboard_tm_esc_x","scoreboard_tm_esc_y"},squad={"scoreboard_squad_x","scoreboard_squad_y"},timer={"scoreboard_timer_x","scoreboard_timer_y"}}
-- Unsaved places, in UI units: the squad under the Special Condition box, the Esc Tracker Panel beside the menu's buttons; the held one starts top right,
-- and the Mission Timer 50 in and 25 down from the top left whatever the screen's shape.
local DEFAULT={live={30,460},boss={1370,430},squad={445,385},tm_esc={725,330}}
-- the Esc menu's buttons in a mission: its 500 wide list, centred 25 above the middle
S.ESC_MENU={185,330,500,370}
S.ESC_TM={1920-185-725,370}
function S.canvas(x,y,sw,sh)return (sw-1920)/2+x,(sh-1080)/2+y end
-- The Tab overlay hangs off the screen's left edge rather than a centred canvas, and is centred top to bottom.
function S.left(x,y,sw,sh)return x,(sh-1080)/2+y end
-- How many lines a text wraps to at a width, measure giving a string's width.
function S.lines(text,width,measure)
 local n,line=0,nil
 for word in tostring(text or ""):gmatch("%S+")do
  if line and measure(line.." "..word)<=width then line=line.." "..word else n=n+1;line=word end
 end
 return n
end
-- Where the squad may start with the Tab overlay up: under the Special Condition's description, which runs past the box's own 120 when it is long (it starts 60 down, 29 a line), or under the box Havoc sizes to its mutators.
function S.below(sw,sh,lines,box)
 local _,y=S.left(0,245+(box or 60+lines*29+8)+16,sw,sh);return y
end
-- Each box's size, set on the Move screen: a scale, a whole percent, that sizes the box and its text together, and a width and a height, each a
-- whole percent of the box's own at that scale, that spread or close up its layout across or down with its text kept at the scale. The held
-- Tracker Panel and the two overlays keep the scale keys their Settings sliders always set.
S.SCALE={min=40,max=150}
S.STRETCH={min=50,max=250}
S.SIZE_KEYS={squad="scoreboard_squad_size",tm="scoreboard_tab_size",tm_esc="scoreboard_tm_esc_size",live="scoreboard_live_size",boss="scoreboard_boss_size",timer="scoreboard_timer_size"}
-- a scale is kept to a whole percent, a width or height to a hundredth of one, so a typed size lands where it was typed
local function pct(v,lim,step)v=tonumber(v);if not v or v~=v then return nil end;step=step or 1;return math.max(lim.min,math.min(lim.max,math.floor(v/step+.5)*step))end
-- the scale picked for kind, a whole percent, or nil where none is
function S.scale_pick(kind,get)return pct(get(S.SIZE_KEYS[kind]),S.SCALE)end
-- kind's width and height as shares of its own at its scale, 1 for none picked; given its own size nw by nh, its scale f and the screen's
-- sw by sh, no share makes it wider or taller than the screen
function S.stretch(kind,get,nw,nh,f,sw,sh)
 local wx,hy=pct(get("scoreboard_"..kind.."_wide"),S.STRETCH,.01),pct(get("scoreboard_"..kind.."_tall"),S.STRETCH,.01)
 wx,hy=(wx or 100)/100,(hy or 100)/100
 if sw and nw and f and nw*f*wx>sw then wx=sw/(nw*f)end
 if sh and nh and f and nh*f*hy>sh then hy=sh/(nh*f)end
 return wx,hy
end
-- whether anything of kind's size has been picked
function S.sized(kind,get)local wx,hy=S.stretch(kind,get);return S.scale_pick(kind,get)~=nil or wx~=1 or hy~=1 end
function S.reset_size(kind,set)set(S.SIZE_KEYS[kind],nil);set("scoreboard_"..kind.."_wide",nil);set("scoreboard_"..kind.."_tall",nil,true)end
function S.reset_place(kind,set)local k=S.KEYS[kind];set(k[1],nil);set(k[2],nil,true)end
-- The held Tracker Panel has one shape and size, Tab overlay up or down, alive or dead: S.size("tm") at its place, unmoved the overlay's empty
-- top right corner, 11 in, down to just above Penances, level with Active Indulgences (the overlay's side panels' top plus 180).
-- A shorter screen scales it whole to fit, unless a size is picked; returns x, y, the scale, the size, the scale across and down, and the width
-- and height as shares of its own.
function S.tab_slot(sw,sh,get)
 get=get or function()end
 local _,bottom=S.left(0,25+180-4,sw,sh);local room=bottom-11
 local nw,nh=S.size("tm");local f=math.min(1,room/nh)
 local pick=S.scale_pick("tm",get);if pick then f=pick/100 end
 local wx,hy=S.stretch("tm",get,nw,nh,f,sw,sh)
 local w,h=nw*f*wx,nh*f*hy;local x,y=S.place("tm",get,sw,sh,w,h)
 return x,y,f,w,h,f*wx,f*hy,wx,hy
end
-- the Tracker Panel beside the Esc menu: the scale picked, 1 for none, and its size
function S.esc_scale(get)local p=S.scale_pick("tm_esc",get);return p and p/100 or 1 end
function S.esc_size(get,sw,sh)local w,h=S.size("tm_esc");local f=S.esc_scale(get);local wx,hy=S.stretch("tm_esc",get,w,h,f,sw,sh);return w*f*wx,h*f*hy,f,wx,hy end
function S.options(get)
 local layout=get("scoreboard_layout");if not VALID[layout]then layout="cards"end
 -- the end screen has its own choice, Squad Cards unless changed
 local end_layout=get("scoreboard_end_layout");if not VALID[end_layout]then end_layout="cards"end
 local key=get("scoreboard_key_mode");if not KEY_VALID[key]then key="hold_board"end;local own=get("scoreboard_key")
 -- Extra Stats is on unless turned off; Move's Game HUD outlines are off unless turned on
 return {layout=layout,end_layout=end_layout,extra=get("scoreboard_extra")~=false,this_mission=get("scoreboard_this_mission")==true,end_tm=get("scoreboard_end_tm")==true,esc=get("scoreboard_esc")~=false,dead=get("scoreboard_dead")==true,game_hud=get("scoreboard_move_game_hud")==true,key=key,own_key=type(own)=="table"and own[1]~=nil}
end
-- The key's choice where it is pressed: on the end screen the Only choices give the panel back to the other gesture, and a Scoreboard Key of its own never opens the panel.
-- an Only choice that gives the panel to the other gesture
local function widen(mode)return mode=="hold_only"and "hold_board"or mode=="tap_only"and "tap_board"or mode end
function S.key_mode(mode,finished,own)
 if own then return (mode=="tap_board"or mode=="tap_only")and "tap_only"or "hold_only"end
 if finished then return widen(mode)end
 return mode or "hold_board"
end
-- The key: a press in a mission (or ctx, its end screen) starts a hold, and a shorter press is a tap. A hold shows the scoreboard from S.HOLD, a tap turns it on for ctx until the next, and "panel" opens the panel.
local function flip(st,ctx)if st.on~=nil and st.on==ctx then st.on=nil else st.on=ctx end end
function S.press(st,now,open,mission,layout,mode,ctx)
 st.t0=nil
 if open then st.on=nil;return "close"end
 if not mission then return "toggle"end
 mode,ctx=mode or "hold_board",ctx or true
 -- with nothing to hold the key keeps its tap and hold, an Only choice giving the panel to the other gesture, so a hold leaves the game's Tab overlay alone
 if layout=="off"then st.t0,st.ctx,st.idle=now,ctx,true;st.mode=widen(mode);return "hold"end
 st.idle=nil
 if mode=="tap_only"then flip(st,ctx);return "board"end
 st.t0,st.mode,st.ctx=now,mode,ctx;return "hold"
end
function S.release(st,now)
 local t0,mode=st.t0,st.mode;st.t0=nil;if not t0 then return end
 local tap=now-t0<S.HOLD
 if mode=="tap_board"then if tap then if not st.idle then flip(st,st.ctx)end;return end;st.on=nil;return "panel"end
 if tap and mode~="hold_only"then return "panel"end
end
function S.page(st)return st.page=="support"and "support"or "combat"end
function S.flip(st)st.page=st.page~="support"and "support"or nil end
-- the key down past S.HOLD as a hold that shows the scoreboard
function S.holding(st,now)return not st.idle and st.t0~=nil and (st.mode==nil or HOLDS[st.mode]==true)and now-st.t0>=S.HOLD end
function S.held(st,now,ctx)
 if st.on~=nil and st.on==ctx then return true end
 return S.holding(st,now)
end
-- The Tracker Panel as W.tm lays it out, on the end screen and beside the Esc menu: one size, the time to beat under its clock, not in a row of its own.
S.TM={700,312}
-- Sizes in UI units; the squad box grows with the number of players, and the Squad Table and Squad Cards with Extra Stats on;
-- without it, page "support" widens the Squad Table and lengthens the Squad Cards for Health Lost.
function S.size(kind,layout,n,extra,page)
 if kind=="live"or kind=="boss"then return 520,kind=="boss"and 286 or 220 end
 -- beside the Esc menu the Tracker Panel matches the menu's 370 height and reaches as far right as the menu sits in from the left
 if kind=="tm_esc"then return S.ESC_TM[1],S.ESC_TM[2]end
 if kind=="tm"then return 800,250 end
 if kind=="timer"then return 180,30 end
 n=math.max(1,math.min(4,n or 4))
 local sup=page=="support"
 if layout=="table"then if extra then return 1010,96+n*84 end;return sup and 1060 or 950,62+n*58 end
 if layout=="strip"then return 540,70+n*72 end
 return n*230+(n-1)*10,extra and 486 or sup and 326 or 300
end
local function clamp(v,lo,hi)return math.max(lo,math.min(math.max(lo,hi),v))end
-- Places are kept as fractions of the screen; nothing is let off it. A squad not yet moved starts no higher than below.
function S.place(kind,get,sw,sh,w,h,below,top)
 local k=S.KEYS[kind];local fx,fy=tonumber(get(k[1])),tonumber(get(k[2]));local dx,dy
 if kind=="tm"then dx,dy=sw-11-w,11 elseif kind=="timer"then dx,dy=50,top or 21 else local d=DEFAULT[kind];dx,dy=(kind=="tm_esc"and S.canvas or S.left)(d[1],d[2],sw,sh)end
 if below then dy=math.max(dy,below)end
 return clamp(fx and fx*sw or dx,0,sw-w),clamp(fy and fy*sh or dy,0,sh-h)
end
-- With Extra Stats, or wider than the plain 950 as the Support page's Squad Table is, the squad, not yet moved, comes down in size, type and all, to stay short of Penances (the Tab overlay's right column, 465 in from the right) and above
-- the player's own panel (135 up), which also keeps it above the end screen's bar (110.4 up); returns x, y and the scale.
-- A size picked on the Move screen takes the place of that fit; returns x, y, the scale, and the width and height as shares of the box's own.
function S.squad_place(get,sw,sh,w,h,below,extra)
 local k,f=S.KEYS.squad,1;local pick=S.scale_pick("squad",get)
 if pick then f=pick/100
 elseif (extra or w>950)and tonumber(get(k[1]))==nil and tonumber(get(k[2]))==nil then local dx,dy=S.place("squad",get,sw,sh,0,0,below)
  f=math.max(.1,math.min(1,(sw-465-dx)/w,(sh-135-dy)/h))end
 local wx,hy=S.stretch("squad",get,w,h,f,sw,sh)
 local x,y=S.place("squad",get,sw,sh,w*f*wx,h*f*hy,below);return x,y,f,wx,hy
end
-- the Squad Table with Extra Stats, brought down to fit its height, stretches across to Penances (465 in from the right) rather than
-- leave the room beside it empty, no wider than a typed width can keep at the whole percent it pins; nil keeps its own width, as does a squad sized on the Move screen
function S.squad_wide(sw,x,w,f,layout,extra,get)if layout=="table"and extra and f<1 and not S.sized("squad",get)then
 local p=math.max(S.SCALE.min,math.min(S.SCALE.max,math.floor(f*100+.5)))/100;return math.max(w*f,math.min(sw-465-x,w*p*S.STRETCH.max/100))end end
-- On the end screen the squad, unless moved, lines up with the game's four currency boxes under it, 216 wide and 25 apart in a row centred on
-- the screen: Squad Cards centred 7 left of the middle at full size, which puts four cards' right edges on the boxes' as near as the cards'
-- 240 step allows, the 7 scaled with the cards; any other layout centred over the row.
function S.end_place(get,sw,sh,w,h,layout,extra)
 local x,y,f,wx,hy=S.squad_place(get,sw,sh,w,h,nil,extra);local k=S.KEYS.squad
 if tonumber(get(k[1]))~=nil or tonumber(get(k[2]))~=nil then return x,y,f,wx,hy end
 local fw=f*wx
 return clamp(layout=="cards"and sw/2-(7+w/2)*fw or (sw-w*fw)/2,0,sw-w*fw),y,f,wx,hy
end
-- the Tracker Panel on the end screen rests just above the squad, centred on it; with a squad h tall moved too near the top to leave it room, just under it,
-- or above after all where there is no room under either
function S.end_tm_place(sw,x,y,w,tw,th,sh,h)
 local tx,ty=clamp(x+(w-tw)/2,0,sw-tw),y-th-12
 if ty<0 and h and sh and y+h+12+th<=sh then ty=y+h+12 end
 return tx,math.max(0,ty)
end
function S.fraction(px,py,sw,sh,w,h)return clamp(px,0,sw-w)/sw,clamp(py,0,sh-h)/sh end
-- Where the squad shows with the game's Tab overlay up ("tab") or down ("plain"), the usual one first, nil for no second: holding Tab as I/O's
-- key always raises the overlay, while a tapped-on scoreboard or another key leaves it down until Tab is held over it
function S.squad_shapes(o,tab_key)
 local hold_tab=tab_key==true and not o.own_key and (o.key=="hold_board"or o.key=="hold_only")
 if hold_tab then return "tab"end
 return "plain","tab"
end
function S.small_scale(kind,get)return (S.scale_pick(kind,get)or 65)/100 end
function S.small_size(kind,get,sw,sh)local w,h=S.size(kind);local f=S.small_scale(kind,get);local wx,hy=S.stretch(kind,get,w,h,f,sw,sh);return w*f*wx,h*f*hy end
-- the Mission Timer, its clock at full size unless a size is picked: x, y, w, h, the scale, and the width and height as shares of its own
function S.timer_box(get,sw,sh)
 local nw,nh=S.size("timer");local f=(S.scale_pick("timer",get)or 100)/100;local wx,hy=S.stretch("timer",get,nw,nh,f,sw,sh);local w,h=nw*f*wx,nh*f*hy
 -- the clock stands in the middle of its box; unmoved, its text starts 25 down whatever the box's height
 local x,y=S.place("timer",get,sw,sh,w,h,nil,25-(h-22*f)/2);return x,y,w,h,f,wx,hy
end
-- The boxes the Move screen places, in the order it draws them, with their names; and which of them show at all with these settings: the squad
-- with a layout picked, the held Tracker Panel where the key or a death shows it, the Esc one with its switch, the two overlays with theirs,
-- and the Mission Timer with its option (timer).
S.MOVE_ORDER={"squad","tm","tm_esc","live","boss","timer"}
S.MOVE_NAMES={squad="Scoreboard",tm="Tracker Panel",tm_esc="Tracker Panel (Esc Menu)",live="Live Stats",boss="Boss Damage Popup",timer="Mission Timer"}
function S.active(o,get,board,tracker,timer)
 local on={squad=board and o.layout~="off",tm=tracker and (o.this_mission or o.dead),tm_esc=tracker and o.esc,live=tracker and get("scoreboard_live")==true,boss=tracker and get("scoreboard_boss")==true,timer=tracker and timer==true}
 local out={};for _,k in ipairs(S.MOVE_ORDER)do if on[k]then out[#out+1]=k end end;return out
end
-- The Move screen's tabs, each the boxes that show together on one screen of the game, a tab with none left out. In a mission: the overlays,
-- the squad where it shows without the Tab overlay, and the held Tracker Panel where it shows without it, while dead or held on another key,
-- and the Mission Timer. Holding Tab: the overlays, which stay up under it, the squad's With The Tab Overlay shape and the held Tracker Panel.
-- Esc Menu: its own Tracker Panel.
S.MOVE_SCREENS={{"mission","In Mission"},{"tab","Holding Tab"},{"esc","Esc Menu"}}
function S.move_screens(kinds,o,tab_key)
 local on={};for _,k in ipairs(kinds)do on[k]=true end
 local main,other=S.squad_shapes(o,tab_key);local plain=main=="plain"or other=="plain"
 local shows={mission={squad=plain,tm=o.dead or o.this_mission and plain,live=true,boss=true,timer=true},tab={squad=true,tm=o.this_mission,live=true,boss=true},esc={tm_esc=true}}
 local out={}
 for _,s in ipairs(S.MOVE_SCREENS)do local list={}
  for _,k in ipairs(S.MOVE_ORDER)do if on[k]and shows[s[1]][k]then list[#list+1]=k end end
  if #list>0 then out[#out+1]={id=s[1],name=s[2],kinds=list}end
 end
 return out
end
-- What the Move screen shows for kind, every place read as the HUD reads it through get: first the box, in the shape and place it usually shows,
-- then for the squad an outline wherever it shows instead, each {x,y,w,h,label,say,strip}, strip marking a Tracker Panel whose bottom 50 shows only with a best clear.
-- Each also carries what it is drawn with: its scale f, its width and height as shares of its own (wx, hy), its own size at scale 1 (nw, nh),
-- and for a Squad Table stretched across to Penances, wide, how wide it runs.
-- below is how far down an unmoved squad starts under this mission's Special Condition with the Tab overlay up, where that is known.
function S.move_boxes(kind,o,tab_key,layout,n,sw,sh,get,below)
 if kind=="live"or kind=="boss"then local nw,nh=S.size(kind);local f=S.small_scale(kind,get);local wx,hy=S.stretch(kind,get,nw,nh,f,sw,sh);local w,h=nw*f*wx,nh*f*hy
  local x,y=S.place(kind,get,sw,sh,w,h);return {{x=x,y=y,w=w,h=h,f=f,wx=wx,hy=hy,nw=nw,nh=nh}}end
 if kind=="timer"then local x,y,w,h,f,wx,hy=S.timer_box(get,sw,sh);local nw,nh=S.size("timer");return {{x=x,y=y,w=w,h=h,f=f,wx=wx,hy=hy,nw=nw,nh=nh}}end
 local out={}
 local SAY={["With The Tab Overlay"]="with the Tab overlay up",["Without The Tab Overlay"]="without the Tab overlay"}
 local function add(b,label,strip)b.label,b.say,b.strip=label,SAY[label],strip;out[#out+1]=b end
 if kind=="tm"then local x,y,f,w,h,_,_,wx,hy=S.tab_slot(sw,sh,get);local nw,nh=S.size("tm");add({x=x,y=y,w=w,h=h,f=f,wx=wx,hy=hy,nw=nw,nh=nh})
 elseif kind=="tm_esc"then local w,h,f,wx,hy=S.esc_size(get,sw,sh);local x,y=S.place("tm_esc",get,sw,sh,w,h);local nw,nh=S.size("tm_esc");add({x=x,y=y,w=w,h=h,f=f,wx=wx,hy=hy,nw=nw,nh=nh},nil,true)
 else
  local extra=S.extra(o,layout);local nw,nh=S.size("squad",layout,n,extra)
  local function shape(lower)local x,y,f,wx,hy=S.squad_place(get,sw,sh,nw,nh,lower,extra);local wide=S.squad_wide(sw,x,nw,f,layout,extra,get)
   return {x=x,y=y,w=wide or nw*f*wx,h=nh*f*hy,f=f,wx=wx,hy=hy,nw=nw,nh=nh,wide=wide}end
  local plain,tab=shape(nil),shape(below)
  local main,other=S.squad_shapes(o,tab_key)
  if main=="tab"then add(tab,"With The Tab Overlay");if other then add(plain,"Without The Tab Overlay")end
  else add(plain,"Without The Tab Overlay");if other then add(tab,"With The Tab Overlay")end end
 end
 -- an outline where the box already is says nothing
 local keep,b={out[1]},out[1]
 for i=2,#out do local g=out[i];if math.abs(g.x-b.x)>.5 or math.abs(g.y-b.y)>.5 or math.abs(g.w-b.w)>.5 or math.abs(g.h-b.h)>.5 then keep[#keep+1]=g end end
 return keep
end
function S.commas(n)local s=string.format("%.0f",n or 0);local r=s:reverse():gsub("(%d%d%d)","%1,"):reverse();return (r:gsub("^,",""))end
function S.clock(s)s=math.max(0,math.floor(s));return string.format("%d:%02d",math.floor(s/60),s%60)end
-- a time measured against a best clear that is an estimate: marked with a ~ and to the nearest second, as every estimate shows
function S.best_clock(tm,s)if tm.best_clear_est then return "~"..S.clock(s+.5)end;return S.clock(s)end
-- a name cut to n characters, never through the middle of one
function S.cut(s,n)
 s=tostring(s or "");local count,i=0,1
 while i<=#s do local b=s:byte(i);local len=b>=240 and 4 or b>=224 and 3 or b>=192 and 2 or 1;count=count+1
  if count>n then return s:sub(1,i-1).."…"end;i=i+len end
 return s
end
local CATS={{"horde_melee","Melee Horde"},{"horde_ranged","Ranged Horde"},{"elite","Elites"},{"special","Specials"},{"boss","Bosses"}}
S.CATS=CATS
-- Bests from the saved history, worked out once a mission, again once it is over and again when the server's time for it arrives: the fastest clear and the most kills on this map, difficulty and mode.
-- a match imported from Power DI is one to beat only while Imported Matches Count For Records is on; a part of this same mission saved before
-- a rejoin is never one to beat
local function bests(src,deps,c)
 local cache,final,backend=src.cache,src.final==true,src.backend==true
 local I=deps.Imported;local imports=I~=nil and I.on()
 local mode_of=deps.mode_of or function(x)return x.mode end;local mode=mode_of(c)
 if cache.mission==src.m and cache.basis==src.basis and cache.final==final and cache.backend==backend and cache.imports==imports and cache.mode==mode then return cache end
 cache.mission,cache.basis,cache.final,cache.backend,cache.imports,cache.mode,cache.clear,cache.kills,cache.clear_clock,cache.clear_est=src.m,src.basis,final,backend,imports,mode,nil,nil,nil,nil
 local history=src.tracker and src.tracker.data and src.tracker.data.run_history;local skip,inst=src.exclude,c.mission_instance~=""and c.mission_instance or nil
 local function other(run)local rc=run.context or {};return (skip==nil or run.id~=skip)and (inst==nil or rc.mission_instance~=inst or rc.character~=c.character)end
 -- a finished mission is already saved, so its bests are the ones from before it
 if skip or inst then local kept={};for _,run in ipairs(history or {})do if other(run)then kept[#kept+1]=run end end;history=kept end
 local maps=deps.Times.build(history,mode,src.basis)[deps.Times.dkey and deps.Times.dkey(c)or tostring(c.difficulty)]
 local best=maps and maps[c.mission_name];local t=best and best.completion_time
 -- the server's times and the mission clock's cannot be compared, so a best is set only beside a time from the same clock
 cache.clear=t and (t.source=="backend")==backend and t.seconds or nil
 -- with the server's time in and no best the server timed, the mission clock's best stays, set against this mission's own mission clock
 if not cache.clear and t and backend and t.source~="backend"then cache.clear,cache.clear_clock=t.seconds,true end
 -- with no server time for this mission, as all through it, a best the server timed is set by that same clear's own mission clock
 if not cache.clear and t and not backend and t.source=="backend"and type(best.timing_origin)=="number"then local s=deps.Times.clock_seconds(best,src.basis);cache.clear=s and s>0 and s or nil end
 -- an imported match's estimate, which shows marked as one
 cache.clear_est=cache.clear~=nil and deps.Times.estimate~=nil and deps.Times.estimate(best)~=nil or nil
 for _,run in ipairs(src.tracker and deps.runs(src.tracker)or {})do local rc=run.context or {}
  if other(run)and (imports or not run.imported)and rc.mission_name==c.mission_name and mode_of(rc)==mode and rc.mode==c.mode and tostring(rc.difficulty)==tostring(c.difficulty)and type(run.kills)=="number"then cache.kills=math.max(cache.kills or 0,run.kills)end
 end
 return cache
end
function S.warm(src,deps)if src.m and src.m.context then bests(src,deps,src.m.context)end end
local function this_mission(src,deps,c,counts)
 local m=src.m;local t={title=deps.title(src.tracker,c)};if deps.parts then t.mission,t.difficulty=deps.parts(src.tracker,c)end
 local own=counts.personal or {};t.downs,t.deaths=own.downs or 0,own.deaths or 0
 for i=#(m.lethality_events or {}),1,-1 do local e=m.lethality_events[i]
  if e.personal then local s=e.sources and e.sources[1];t.last_down=s and s.label;break end
 end
 local segs=m.combat_timeline and m.combat_timeline.segments
 if segs and #segs>0 then t.streak=segs[#segs].streak and segs[#segs].streak.current or 0;local best=0;for _,s in ipairs(segs)do best=math.max(best,s.streak and s.streak.best or 0)end;t.streak_best=best end
 for _,s in ipairs(segs or {})do if s.health_streak then t.health_streak_best=math.max(t.health_streak_best or 0,s.health_streak.best or 0)end end
 if segs and segs[#segs]and segs[#segs].health_streak then t.health_streak=segs[#segs].health_streak.current end
 t.kills=type(m.kills)=="number"and m.kills or 0;t.cats={}
 local k=m.kill_categories or {}
 -- a DOPAMINE match's horde count has no melee and ranged split, so it is one Horde, in the colour its key keeps by place
 if k.horde and not (k.horde_melee or k.horde_ranged)then t.cats[1]={"Horde",k.horde,1};for i=3,#CATS do t.cats[#t.cats+1]={CATS[i][2],k[CATS[i][1]]or 0,i}end
 else for i,e in ipairs(CATS)do t.cats[i]={e[2],k[e[1]]or 0}end end
 local b=bests(src,deps,c);t.best_clear,t.kills_best,t.best_clear_est=b.clear,b.kills,b.clear_est
 -- with the server's time in, this mission's own mission clock re-timed on the basis its best was; none with no marker for it
 if b.clear_clock then local ct=m.completion_time;t.clock_seconds=ct and ct.source=="mission_clock"and deps.Times.clock_seconds(m,src.basis)or nil;if not t.clock_seconds then t.best_clear=nil end end
 t.full=m.full~=false;t.final=src.final==true;t.won=m.completion_time~=nil
 return t
end
-- Extra Stats' figures for a row. A saved match from before one was kept leaves it nil, drawn as a dash; melee and ranged split the lesser enemies and elites.
local function extras(src,r,id,you,kills,field,deps,other)
 local team,party,live=src.team,src.party,not src.saved
 local zero=not next(kills)and not other and 0 or nil
 if team and team.shield_partition or not team and live then r.boss=team and deps.Team.summary(team,id,"boss")[field]or 0 end
 if team and team.hit_counts or not team and live then local p=team and team.members and team.members[id];local n=p and p.hits;r.weak,r.crit=0,0;if n then r.weak,r.crit=n.weakspot,n.critical end end
 r.monst=kills.boss or zero
 -- an imported match whose source kept no horde count for the player leaves it unknown
 if kills.horde_melee or kills.horde_ranged or zero then r.lesser=(kills.horde_melee or 0)+(kills.horde_ranged or 0)end
 if party and party.fixed_roles or not party and live then r.melee=(kills.trash_fixed_melee or 0)+(kills.elite_melee or 0);r.ranged=(kills.trash_fixed_ranged or 0)+(kills.elite_ranged or 0)end
 local cats=you and src.m.kill_categories;if cats then if cats.horde_melee or cats.horde_ranged then r.lesser=(cats.horde_melee or 0)+(cats.horde_ranged or 0)elseif cats.horde then r.lesser=cats.horde end;r.monst=cats.boss or r.monst;if other and src.m.imported.from=="dopamine"then r.monst=cats.boss end end
end
-- the Support page's figures, kept on the mission as support[character id]
S.SUPPORT={"revives","saves","coherency","blocked","dodged","blitzes","abilities","hp_lost"}
local TOP={"damage","kills","elites","specials","boss","weak","crit","lesser","monst","melee","ranged","revives","saves","coherency","coherency_share","blocked","dodged","blitzes","abilities"}
local KINDS={"lesser","elites","specials","monst"}
local function support(src,r,id)
 local all=src.m.support;local mine=all and all[id];local none=(all or not src.saved)and 0 or nil
 -- a figure the match did not keep, as an imported match's dodges, is drawn as a dash
 for _,f in ipairs(S.SUPPORT)do if mine then r[f]=mine[f]else r[f]=none end end
 -- time in coherency as a share of the time alive in the mission; a match saved before that was kept shows its time
 r.tracked=mine and mine.tracked or nil
 if r.tracked and r.tracked>0 then r.coherency_share=math.min(1,(r.coherency or 0)/r.tracked)elseif not src.saved and (r.tracked or 0)==0 then r.coherency_share=0 end
end
-- each row's best figures in gold, and the squad's total of each kind for the key under the Squad Table
function S.finish_rows(rows)
 local top={};for _,f in ipairs(TOP)do local n=0;for _,r in ipairs(rows)do n=math.max(n,r[f]or 0)end;top[f]=n end
 for _,r in ipairs(rows)do r.top={};for f,n in pairs(top)do r.top[f]=n>0 and r[f]==n end end
 rows.totals={};for _,f in ipairs(KINDS)do local n=0;for _,r in ipairs(rows)do n=n+(r[f]or 0)end;rows.totals[f]=n end
 return rows
end
-- a name cleaned to nothing counts as no name
local function named(deps,s)s=deps.clean(s);if s~="" then return s end end
local function squad(src,deps,c,counts)
 local m,team,party=src.m,src.team,src.party;local me=tostring(c.character)
 local roster=c.operative_roster or {};local rows={}
 if not next(roster)then roster={[me]={name=c.character_name,class=c.class,personal=true}}end
 local total=team and deps.Team.summary(team,nil,"total");local field="useful"
 -- another mod's save holds only some figures: one it lacks is left nil, and with anyone's useful damage unknown there is no share
 local other=m.imported~=nil and deps.Team.other_mod(m);local whole=not other or deps.Team.known(team,nil,field);local zero=not other and 0 or nil
 for id,p in pairs(roster)do id=tostring(id);local you=p.personal==true or id==me
  local pk=party and party.members and party.members[id];local kills=pk and pk.kills or {}
  local inc=you and counts.personal or counts.members and counts.members[id]and counts.members[id].counts or {}
  local dmg=team and deps.Team.summary(team,id,"total")[field]or 0;if other and not (team and team.members and team.members[id]and deps.Team.known(team,id,field))then dmg=nil end
  local r={id=id,you=you,left=p.left==true,name=named(deps,p.name)or "Unknown",class=deps.class_names[p.class]or p.class or "",arch=p.class,damage=dmg,
   kills=kills.total or zero,elites=kills.elite or not next(kills)and zero or nil,specials=kills.special or not next(kills)and zero or nil,downs=inc.downs or zero,deaths=inc.deaths or zero}
  -- your own row counts as This Mission does
  if you then local cats=m.kill_categories or {};r.kills=type(m.kills)=="number"and m.kills or r.kills;r.elites=cats.elite or r.elites;r.specials=cats.special or r.specials;if other and m.imported.from=="dopamine"then r.elites,r.specials=cats.elite,cats.special end end
  extras(src,r,id,you,kills,field,deps,other);support(src,r,id)
  -- the table's kinds bar is each kind's share of this player's damage, where the match kept it
  r.kind_damage=team and deps.Team.kinds(team,id,field)or nil
  if whole and dmg then r.share=total and total[field]>0 and dmg/total[field]or 0 end
  -- each down and death with its time and what did it, and who they picked up, for the hover on their Downs, Deaths and Revives
  local o=(src.origin or type(m.timing_origin)=="number"and m.timing_origin or 0)*1000;r.falls={}
  for _,e in ipairs(m.lethality_events or {})do if (you and e.personal==true)or (not you and e.victim~=nil and tostring(e.victim)==id)then local s=e.sources and e.sources[1]
   r.falls[#r.falls+1]={t=type(e.at)=="number"and math.max(0,(e.at-o)/1000)or nil,died_t=type(e.died_at)=="number"and math.max(0,(e.died_at-o)/1000)or nil,outcome=e.outcome,what=s and s.label and deps.enemy_label(s.label)or nil,n=#r.falls+1}end end
  -- untimed ones after the timed, in recorded order, as the End Screen card has them
  table.sort(r.falls,function(a,b)if (a.t==nil)~=(b.t==nil)then return b.t==nil end;if a.t and a.t~=b.t then return a.t<b.t end;return a.n<b.n end)
  for _,f in ipairs(r.falls)do f.n=nil end
  -- who they revived, as the Revives figure counts it: kept with it where the match has it, a bot among them; an older match has its
  -- pickups, less the ones freed after a respawn, which are Saves
  local key=you and me or id;local kept=m.support and m.support[key]and m.support[key].revived;local states=m.pickup_states and m.pickup_states[key]
  r.lifted={};for target,n in pairs(kept or m.pickup_pairs and m.pickup_pairs[key]or {})do local q=roster[target]or roster[tostring(target)]
   local state=not kept and states and states[target];if state then n=state.knocked_down or (state.hogtied and 0)or n end
   if n>0 then r.lifted[#r.lifted+1]={name=q and named(deps,q.name)or (tostring(target)==me and named(deps,c.character_name))or target=="bot"and "A bot"or "A teammate",n=n}end end
  table.sort(r.lifted,function(a,b)if a.n~=b.n then return a.n>b.n end;return a.name<b.name end)
  rows[#rows+1]=r
 end
 table.sort(rows,function(a,b)if a.you~=b.you then return a.you end;if a.left~=b.left then return b.left end;if a.damage~=b.damage then return (a.damage or -1)>(b.damage or -1)end;return a.id<b.id end)
 for i=#rows,5,-1 do rows[i]=nil end
 return S.finish_rows(rows)
end
-- src: m (the live or just finished mission), tracker (holds the history), team and party (the squad tables), basis, cache, origin, where its clock starts when the match holds none, and for a finished one final, exclude and backend, once the server has timed it.
function S.model(src,deps)
 local m=src.m;if not m or not m.context then return nil end
 local c=m.context;local counts=deps.incident_counts(m)or {}
 return {tm=this_mission(src,deps,c,counts),squad=squad(src,deps,c,counts)}
end
-- the seconds left to the best clear at a given clock, below 0 once past it, or nil when there is no best to chase
function S.record(tm,seconds)
 seconds=tm.clock_seconds or seconds
 if not tm.full or not tm.best_clear or not seconds or tm.final and not tm.won then return nil end
 return tm.best_clear-seconds
end
return S
