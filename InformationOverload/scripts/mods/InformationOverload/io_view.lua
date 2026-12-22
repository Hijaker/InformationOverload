-- Information Overload: the dashboard frame, its rail and the Overview page.
local mod=get_mod("information_overload")
require("scripts/ui/views/base_view")
local D=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_view_definitions")
local Overview=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_overview")
local Private=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/private_games")
local Patch=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/game_patch")
local Icons=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_icons")
local Intro=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_intro")
local Screens=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_page_screens")
local Move=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_move")
local Imported=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/imported_records")
local PAGES={}
for _,key in ipairs({"run","history","trends","records","weapons","classes","streaks","deaths","speed","dossier","team","friends","psyk","settings"})do PAGES[key]=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_page_"..key)end
PAGES.last=PAGES.run
local C,F=D.c,D.font
local DASH=Overview.dash
local View=class("InformationOverloadView","BaseView")
local NAMES={run="Match History",overview="Overview",last="Last Mission",history="Match History",trends="Trends",records="Records",weapons="Weapons",classes="Classes",
 streaks="Streaks",deaths="Deaths",speed="Speedrunning",dossier="Dossier",team="Team",friends="Friends",psyk="Psykhanium",scoreboard="Scoreboard",settings="Settings"}
local ORDER={"overview","last","history","trends","records","weapons","classes","streaks","deaths","speed","dossier","team","friends","psyk"}
-- Help sits next to the cog, so Data stays at the top under the credits
local PARTS={{"help","Help"},{"display","Display"},{"counting","Counting"},{"tracked","Tracked Players","friends"},{"data","Data"}}
local PART_NAMES={screens="Screens"};for _,p in ipairs(PARTS)do PART_NAMES[p[1]]=p[2]end;for _,s in ipairs(Screens.list)do PART_NAMES[s.id]=s.name end
local LOCKED,SEP,DIM=D.rgba(169,191,153,.3),D.rgba(60,78,57,.75),D.rgba(169,191,153,.55)
local CREDITS={{"HijaKer","Data, Records & Tracking"},{"LilyMods","Interface & Layout"}}
-- the tops of Settings' two groups, each under its heading
local GROUPS={{"base",10},{"rail",12},{"drawer",40},{"popup",70}}
-- a card that opens from anywhere on it glows gold on hover: a faint warm fill, a gold edge and rings fading outward
local GLOW,CARD_HV={.45,.22,.1},{bg=D.rgba(221,183,99,.06),edge=C.gold,glow=C.gold}
local pressed,down=D.pressed,D.down
-- the tutorial's Skip: held, its fill runs gold across it; let go early, it drains over SKIP_DRAIN and reads Hold for SKIP_HINT
local SKIP,SKIP_HOLD,SKIP_DRAIN,SKIP_HINT,SKIP_FILL,SKIP_TIP=Intro.SKIP,Intro.SKIP_HOLD,.15,1.2,D.rgba(221,183,99,.4),{"Hold To Skip The Tutorial"}
local function get(k)return mod:get(k)end
function View:init(settings,context)
 View.super.init(self,{scenegraph_definition=D.scenegraph(),widget_definitions={io_hover_a=D.hover_definition(),io_hover_b=D.hover_definition()}},settings,context)
 self._pass_draw,self._pass_input,self._allow_close_hotkey=false,false,false
 self.page="overview";self.stack={};self.layers={};self.hits={};self.part="screens"
 -- a tap of the key in a mission opens the panel without the intro
 self.io_tap=context and context.io_tap
 -- the End Screen's Full History opens on its mission
 self.io_run=context and context.io_run
end
function View:on_enter()
 View.super.on_enter(self)
 -- the tidy of older saves waits while the panel is open, as each of its steps lets go of the match the page reads
 mod.io_view_open=true;self._gone=nil
 -- a scoreboard tapped on goes off once the panel opens
 local sb=mod.io_scoreboard;if sb and sb.state then sb.state.on=nil end
 self.io_key_armed=nil;self.pinned=mod:get("rail_pinned")==true;self.rail_mode=nil;self.rows=nil;self.leaving=nil;self.swap_t0=nil;self.io_bar_drag=nil;self.io_slide=nil;self.io_paint=nil
 self.page="overview";self.stack={};self.io_steps=nil;self.io_psyk_deleting=nil;self.io_hist_deleting=nil;self.io_hist_del=nil;self.dd=nil;self.drawer=self.pinned;self.drawer_t0=nil;self.drawer_k=nil;self.scope=nil;self._said=nil
 -- a mission opened from the End Screen sits on Match History, so Back and right click have somewhere to go
 if self.io_run then self.page="run";self.stack={"history"};self.io_params={run=self.io_run};self.io_tab=nil;self.io_run=nil end
 -- the first open plays the intro instead of the page, unless a tap in a mission opened it
 self.intro=mod:get("intro_seen")~=true and not self.io_tap and not mod.io_intro_broken and Intro.new()or nil
 -- saved data that would not open stops all saving: once a session the cog says so and shows Make Report and Send Report,
 -- which glow until each is used
 if mod.io_recording_off and not mod.io_collectors and not mod.io_recording_off_told then mod.io_recording_off_told=true;mod.io_notify("Recording is off, so no matches are saved. Settings › Data says why.")end
 local st=mod.io_storage
 if not self.intro and not self.io_tap and st and st.unavailable and not mod.io_saving_off_told then mod.io_saving_off_told=true
  self.intro=Intro.saving_off();mod.io_report_glow={["Make Report"]=true,["Send Report"]=true}
 -- saved files left out on load: said the same way, once a session
 elseif not self.intro and not self.io_tap and st and st.left_out and #st.left_out>0 and not mod.io_left_out_told then mod.io_left_out_told=true
  self.intro=Intro.saving_off(true);mod.io_report_glow={["Make Report"]=true,["Send Report"]=true}
 -- a player updating who saw the intro before gets the 1.2 Catch-up once, on an open with nothing else to say first
 elseif not self.intro and mod:get("intro_seen")==true and mod:get(Intro.CATCHUP_SEEN)~=true and not self.io_tap and not mod.io_intro_broken then self.intro=Intro.new_catchup()
 end
 self:_refresh()
end
function View:on_exit()
 -- a popup I/O drew goes with the panel, as Cancel, and so does a Power DI import still waiting to ask
 self._gone=true;local modal=self.io_modal;if modal then pcall(modal.back,modal,self);self.io_modal=nil end
 if mod.io_powerdi_leave then pcall(mod.io_powerdi_leave)end
 self.layers={};self.hits={};self.model=nil;self.rows=nil;self.leaving=nil;self.intro=nil;self.io_flash=nil;self.io_slide_box=nil;self.io_tip=nil;self._lit=nil;self.io_bar_drag=nil;self.io_slide=nil;self.io_paint=nil;self._skip_t=nil;self._skip_off=nil;self._skip_w=nil;self._skip_fill=nil;mod.io_view_open=nil
 if mod.io_storage and mod.io_storage.release_details then mod.io_storage:release_details()end
 if mod.io_release_talent_art then mod.io_release_talent_art()end
 if View.super.on_exit then View.super.on_exit(self)end
end
function View:_tracker()
 local api=mod.io_api;if not api then return end
 return api.dashboard_tracker and api.dashboard_tracker()or api.tracker and api.tracker()
end
function View:_revision()
 local tracker=self:_tracker();local data=tracker and tracker.data or {}
 -- SoloPlay's history too, which Match History lists under Private
 local solo=mod.io_solo_history and mod.io_solo_history();local sd=solo and solo~=tracker and solo.data
 return tostring(data.run_sequence)..":"..tostring(data.history_policy_revision)..":"..tostring(data.friend_tracking_revision)..":"..tostring(tracker and tracker.data)..":"..tostring(mod.io_times_revision)
  ..(sd and ":"..tostring(sd)..":"..tostring(sd.run_sequence)..":"..#(sd.run_history or {})or "")
end
-- what the Overview model is built from besides the history: the mode and patch, two display options, the two switches that move matches
-- between modes and in and out of the bests, and the history's revision
function View:_inputs()
 local s=self.scope or {};local o=mod.io_display_options and mod.io_display_options()or {}
 return table.concat({tostring(s.mode),tostring(s.patch),tostring(s.all_patches),tostring(o.favorite_class),tostring(o.boss_map_timing),tostring(Private.on()),tostring(Imported.on()),self:_revision()},"|")
end
-- the Overview model, the last one built kept on mod with its history and used again while nothing it is built from has changed; a mission
-- under way or a change not yet saved can alter the figures under the same numbers, so then it is always built
function View:_overview_model(tracker)
 local data=tracker.data;if not data or tracker.mission or tracker.dirty then return Overview.build(tracker,self.scope)end
 local kept=mod.io_overview_kept or setmetatable({},{__mode="k"});mod.io_overview_kept=kept
 local key=self:_inputs().."|"..tostring(tracker.saves);local k=kept[data]
 if not k or k.key~=key then k={key=key,model=Overview.build(tracker,self.scope)};kept[data]=k end
 return k.model
end
function View:_refresh()
 local tracker=self:_tracker();self.model=nil;self.rev=self:_revision()
 if tracker then
  if not self.scope then self.scope=Overview.defaults(tracker)end
  if self.scope.mode=="private"and Private.on()then local d=Overview.defaults(tracker);self.scope.mode=d.mode;self.scope.diff=d.diff end
  local ok,result=pcall(self._overview_model,self,tracker)
  -- said once, as a page's error is, since a refresh comes with every pick and every mission saved
  if ok then self.model=result elseif D.once(self,"overview|"..tostring(result))then mod:error("%s",tostring(result))end
  -- a Difficulty whose last match is gone goes back to All, so no filter stays on out of sight
  local function left(v,list)if v==nil or v=="all"or not list then return v end;for _,d in ipairs(list)do if d.value==v then return v end end;return "all"end
  local m,s=self.model,self.scope;if m then s.diff=left(s.diff,m.diffs);if s.ldiff and left(s.ldiff,m.listed and m.listed.diffs)=="all"then s.ldiff=nil end;if m.private then s.pdiff=left(s.pdiff,m.private.diffs)end end
 end
 self:_render()
end
function View:_w(text,size,font)
 text=tostring(text):gsub("{#[^}]*}","")
 local ok,w,_,_,caret=pcall(self._text_size,self,text,{font_type=font or F.body,font_size=size},{2000,200},true)
 if ok and type(w)=="number"and w>0 then return D.advance(w,caret)end
 return #text*size*.52
end
-- text cut to a width with an ellipsis, a whole character at a time
function View:_fit(text,size,w,font)return D.fit(self,text,size,w,font)end
-- a stack entry is the page left, and for a mission which mission it was and its tab, Last Mission its tab, so Back shows it again as it was left
local function page_of(e)return type(e)=="table"and e.page or e end
function View:_push()
 local e=self.page;if e=="run"then e={page="run",run=self.io_params and self.io_params.run,tab=self.io_tab}elseif e=="last"then e={page="last",tab=self.io_tab}end
 self.stack[#self.stack+1]=e;if #self.stack>60 then table.remove(self.stack,1)end
end
function View:_go(page)
 if page==self.page then return end
 self:_push();self.page=page;self.io_fwd=nil
end
-- missions deleted leave the stack and the steps behind and ahead; tidy also drops what that leaves as two of one page in a row, or the
-- page this is or, named, the page about to be landed on, each a Back that would do nothing
function View:_forget_runs(ids,tidy)
 local land=tidy==true and self.page or tidy
 local keep={};for _,e in ipairs(self.stack or {})do local p=page_of(e)
  if not (type(e)=="table"and e.run~=nil and ids[e.run])and not (tidy and p~="run"and p==page_of(keep[#keep]))then keep[#keep+1]=e end end
 while land and #keep>0 and page_of(keep[#keep])==land and land~="run"do keep[#keep]=nil end
 self.stack=keep
 for _,l in ipairs({self.io_steps or {},self.io_fwd or {}})do for i=#l,1,-1 do local r=l[i].v["@run"];if (l[i].page=="run"or l[i].v["@from"]=="run")and r~=nil and ids[r]then table.remove(l,i)end end end
end
function View:_open_run(id)D.open_run(self,id)end
-- a step back keeps what it left so the forward side button can undo it: the page and the plain values the page keeps on the view
-- a value kept only for drawing or for a moment goes off the io_ prefix, as _said is; these are the older ones still on it
local SNAP_SKIP={io_crumbs_page=true,io_crumbs_drawn=true,io_tap=true,io_move=true,io_sel=true,io_mtab=true,io_reset_ask=true,io_dirty=true,io_bench_at=true,io_hkey=true,io_key_armed=true,io_set_part=true}
local function snappable(k,v)return type(k)=="string"and k:sub(1,3)=="io_"and not SNAP_SKIP[k]and (type(v)=="string"or type(v)=="number"or type(v)=="boolean")end
-- on a mission, or in Settings over one, which mission it is is kept too, as a step back to a mission must show that mission
function View:_snap()local v={};for k,x in pairs(self)do if snappable(k,x)then v[k]=x end end;if self.page=="run"or self.page=="settings"and self.settings_from=="run"then v["@run"]=self.io_params and self.io_params.run end;if self.page=="settings"then v["@from"]=self.settings_from end;return {page=self.page,v=v}end
local function put_run(self,s)if s.v["@run"]~=nil then self.io_params=self.io_params or {};self.io_params.run=s.v["@run"]end end
-- settings sits over the page it was opened from and never goes on the stack, so a step into or out of it moves the stack only between those pages
local function move(self,s,pop)
 local cur=self.page;local was=cur=="settings";if was then cur=self.settings_from or "overview";self.settings_from=nil end
 local to=s.page=="settings"and (s.v["@from"]or cur)or s.page
 if to~=cur then self.page=cur;local i=#self.stack;if pop and page_of(self.stack[i])==to then self.stack[i]=nil else self:_push()end end
 self.page=to;if s.page=="settings"then self.settings_from=to;self.page="settings";if not was then self.io_dropped=nil end end
end
local function same(a,b)if a.page~=b.page then return false end;for k,x in pairs(a.v)do if b.v[k]~=x then return false end end;for k in pairs(b.v)do if a.v[k]==nil then return false end end;return true end
-- every click that takes the panel somewhere new, a view inside a page included, leaves where it was for right click to step back to
function View:_came_from(s)if same(s,self:_snap())then return end;self.io_steps=self.io_steps or {};self.io_steps[#self.io_steps+1]=s;if #self.io_steps>30 then table.remove(self.io_steps,1)end end
-- the Delete popup's title, question and button for n matches, solo of them SoloPlay's, which no backup holds
function View:_delete_said(n,solo)local one=n==1
 local said=solo==n and (one and "Delete this SoloPlay match?"or "Delete these "..n.." SoloPlay matches?").."\n\nThis cannot be undone."
  or (one and "Delete this match"or "Delete these "..n.." matches").." and rebuild records and streaks from the remaining Match History?\n\nA backup is made first, which Restore Latest Backup uses to bring "..(one and "it"or "them").." back."..(solo>0 and " SoloPlay matches cannot be brought back."or "")
 local title=one and "Delete Match"or "Delete "..n.." Matches";return title,said,title
end
-- puts back what a step kept; pop takes its page off the stack when that is where it came from, as a step back does
function View:_restore(s,pop)
 move(self,s,pop)
 for k,x in pairs(self)do if snappable(k,x)and s.v[k]==nil then self[k]=nil end end
 for k,x in pairs(s.v)do if k:sub(1,1)~="@"then self[k]=x end end;put_run(self,s)
end
function View:_step_back()
 -- a step that would land where the panel already is gets skipped
 local cur=self:_snap();local s;repeat s=self.io_steps and table.remove(self.io_steps)until not s or not same(s,cur)
 if not s then return self:_back(true)end
 self:_remember(self:_snap());self:_restore(s,true)
end
function View:_remember(s)self.io_fwd=self.io_fwd or {};self.io_fwd[#self.io_fwd+1]=s;if #self.io_fwd>30 then table.remove(self.io_fwd,1)end end
function View:_forward()
 local s=self.io_fwd and table.remove(self.io_fwd);if not s then return end
 local cur=self:_snap();self.io_steps=self.io_steps or {};self.io_steps[#self.io_steps+1]=cur
 self:_restore(s)
end
-- a page that opens something inside itself names its way up in its crumbs, and the Back button takes that step before leaving the page; right click always goes back to the page before
-- the crumbs kept from the last render count only while that page is still the one showing
function View:_trail_list()return self.io_crumbs or self.io_crumbs_page==self.page and self.io_crumbs_shown or {}end
function View:_up()local list=self:_trail_list();for i=#list-1,1,-1 do if list[i][2]then return list[i][2]end end end
-- the crumbs' names in one string, to see whether a step up changed them
local function trail(self)local t={};for _,c in ipairs(self:_trail_list())do t[#t+1]=c[1]end;return table.concat(t,"|")end
function View:_back(page_only)
 -- in Settings, Back from any part goes to Screens first, and from Screens closes Settings
 if self.page=="settings"then if not page_only and (self.part or "screens")~="screens"then self.part="screens";return end;return self:_close_settings()end
 local snap=self:_snap()
 -- every page names its way up even at its own start, so a step that changes nothing leaves the page instead
 local up=not page_only and self:_up()
 if up then local before=trail(self);up();self:_render();if trail(self)~=before or not same(snap,self:_snap())then return self:_remember(snap)end end
 local e=table.remove(self.stack)
 if e then local page=page_of(e);self.page=page;if type(e)=="table"then if e.run~=nil then self.io_params=self.io_params or {};self.io_params.run=e.run end;self.io_tab=e.tab end;self:_remember(snap)end
end
-- a page picked from the bar opens at its start, unless Keep Your Place is on and it is another page; the page you are on always goes back to its start
-- Last Mission shares its tab with a match, so from the bar it opens on its own first tab, never the one left on another match
function View:_page_click(key)
 local same=self.page==key;if key=="last"and not same then self.io_tab=nil end;self:_go(key)
 -- a page drawn to its start here is not drawn again by the click that asked for it
 if same or mod:get("keep_page_place")~=true then self._top_drawn=self:_page_top()end
end
function View:_page_top()
 local page=self.page;self.scroll=self.scroll or {};self.scroll[page]=0;self:_render()
 -- true when the last thing done was a draw, so what shows is the page as it stands
 local drawn=true
 for _=1,8 do local up=self.io_crumbs and self:_up();if not up then break end
  local before=trail(self);up();drawn=false;if self.page~=page then break end;self:_render();drawn=true;if trail(self)==before then break end
 end
 return drawn
end
function View:_open_settings()if self.page~="settings"then self.settings_from=self.page;self.page="settings";self.io_dropped=nil end end
function View:_leave_settings()self.page=self.settings_from or "overview";self.settings_from=nil end
-- every way out of Settings during the first open ends the intro as the cog does; leaving Settings ends the saving-off message too
function View:_close_settings()
 local intro=self.intro;if intro and intro.first then local ok,err=pcall(intro.done,intro);if ok then return end;self:_intro_broken(err)
 elseif intro and intro.saveoff and intro.phase=="screens"then local ok,err=pcall(intro.stop,intro);if not ok then self:_intro_broken(err)end;if self.page~="settings"then return end end
 self:_leave_settings()
end
-- whether Match History has a match to list, and so draws its Mode dropdown; the page and the intro's tour both ask this
function View:_history_listed()return D.history_listed(self)end
function View:_intro_broken(err)
 mod.io_intro_broken=true;self.intro=nil;self.io_dirty=true;mod:error("I/O intro: %s",tostring(err))
end
function View:_skip_shown()local intro=self.intro;if not intro then return false end;local ok,r=pcall(intro.skippable,intro);return ok and r==true end
-- a full hold on Skip ends the tutorial and lets the cog go, as finishing and closing Settings would
function View:_skip_intro()
 local intro=self.intro;self._skip_t=nil;self._skip_off=nil
 local ok,err=pcall(intro.skip_all,intro);self.intro=nil
 if not ok then return self:_intro_broken(err)end;self.io_dirty=true
end
function View:_draw_skip(t,renderer)
 local UIWidget=require("scripts/managers/ui/ui_widget")
 local x,y,w,h=SKIP[1],SKIP[2],SKIP[3],SKIP[4];local off=self._skip_off
 local label=off and t-off[1]<SKIP_HINT and "Hold"or "Skip";local key=label..tostring(self._skip_on==true)
 local b=self._skip_w
 if not b or b.key~=key then if b then self:_drop({b})end
  local cv=D.canvas();self:_ctl(cv,nil,x,y,w,h,nil,{open=self._skip_on});cv:text(label,x,y,w,h,16,C.value,"center")
  local under,over=cv:widgets("io_skip",90);b={key=key,under=under,over=over};self._skip_w=b
 end
 UIWidget.draw(b.under,renderer);UIWidget.draw(b.over,renderer)
 local f=self._skip_t and math.min(1,(t-self._skip_t)/SKIP_HOLD)or off and off[2]*(1-(t-off[1])/SKIP_DRAIN)or 0
 if f>0 then local fw=self._skip_fill
  if not fw then local cv=D.canvas();cv.z=6;cv:rect(x+1,y+1,w-2,h-2,SKIP_FILL);fw=cv:widgets("io_skip_fill",90);self._skip_fill=fw end
  for _,st in pairs(fw.style)do if type(st)=="table"and st.size then st.size[1]=(w-2)*f end end;UIWidget.draw(fw,renderer)
 end
end
function View:_rail()
 local entries={};local intro=self.intro
 if self.page=="settings"then
  -- Settings stacks up from the cog, which stays in its place lit as the selected slot and closes Settings; Screens heads the bar, and the pin sits above the bar on its own.
  -- the intro leaves Close Settings unlit until its cog goes home, and while its highlight slides no row is selected
  local slide=intro and intro.slide
  -- while the tutorial tours Settings, Close Settings is greyed and does nothing; Skip, held, at the foot is the way out
  local touring=intro and intro.phase=="screens"and not intro.tour_done
  entries[1]={key="settings",label="Close Settings",top=788,sel=not (intro and intro.phase~="over"and not intro.tour_done),away=intro and intro.away,dim=touring or nil,fn=function()if not touring then self:_close_settings()end end}
  for i,p in ipairs(PARTS)do local id=p[1];entries[#entries+1]={key=id,icon=p[3],label=p[2],top=788-i*44,sel=not slide and self.part==id,fn=function()self.part=id end}end
  entries[#entries+1]={key="screens",label="Screens",top=68,sel=not slide and self.part=="screens",fn=function()self.part="screens"end}
  entries[#entries+1]={sep=true,top=114}
  -- each screen's tab stays locked until the screen is turned on in Screens
  for i,s in ipairs(Screens.list)do local id=s.id;local open=Screens.on(id)
   entries[#entries+1]={key=id,icon=s.icon,label=s.name,top=120+(i-1)*44,sel=self.part==id,locked=not open,
    fn=function()if not open then self.io_nope={id,self.now or 0};return true end;self.part=id end}
  end
  return entries
 end
 for _,key in ipairs(ORDER)do
  do
   entries[#entries+1]={key=key,label=NAMES[key],top=68+#entries*44,sel=self.page==key or key=="history"and self.page=="run",fn=function()self:_page_click(key)end}
  end
 end
 entries[#entries+1]={key="settings",label="Settings",top=788,lit=intro and intro.lit_slot,away=intro and intro.away,fn=function()self:_open_settings()end}
 return entries
end
local LIT_RINGS={D.rgba(221,183,99,.22),D.rgba(221,183,99,.1)}
-- a control the tutorial names: a gold edge and two rings fading outward
local function lit(cv,x,y,w,h)local z=cv.z;cv.z=6;cv:edges(x,y,w,h,1,C.gold);cv:edges(x-3,y-3,w+6,h+6,3,LIT_RINGS[1]);cv:edges(x-7,y-7,w+14,h+14,4,LIT_RINGS[2]);cv.z=z end
function View:_ctl(cv,g,x,y,w,h,fn,opt)
 opt=opt or {};local k=opt.dis and .38 or 1
 cv.z=4;cv:rect(x,y,w,h,opt.sel and C.fill_s or opt.open and C.fill_h or C.fill,false,k)
 cv.z=5;cv:edges(x,y,w,h,1,opt.sel and C.sel or opt.open and C.hover or C.frame,false,k);cv:corners(x-1,y-1,w+2,h+2,opt.sel and C.gold or C.corner,false,k)
 -- the selected tab glows on the page a tutorial step names; only a real tab, marked opt.tab
 local lg=opt.sel and opt.tab and self.intro and self.intro.glow;if lg and lg.id=="tab"and lg.page==self.page then lit(cv,x,y,w,h)end
 local hit;if fn and not opt.dis then hit=self:_hit(g,x,y,w,h,fn,opt.hv or (not opt.sel and {bg=C.fill_h,edge=C.hover})or nil,opt.rail,opt.tip)end
 return k,hit
end
-- a closed dropdown under the pointer steps through its choices with the wheel, up to the one above, down to the one below, coming round at either end;
-- one drawn on a sheet that scrolls leaves the wheel to the sheet
function View:_wheel(hit,options,pick,current)
 if not (hit and pick)then return end
 hit.on_sheet=self.sheet~=nil
 hit.wheel=function(d)local list,at={},nil
  for _,o in ipairs(options or {})do if o.value~=nil and not o.h and not o.dis then list[#list+1]=o;if o.value==(o.current~=nil and o.current or current)then at=#list end end end
  -- past the last choice it comes round to the first, and before the first round to the last
  local n=at and #list>1 and list[(at-1+d)%#list+1];if n then pick(n.value);return true end end
end
-- tip is a list of lines shown while the pointer rests on the area, or a function of the pointer in page coordinates giving them
-- key names an area the page draws differently while the pointer is on it; the page redraws when that changes
function View:_hit(g,x,y,w,h,fn,hv,rail,tip,key)
 local sc=g=="base"and self.sheet;if sc then y=y+sc.dy;if y<sc.y0 then h=h-(sc.y0-y);y=sc.y0 end;if y+h>sc.y1 then h=sc.y1-y end;if h<=0 then return end end
 local hits=self.hits;local hit={g=g,x=x,y=y,w=w,h=h,fn=fn,hv=hv,rail=rail,tip=tip,key=key,dy=sc and sc.dy or 0};hits[#hits+1]=hit;return hit
end
-- a popup's panel, which takes a click anywhere on it so none falls through to what lies under it
function View:_panel(popup,x,y,w,h)popup.z=1;popup:rect(x,y,w,h,C.pop);popup.z=2;popup:edges(x,y,w,h,1,C.hover);self:_hit("popup",x,y,w,h,function()return true end)end
-- an area that only shows a tip; give a clickable area its tip through _hit instead, as this one sits over it
function View:_tip(g,x,y,w,h,lines)self:_hit(g,x,y,w,h,nil,nil,nil,lines)end
-- a tip as the mockup draws it: the first line a gold heading, an empty line a gap, and what follows ": " or " - " picked out
local function tip_split(l)local a,b=l:find(": ",1,true),l:find(" - ",1,true);if b and (not a or b<a)then return l:sub(1,b-1).." · ",l:sub(b+3)end;if a then return l:sub(1,a+1),l:sub(a+2)end end
local function tip_key(lines)local t={};for i,l in ipairs(lines)do t[i]=tostring(l)end;return table.concat(t,"\n")end
-- words laid into rows no wider than w, the first row w1
local function tip_wrap(self,s,size,w1,w,measure)local rows,cur,lim={},nil,w1
 for word in s:gmatch("%S+")do local try=cur and cur.." "..word or word
  if cur and measure(try,size)>lim then rows[#rows+1]=cur;cur=word;lim=w else cur=try end
 end
 rows[#rows+1]=cur or "";return rows
end
function View:_tip_build(lines)
 -- some screens draw text a little wider than it measures, and a box too narrow for its text wraps it over the next line, so the
 -- tip is laid out a tenth wider than measured and each line drawn in a box with room to spare
 local function mw(t,size)return self:_w(t,size)*1.1 end;local ROOM=200
 -- the game measures a label without its trailing space, so the gap before its value is added here
 local function lw(t,size)return mw((t:gsub("%s+$","")),size)+math.ceil(size*.35)end
 local rows,w,h={},0,10
 for i,l in ipairs(lines)do l=tostring(l)
  if l==""then rows[#rows+1]=false
  elseif i==1 then rows[#rows+1]={l,nil,16,C.gold,23};w=math.max(w,mw(l,16))
  else local k,v=tip_split(l);rows[#rows+1]={k or l,v,14,C.label,20};w=math.max(w,(v and lw(k,14)or mw(l,14))+(v and mw(v,14)or 0))end
 end
 w=math.min(460,math.ceil(w)+28);local cw=w-28
 local cv=D.canvas()
 -- a line too long for the box wraps, a value carrying on under its label
 for i,r in ipairs(rows)do
  if not r then h=h+6 else local s,v,size,c,lh=r[1],r[2],r[3],r[4],r[5];local kw=v and lw(s,size);local x,first,cc,body=14,cw,c
   if v and (kw+mw(v,size)<=cw or kw<cw*.6)then cv:text(s,14,h,kw+ROOM,lh,size,c);x,first,cc,body=14+kw,cw-kw,C.value,v else body=v and s..v or s end
   for j,t in ipairs(tip_wrap(self,body,size,first,cw,mw))do local tw=j==1 and first or cw;cv:text(self:_fit(t,size,tw),j==1 and x or 14,h,tw+ROOM,lh,size,cc);h=h+lh end
   if i==1 then h=h+4 end
  end
 end
 h=h+10;cv.z=0;cv:rect(0,0,w,h,C.tip);cv.z=1;cv:edges(0,0,w,h,1,C.hover)
 local under,over=cv:widgets("io_tip",100);return {under=under,over=over,w=w,h=h}
end
-- built once per set of lines and only moved after; a tip that fails to build stays hidden until the lines change
function View:_tip_at(hit,x,y)
 local tip,lines=self.io_tip,hit and not self.dd and x and hit.tip
 if type(lines)=="function"then lines=lines(x,y-(hit.dy or 0))end
 if type(lines)~="table"or #lines==0 then if tip then tip.on=false end;return end
 if not tip or tip.lines~=lines then local key=tip_key(lines)
  if not tip or tip.key~=key then local ok,made=pcall(lines.build or self._tip_build,self,lines)
   if not ok then mod:error("I/O tip: %s",tostring(made));made={broken=true}end;made.key=key;if tip then self:_drop({tip})end;tip=made;self.io_tip=tip
  end
  tip.lines=lines
 end
 if tip.broken then tip.on=false;return end
 tip.x,tip.y=math.min(math.max(x+28,20),1290-tip.w),math.min(math.max(y+12,20),830-tip.h);tip.on=true
 for _,wd in pairs({tip.under,tip.over})do wd.offset[1],wd.offset[2]=tip.x,tip.y end
end
-- a box inside a card that scrolls on its own: the wheel anywhere over it moves it, what passes its edges is cut, and a thin bar shows where it is
function View:_scroll_box(cv,st,key,x,y,w,h,full,draw,bar_x)
 local max=math.max(0,full-h);local off=math.max(0,math.min(st[key]or 0,max));st[key]=off
 local outer,sheet=cv.sc,self.sheet;local dy=outer and outer.dy or 0
 local inner={dy=dy-off,y0=y+dy,y1=y+h+dy,max=0}
 if outer then inner.y0=math.max(inner.y0,outer.y0);inner.y1=math.min(inner.y1,outer.y1)end
 local function wheel(d)local new=math.max(0,math.min(max,off+d*60));if new~=off then st[key]=new;self.io_dirty=true end;return false end
 local function hit(...)local h=self:_hit(...);if h then h.wheel=wheel end;return h end
 hit("base",x,y,w,h);local hits=self.hits;local n=#hits
 cv.sc,self.sheet=inner,inner;draw(hit,off);cv.sc,self.sheet=outer,sheet
 for i=n+1,#hits do local t=hits[i];if t.g=="base"and not t.wheel then t.wheel=wheel end end
 if max>0 then local th=math.max(20,h*h/full);local bx=bar_x or x+w-3
  cv.z=6;cv:rect(bx,y,3,h,C.line);cv:rect(bx,y+(h-th)*off/max,3,th,C.hover)
 end
end
-- pages call these round the part that scrolls; the wheel moves it
function View:_sheet(cv,y0)self.scroll=self.scroll or {};local at=self.scroll[self.page]or 0;cv:scroll(-at,y0-2,D.bottom);self.sheet=cv.sc end
function View:_sheet_end(cv)
 local sc=self.sheet;if not sc then return end;self.sheet=nil;local bottom=cv:unscroll()
 local view_h=sc.y1-sc.y0;local max=math.max(0,bottom+10-sc.y0-view_h);self.scroll_max=max;self.sheet_span={sc.y0,sc.y1}
 -- a page that got shorter, such as one row opened from far down a list, must not stay scrolled past its end
 local scroll=self.scroll or {};if (scroll[self.page]or 0)>max then scroll[self.page]=max;self.io_dirty=true end
 -- the bar can be taken anywhere down the panel's right edge, and widens while the pointer is on it or it is held
 if max>0 then local at=-sc.dy;local th=math.max(40,view_h*view_h/(view_h+max));local ty=sc.y0+(view_h-th)*at/max
  local held,on=self.io_bar_drag,self.io_hkey=="io_bar";local x,w=1299,3;if held or on then x,w=1298,5 end
  cv.z=6;cv:rect(x,sc.y0,w,view_h,C.line);cv:rect(x,ty,w,th,held and C.gold or on and C.label or C.hover)
  self.io_bar={y0=sc.y0,h=view_h,ty=ty,th=th,max=max}
  self:_hit("base",1290,sc.y0,16,view_h,function()self.io_bar_drag={page=self.page};return true end,nil,nil,nil,"io_bar")
 end
end
-- the safe lookup: before the game has connected, the plain one asks the network for an id it has not got and the game crashes
-- the class's symbol from the game's font: its picture is a material that goes with the package of whichever game screen loaded it
local function class_glyph()local pm=Managers.player;local pl=pm and pm.local_player_safe and pm:local_player_safe(1);local pr=pl and pl:profile();local ok,U=pcall(require,"scripts/settings/ui/ui_settings")
 local g=ok and type(U)=="table"and U.archetype_font_icon and pr and pr.archetype and U.archetype_font_icon[pr.archetype.name];return type(g)=="string"and g~=""and g or nil end
function View:_icon(cv,key,x,y,c)
 if key=="classes"then local g=class_glyph();if g then return cv:text(g,x-10,y-6,40,32,22,c,"center")end end
 -- I/O's logo, on Settings, fills its square 15% more than the other icons, about the same middle
 if key=="settings"then return cv:icon(Icons.settings,x-1.5,y-1.5,c,nil,23)end
 if Icons[key]then return cv:icon(Icons[key],x,y,c)end
 local path=D.icons[key]
 if path and (not D.icon_held(path)or mod.io_icons_ready and mod.io_icons_ready())then cv:texture(path,x,y,20,20,c,true)end
end
-- Rows are cut to the inside of the bar's frame, so a swap scrolls them under its edges; text and textures can't be cut, so they fade out just before.
local TOP,BOTTOM=64,832
-- The names open leftward out of the bar's edge, cx, which runs left as they slide: a rect is cut at it, and text or a texture shows once it is
-- wholly past it. The widgets are moved to it as they are drawn, so the slide draws no page again.
local function place_row(wd,dy,cx)
 if wd.io_dy==dy and wd.io_cx==cx then return end;wd.io_dy,wd.io_cx=dy,cx
 for _,p in ipairs(wd.io_passes)do local st,y,h,a,x,w=p[1],p[2]+dy,p[3],p[4],p[5],p[6]
  if a then local b0,b1=y,y+h;if st.text_color then b0,b1=y+h/2-8,y+h/2+8 end
   st.offset[2]=y;(st.text_color or st.color)[1]=cx and x<cx and 0 or math.floor(a*math.max(0,math.min(1,math.min(b0-TOP,BOTTOM-b1)/10))+.5)
  else local y0,y1=math.max(y,TOP),math.min(y+h,BOTTOM);st.offset[2]=y0;st.size[2]=math.max(0,y1-y0)
   local x0=cx and x<cx and cx or x;st.offset[1]=x0;st.size[1]=math.max(0,w-(x0-x))end
 end
end
-- the names' own panel, which no swap scrolls, is cut at the same edge
local function wipe(wd,cx)
 if not wd or wd.io_cx==cx then return end;wd.io_cx=cx
 local list=wd.io_wipe
 if not list then list={};wd.io_wipe=list
  for _,st in pairs(wd.style)do if type(st)=="table"and st.offset and st.size then local c=st.text_color or st.scale_to_material and st.color;list[#list+1]={st,st.offset[1],st.size[1],c,c and c[1]}end end
 end
 for _,p in ipairs(list)do local st,x,w,c=p[1],p[2],p[3],p[4]
  if c then c[1]=cx and x<cx and 0 or p[5]else local x0=cx and x<cx and cx or x;st.offset[1]=x0;st.size[1]=math.max(0,w-(x0-x))end
 end
end
local function clip(wd)
 if not wd then return end;local list={}
 for _,st in pairs(wd.style)do
  if type(st)=="table"and st.offset and st.size then local c=st.text_color or st.scale_to_material and st.color;list[#list+1]={st,st.offset[2],st.size[2],c and c[1],st.offset[1],st.size[1]}end
 end
 wd.io_passes=list;wd.io_dy=nil;wd.io_cx=nil;place_row(wd,0);return wd
end
local function clipped(a,b)return clip(a),clip(b)end
local function kept(wd)if wd then place_row(wd,0)end;return wd end
-- every texture pass takes a material of its own, so the layers and bar rows a draw replaces are let go with them rather than left to pile up until the panel closes
local DROP={"under","over","ru","ro","du","dov"}
function View:_drop(layers,keep)
 local r=self._ui_renderer;if not r then return end;local UIWidget=require("scripts/managers/ui/ui_widget")
 for _,l in ipairs(layers or {})do for _,k in ipairs(DROP)do if l[k]and not (keep and keep[l[k]])then pcall(UIWidget.destroy,r,l[k])end end end
end
function View:_render()
 if self.io_move then return self:_render_move()end
 self.hits={};self.sheet=nil;self.scroll_max=0;self.sheet_span=nil;self.io_bar=nil;local base,rail,drawer,popup=D.canvas(),D.canvas(),D.canvas(),D.canvas()
 local settings=self.page=="settings"
 -- until the cog reaches Screens the intro has the panel to itself
 local intro=self.intro;local shell=intro and intro:shell()
 -- Swapping between the page bar and the settings bar keeps the old bar's rows to scroll away.
 local was=self.rows
 -- a row drawn as it was last time keeps last time's widgets, unless the bar swapped or the screen's size or scale changed
 local res=RESOLUTION_LOOKUP or {};local at=tostring(res.width).."x"..tostring(res.height).."@"..tostring(res.scale).."/"..tostring(self._render_scale)
 local reuse=self.rail_mode==settings and self.rows_at==at and was or nil;self.rows_at=at
 if self.rail_mode~=nil and self.rail_mode~=settings then self:_drop(self.leaving);self.leaving=self.rows;self.swap_t0=self.now;self.swap_dir=settings and 1 or -1 end
 self.rail_mode=settings
 base.z=0;base:rect(-1300,-1110,3920,3080,C.dim)
 -- while I/O talks there is no bar; it appears as the cog flies down to sit in it
 local talk=intro and intro.phase=="talk";local entries=talk and {}or self:_rail();local span={math.huge,0};self.rail_span=span
 if not talk then rail:panel(16,62,56,772,nil,self.drawer and "r"or nil)end;base:panel(84,62,1222,772)
 if not talk then drawer:panel(-216,62,232,772,{right=true},"l")end
 -- each row is its own widget so a swap can scroll the rows inside the bar
 local rows={}
 for i,e in ipairs(entries)do span[1]=math.min(span[1],e.top);span[2]=math.max(span[2],e.top+40)
  local ik=e.icon or e.key;local hv=(e.locked or e.dim)and {}or nil
  local rk=e.sep and "sep|"..e.top or table.concat({e.key,ik,tostring(e.sel),tostring(e.lit),tostring(e.locked),tostring(e.dim),tostring(e.away),tostring(e.icon_only),tostring(e.label),tostring(e.sub),tostring(e.count),e.top,
   tostring(ik=="classes"and class_glyph()),tostring(not Icons[ik]and mod.io_icons_ready and mod.io_icons_ready())},"|")
  local dk=rk;local p=reuse and reuse[i];local row={y=e.top,h=40,key=e.key,rk=rk,dk=dk}
  local rc,dc
  if p and p.rk==rk then row.ru,row.ro=kept(p.ru),kept(p.ro)
   if not e.sep and e.fn then self:_hit("rail",22,e.top,44,40,e.fn,hv or (not e.sel and {bg=C.fill_h,edge=C.hover})or nil,i)end
  else rc=D.canvas()
   if e.sep then rc:rect(26,e.top,36,1,SEP)
   else
    self:_ctl(rc,"rail",22,e.top,44,40,e.fn,{sel=e.sel,rail=i,hv=hv})
    if not e.away then self:_icon(rc,ik,34,e.top+10,e.locked and LOCKED or e.dim and DIM or (e.sel or e.lit)and C.gold_hi or C.label)end
    if e.locked then rc:icon(Icons.lock,51,e.top+25,C.muted,nil,14)end
   end
  end
  if p and p.dk==dk then row.du,row.dov=kept(p.du),kept(p.dov)
   if not e.sep and not e.icon_only and e.fn then self:_hit("drawer",-208,e.top,216,40,e.fn,hv or (not e.sel and {bg=C.fill_h,edge=C.hover})or nil,i)end
  else dc=D.canvas()
   if not e.sep and not e.icon_only then
    self:_ctl(dc,"drawer",-208,e.top,216,40,e.fn,{sel=e.sel,rail=i,hv=hv})
    if e.sub then dc:text(e.label,-194,e.top+3,188,20,16,C.value);dc:text(e.sub,-194,e.top+21,188,16,13,C.muted,"left",F.medium)
    -- a screen turned off has its name greyed, as its icon is
    else dc:text(e.label,-194,e.top,e.count and 150 or 188,40,16,e.sel and C.gold_hi or (e.locked or e.dim)and C.muted or C.value)end
    if e.count then dc:text(e.count,-120,e.top,106,40,14,e.sel and C.gold_hi or C.muted,"right")end
   end
  end
  row.rc,row.dc=rc,dc;rows[#rows+1]=row
 end
 if settings then
  local function piece(y,h,draw)local dc=D.canvas();draw(dc);rows[#rows+1]={y=y,h=h,dc=dc}end
  -- the credits: each name in pale gold inside a short grey line, LilyMods under the screen tabs and HijaKer just above Data, its part in small
  -- capitals beside it, Interface under LilyMods and Data over HijaKer
  local cx,cw=-208,216;local foot=788-#PARTS*44-12;local top=62
  for _,e in ipairs(entries)do if e.top+40<=foot then top=math.max(top,e.top+40)end end
  local H,L=CREDITS[1],CREDITS[2];local lw=math.floor(cw*.78);local lx=cx+math.floor((cw-lw)/2)
  local function lined(dc,y,name)local tw=self:_w(name,15);local side=math.max(0,math.floor((lw-tw-16)/2))
   dc:rect(lx,y+10,side,1,C.frame,true);dc:rect(lx+lw-side,y+10,side,1,C.frame,true);dc:text(name,lx+side+8,y,tw+4,20,15,C.gold_hi,"left")end
  local function part(dc,y,str)dc:text(str:upper(),cx,y+1,cw,16,11,C.muted,"center",F.medium)end
  local ty=top+12;piece(ty,38,function(dc)lined(dc,ty,L[1]);part(dc,ty+22,L[2])end)
  local by=foot-38;piece(by,38,function(dc)part(dc,by,H[2]);lined(dc,by+18,H[1])end)
 end
 self:_ctl(base,"base",1258,20,34,34,function()Managers.ui:close_view(self.view_name,true)end)
 base:cross(1275,37,17,2,C.value)
 -- the pin keeps the names open between opens; in Settings only, above the bar on its own
 if settings and not shell then local on=self.pinned
  self:_ctl(base,"base",22,20,44,34,function()self.pinned=not on;mod:set("rail_pinned",self.pinned);return true end,{sel=on})
  self:_icon(base,"pin",34,27,on and C.gold_hi or C.label)
 end
 -- under the page at the right, the version alone, ending at the panel's right edge
 do local v="v"..tostring(mod.version or "");local w=self:_w(v,14);base:text(v,1304-w,838,w+2,17,14,C.muted,"left")end
 self.io_crumbs_shown,self.io_crumbs_page,self.io_crumbs=self.io_crumbs,self.io_crumbs_drawn,nil;self.io_crumbs_drawn=self.page
 if intro then self:_tip("base",SKIP[1],SKIP[2],SKIP[3],SKIP[4],function()return self:_skip_shown()and SKIP_TIP or nil end)end
 if not shell then
  local title=settings and "Settings"or self.page=="overview"and "Information Overload"or NAMES[self.page]or ""
  -- the page title sits level with Back and the close cross, its box centred on theirs
  base:text(title:upper(),442,15,800,44,32,C.gold,"right",F.title)
  D.picks={}
  local draw=self.page=="overview"and self._overview or PAGES[self.page]
  if draw then local ok,err=pcall(draw,self,base,popup,drawer);if not ok and D.once(self,self.page.."|"..tostring(err))then mod:error("I/O %s: %s",self.page,tostring(err))end end
  -- a page that threw inside its scrolled sheet leaves it open, which would clip Back and the crumbs away
  if self.sheet then self:_sheet_end(base)end
  -- Back is drawn after the page, so it knows the steps up the page has just named
  local can_back=settings or #self.stack>0 or self:_up()~=nil
  -- a click anywhere clears what forward would redo, except on Back itself, so several Backs can all be redone
  self.io_back_fn=self.io_back_fn or function()self:_back()end
  -- while the tutorial runs in Settings, Back is greyed and a click on it does nothing, not even move the tutorial on
  local held=intro and intro.phase=="screens";local k=self:_ctl(base,"base",100,20,110,34,self.io_back_fn,{dis=held or not can_back})
  if held then self:_hit("base",100,20,110,34,function()return true end,{})end
  base:chevron(112,34,"left",8,C.value,k);base:text("Back",130,20,70,34,16,C.value,"left",nil,k)
  self:_crumbs(base)
 end
 D.picks=nil
 local old=self.layers;self.layers={}
 for i,r in ipairs(rows)do
  if r.rc then r.ru,r.ro=clipped(r.rc:widgets("io_rail"..i,12))end
  if r.dc then r.du,r.dov=clipped(r.dc:widgets("io_name"..i,40))end;r.rc,r.dc=nil,nil
 end
 local keep;if reuse then keep={};for _,r in ipairs(rows)do for _,k in ipairs(DROP)do if r[k]then keep[r[k]]=true end end end end
 self.rows=rows;if was~=self.leaving then self:_drop(was,keep)end
 local cvs={base=base,rail=rail,drawer=drawer,popup=popup}
 for _,g in ipairs(GROUPS)do local cv=cvs[g[1]]
  local under,over=cv:widgets("io_"..g[1],g[2]);self.layers[#self.layers+1]={g=g[1],z=g[2],under=under,over=over}
 end
 self:_drop(old)
end
-- Move: the panel steps aside for io_move.lua's screen, where every box that shows is placed and sized.
function View:_screen()
 local k=self._render_scale or RESOLUTION_LOOKUP.scale or 1;local sw,sh=RESOLUTION_LOOKUP.width/k,RESOLUTION_LOOKUP.height/k
 local node=self._ui_scenegraph and self._ui_scenegraph.panel;local o=node and node.world_position
 return sw,sh,o and o[1]or (sw-D.panel_size[1])/2,o and o[2]or (sh-D.panel_size[2])/2
end
-- a fault on the Move screen is said once and leaves Move for the page under it, as a page's fault is said once
function View:_move_broke(err)
 pcall(Move.leave,self);self.io_move=nil
 if D.once(self,"move|"..tostring(err))then mod:error("I/O Move: %s",tostring(err))end
 return self:_refresh()
end
function View:_render_move()local ok,err=pcall(Move.render,self);if not ok then return self:_move_broke(err)end end
function View:_move_input(input,x,y)local ok,err=pcall(Move.input,self,input,x,y);if not ok then return self:_move_broke(err)end end
function View:_crumbs(cv)
 local list
 if self.page=="settings"then
  list={{"Settings",function()self.part="screens"end},{PART_NAMES[self.part]or "Screens"}}
 else list=self.io_crumbs or {{NAMES[self.page]or ""}}end
 local named={};for _,c in ipairs(list)do named[c[1]]=true end
 for _,m in ipairs(D.picks or {})do if named[m.s]then local g=C.gold;m.p.style.text_color={g[1],g[2],g[3],g[4]}end end
 local x=226
 for i,c in ipairs(list)do local last=i==#list;local w=self:_w(c[1],14)
  cv:text(c[1],x,20,w+6,34,14,last and C.gold or C.label)
  if not last then if c[2]then self:_hit("base",x,27,w,20,c[2],{under=C.value})end;x=x+w+8;cv:chevron(x,33,"right",8,C.muted);x=x+14 end
 end
end
function View:_card(cv,x,y,w,h,title,sub,jump,click)
 cv.z=4;cv:rect(x,y,w,h,C.card);cv.z=5;cv:edges(x,y,w,h,1,C.frame);cv:corners(x-1,y-1,w+2,h+2,C.corner)
 if click then self:_hit("base",x,y,w,h,click,CARD_HV)end
 local tw=self:_w(title,20);cv:text(title,x+36,y+11,tw+6,30,20,C.gold)
 if sub then cv:text(sub,x+46+tw,y+13,300,30,14,C.muted)end
 if jump then self:_jump(cv,x+8,y+15,jump)end
end
function View:_jump(cv,x,y,fn)
 cv.z=4;cv:rect(x,y,22,22,C.fill);cv.z=5;cv:edges(x,y,22,22,1,C.frame);cv:chevron(x+9,y+6,"right",8,C.value)
 self:_hit("base",x,y,22,22,fn,{bg=C.fill_s,edge=C.sel})
end
function View:_rows(cv,x,y,w,rows,jump)
 for i,r in ipairs(rows)do local ry=y+(i-1)*26
  if r[3]and jump then self:_jump(cv,x+8,ry+2,jump)end
  if not r.more then cv:text(r[1],x+36,ry,w-200,26,16,C.label)end;cv:text(r[2],x+w-313,ry,300,26,16,C.value,"right")
 end
end
-- with no pick it is drawn dimmed and does nothing
function View:_dropdown(base,popup,id,x,w,label,value,options,pick)
 -- the one a tutorial step names glows gold, as the rows it names in Settings do, or stays open with one option lit
 local g=self.intro and self.intro.glow;if not (g and g.page==self.page)then g=nil end
 if g and g.dd==id and pick then self.dd=id end
 local open=pick and self.dd==id
 local k,h=self:_ctl(base,"base",x,D.top,w,34,function()self.dd=not open and id or nil end,{open=open,dis=not pick});self:_wheel(h,options,pick)
 if g and g.id==id then lit(base,x,D.top,w,34)end
 local lw=self:_w(label,16);base:text(label,x+12,D.top,lw+4,34,16,C.label,nil,nil,k);base:text(self:_fit(value,16,w-lw-56),x+20+lw,D.top,w-lw-56,34,16,C.value,nil,nil,k)
 base:chevron(x+w-24,D.top+13,"down",10,C.value,k)
 if open then self:_options(popup,x,D.top+38,math.max(w,260),options,pick,g and g.dd==id and g.opt)end
end
-- a dropdown's list from x,y, wrapping into columns before the panel's foot and kept inside the panel
function View:_options(popup,x,y,w,options,pick,lit_v)
 for _,o in ipairs(options)do w=math.max(w,self:_w(o.label,16)+(o.ind and 30 or 12)+(o.n and 140 or 24))end
 local per=math.max(1,math.floor((D.bottom-y-2)/30));local cols=math.ceil(#options/per);w=math.min(w,math.floor(D.width/cols));x=math.max(D.left,math.min(x,D.right-cols*w))
 for c=0,cols-1 do local cx,h=x+c*w,math.min(per,#options-c*per)*30+2;self:_panel(popup,cx,y,w,h)end
 for i,o in ipairs(options)do local r=(i-1)%per;local ox,oy,lw=x+math.floor((i-1)/per)*w,y+1+r*30,o.n and w-140 or w-24;local on=o.value==o.current
  if r>0 then popup:rect(ox+1,oy,w-2,1,C.line)end
  if on then popup:rect(ox+1,oy,w-2,30,C.on);popup:rect(ox+1,oy,3,30,C.sel)elseif lit_v~=nil and o.value==lit_v then popup:rect(ox+1,oy,w-2,30,C.fill_h)end
  if lit_v~=nil and o.value==lit_v then lit(popup,ox+1,oy,w-2,30)end
  popup:text(self:_fit(o.label,16,lw),ox+(o.ind and 30 or 12),oy,lw,30,16,on and C.gold_hi or C.value)
  if o.n then popup:text(o.n,ox+w-132,oy,120,30,14,C.muted,"right")end
  self:_hit("popup",ox+1,oy,w-2,30,function()self.dd=nil;pick(o.value)end,{bg=C.fill_h})
 end
end
-- allow_all gives the page an All Patches entry, kept apart from the patch the other pages use; a page whose figures count every difficulty shows Difficulty dimmed at N/A;
-- private gives Match History its Private entry, every private game and SoloPlay match, with a Difficulty of its own, and its counts of every match it lists;
-- s.ldiff is a Difficulty picked there that only partly recorded matches have, so the other pages keep theirs
function View:_scope(base,popup,m,allow_all,no_diff,private)
 local s=self.scope;local runs=function(n)n=n or 0;return n..(n==1 and " Run"or " Runs")end
 -- what is picked is kept, so the pages open on it next time
 local function keep()if mod.set then mod:set("io_last_scope",{mode=s.mode,diff=s.diff,patch=s.patch,all_patches=s.all_patches,latest=m.patches[#m.patches]})end end
 -- the runs counted are the Patch picked's, every patch's only on All Patches
 local every=allow_all and s.all_patches;local l=private and m.listed or m;local counts,total=l.mode_counts,l.mode_total;if not every then counts,total=l.patch_counts or {},l.patch_total end
 local modes={};local pm=private and m.private;local on=pm and D.history_private(self);local mode_now=on and "private"or s.mode
 -- with Keep Private Games Separate off, Private is Match History's alone
 for _,mode in ipairs({"havoc","non-havoc","expedition","mortis","private"})do if mode~="private"or pm or not Private.on()then modes[#modes+1]={value=mode,current=mode_now,label=Overview.mode_names[mode],n=runs(mode=="private"and pm and (every and pm.count or pm.patch_count)or counts[mode])}end end
 self:_dropdown(base,popup,"mode",100,200,"Mode:",Overview.mode_names[mode_now]or DASH,modes,function(v)
  s.pdiff="all";s.ldiff=nil;if v=="private"and pm and Private.on()then s.private=true else s.private=nil;s.mode=v;s.diff="all";keep()end end)
 if no_diff then self:_dropdown(base,popup,"diff",310,290,"Difficulty:","N/A")else
  local cur,list,n,all=private and s.ldiff or s.diff,l.diffs,total,s.mode=="havoc"and "All Havoc"or "All"
  if on then cur,list,n,all=s.pdiff or "all",pm.diffs,every and pm.count or pm.patch_count,"All"end
  local diffs={{value="all",current=cur,label=all,n=runs(n)}};local shown=all
  for _,d in ipairs(list)do diffs[#diffs+1]={value=d.value,current=cur,label=d.label,n=runs(every and d.count or d.patch_count),ind=true};if d.value==cur then shown=d.label end end
  self:_dropdown(base,popup,"diff",310,290,"Difficulty:",shown,diffs,function(v)if on then s.pdiff=v;return end
   local other=v~="all"and l~=m;if other then for _,d in ipairs(m.diffs)do if d.value==v then other=false end end end
   if other then s.ldiff=v else s.ldiff=nil;s.diff=v;keep()end end)
 end
 local cur=every and "all"or s.patch;local patches={}
 if allow_all then patches[1]={value="all",current=cur,label="All Patches"}end
 for i=#m.patches,1,-1 do local p=m.patches[i];patches[#patches+1]={value=p,current=cur,label=Patch.name(p)..(p==m.current_patch and " (Current)"or "")}end
 self:_dropdown(base,popup,"patch",610,170,"Patch:",every and "All"or s.patch and Patch.name(s.patch)or DASH,patches,function(v)if v=="all"then s.all_patches=true else s.patch=v;if allow_all then s.all_patches=false end end;keep()end)
end
function View:_overview(cv,popup)
 local m=self.model
 if not m or m.empty then
  local x,y,out=D.left,D.top,m and m.left_out or 0
  -- every saved match is left out by a Counting switch
  if out>0 then self:_card(cv,x,y,D.width,142,"No Missions Counted")
   cv:text((out==1 and "1 saved mission is"or out.." saved missions are").." left out by Settings › Counting.",x+36,y+48,D.width-72,22,16,C.label)
   self:_ctl(cv,"base",x+36,y+88,260,34,function()self:_open_settings();self.part="counting"end)
   cv:text("Open Settings › Counting",x+36,y+88,260,34,16,C.value,"center");return
  end
  self:_card(cv,x,y,D.width,166,"No Missions Recorded Yet")
  cv:text("Play a mission and it shows up here.",x+36,y+48,D.width-72,22,16,C.label)
  cv:text("Moving from another PC? Copy your match files into the Import folder and import them.",x+36,y+72,D.width-72,22,16,C.label)
  self:_ctl(cv,"base",x+36,y+112,260,34,function()self:_open_settings();self.part="data"end)
  cv:text("Open Settings › Data",x+36,y+112,260,34,16,C.value,"center");return
 end
 self:_scope(cv,popup,m,true,true)
 local L,R,W=D.left,D.col2,D.col
 local mode=Overview.mode_names[self.scope.mode]
 local open_history=function()self.io_hist_tab=nil;self.scope.private=nil;self:_go("history")end
 -- a best opens its mission, as the Records page opens one
 local open_run=function(id)self:_open_run(id)end
 local function row_of(rows,label)for _,r in ipairs(rows)do if r[1]==label then return r end end;return {}end
 -- the headline tiles: six of one size along the top, the ones with somewhere to go opening it
 local games,rate=row_of(m.career.rows,"Games"),row_of(m.career.rows,"Win Rate")
 local cur,best=row_of(m.career.rows,"Current Win Streak"),row_of(m.career.rows,"Best Win Streak")
 local most,fast=row_of(m.bests,"Most Damage In A Mission"),m.bests[#m.bests]
 local result=m.last.id and (row_of(m.last.rows,"Result")[2]or DASH):gsub(" %(Partial%)","")
 -- Win Streak opens the mission that reached the best streak, or Match History when the history holds no streak that long
 local tiles={{"Games",games[2]},{"Win Rate",rate[2]},{"Win Streak",tostring(cur[2] or DASH)..(best[2]and best[2]~=DASH and " · Best "..best[2]or ""),best[3]and function()open_run(best[3])end or best[3]==false and open_history or nil},
  {"Fastest Clear",fast[2],fast[3]and function()open_run(fast[3])end},{"Most Damage",most[2],most[3]and function()open_run(most[3])end},
  {"Last Mission",result or DASH,m.last.id and function()self.io_tab=nil;self:_go("last")end,result and (result:find("^Victory")and C.gold or C.bad)}}
 local TW,TH=(D.width-5*D.gap)/6,76
 for i,t in ipairs(tiles)do local x=L+(i-1)*(TW+D.gap)
  self:_card(cv,x,D.row2,TW,TH,"",nil,nil,t[3])
  cv:text(t[1],x+16,D.row2+10,TW-32,18,14,C.muted);cv:text(t[2]or DASH,x+16,D.row2+30,TW-32,34,22,t[4]or C.value)
  if t[3]then cv:chevron(x+TW-22,D.row2+33,"right",8,C.muted)end
 end
 -- four cards of one size below, each with the same header, row height and arrow column on the right
 local y1=D.row2+TH+D.gap;local CH=(D.bottom-y1-D.gap)/2;local y2=y1+CH+D.gap
 local function card(x,y,title,sub,fn)self:_card(cv,x,y,W,CH,title,sub,nil,fn)end
 local function rows(x,y,list,jump)
  for i,r in ipairs(list)do local ry=y+(i-1)*26
   if r[3]and jump then self:_hit("base",x+25,ry,W-38,26,function()jump(r[3])end,{bg=C.row_h});cv:chevron(x+W-26,ry+9,"right",8,C.muted)end
   cv:text(r[1],x+36,ry,W-200,26,16,C.label);cv:text(r[2],x+W-343,ry,300,26,16,C.value,"right")
  end
 end
 -- Last Mission and Recent Form have nothing to click inside, so each opens from anywhere on it
 card(L,y1,"Last Mission",Overview.mode_names[m.last.mode]or mode,m.last.id and function()self.io_tab=nil;self:_go("last")end)
 rows(L,y1+45,m.last.rows)
 card(R,y1,"Personal Bests",mode)
 rows(R,y1+45,m.bests,open_run)
 card(L,y2,"Classes")
 local tx=L+25;local hy=y2+46;local rh=28;local fit=math.floor((CH-76)/rh)
 cv:text("Class",tx+10,hy,150,30,14,C.muted);cv:text("Games",tx+56,hy,192,30,14,C.muted,"right")
 cv:text("Win Rate",tx+147,hy,200,30,14,C.muted,"right");cv:text("Best Win Streak",tx+239,hy,300,30,14,C.muted,"right")
 cv:rect(tx,hy+29,W-38,1,C.frame,true)
 for i,c in ipairs(m.classes)do if i>fit then break end;local ry=hy+30+(i-1)*rh
  self:_hit("base",tx,ry,W-38,rh,function()self.io_params=self.io_params or {};self.io_params.class=c.id;self.io_cls_tab=nil;self:_go("classes")end,{bg=C.row_h})
  -- the Favourite badge keeps clear of the Games figure, the name cut short when there is no room for both
  local name=c.name;local fw=c.favourite and self:_w("Favourite",14)+12
  if fw then name=self:_fit(name,16,tx+248-self:_w(tostring(c.games),16)-8-fw-6-(tx+10))end
  cv:text(name,tx+10,ry,150,rh,16,C.label)
  if fw then local nw=self:_w(name,16);cv.z=5;cv:edges(tx+16+nw,ry+5,fw,18,1,C.frame);cv:text("Favourite",tx+16+nw,ry+5,fw,18,14,C.label,"center")end
  cv:text(tostring(c.games),tx+56,ry,192,rh,16,C.value,"right");cv:text(c.rate,tx+147,ry,200,rh,16,C.value,"right");cv:text(c.best,tx+239,ry,300,rh,16,C.value,"right")
  cv:rect(tx,ry+rh-1,W-38,1,C.line,true)
 end
 self:_recent(cv,R,y2,W,m.recent,CH)
end
function View:_recent(cv,x,y,w,r,h)
 local n=#r.bars;h=h or 207
 self:_card(cv,x,y,w,h,"Recent Form",n>0 and "Last "..n..(n==1 and " Mission"or " Missions")or nil,nil,function()self.io_trend_tab=nil;self:_go("trends")end)
 local x0,top,zone=x+25,y+49+20,h-133;local axis=top+zone
 local sw=n>0 and (w-38)/n or w-38;local bw=math.min(22,sw*.62);local max=0
 for _,b in ipairs(r.bars)do if b.damage and b.damage>max then max=b.damage end end
 cv:rect(x0,axis,n>0 and sw*n or w-38,1,C.axis,true)
 local peak
 for i,b in ipairs(r.bars)do local cx=x0+sw*(i-.5)
  if b.damage and max>0 then local h=math.max(1,zone*b.damage/max);cv:rect(cx-bw/2,axis-h,bw,h,b.win and C.gold or C.bad,true);if b.damage==max and not peak then peak={cx,axis-h}end
  else cv:rect(cx-4,axis-4,8,2,C.muted,true)end
 end
 if peak then local cx=math.min(math.max(peak[1],x0+30),x0+sw*n-30);cv:text(Overview.compact(max),cx-60,peak[2]-21,120,16,14,C.value,"center")end
 local ky=y+h-52
 cv:rect(x+36,ky+3,12,12,C.gold,true);cv:text("Win",x+55,ky,60,18,14,C.label)
 local lx2=x+55+self:_w("Win",14)+16;cv:rect(lx2,ky+3,12,12,C.bad,true);cv:text("Loss",lx2+19,ky,60,18,14,C.label)
 local v="{#color(216,229,207)}"
 local text=n>0 and v..r.wins.." Of "..n.."{#reset()} Won"..(r.average and ", Average Damage "..v..Overview.compact(r.average).."{#reset()} (Over "..r.with.." With Damage)"or "")or DASH
 cv:text(text,x+36,ky+22,w-50,18,14,C.label)
end
function View:_top(x,y)
 if not x then return end
 for gi=#GROUPS,1,-1 do local g=GROUPS[gi][1]
  if g=="base"or g=="rail"or g=="drawer"and self.drawer or g=="popup"and self.dd then
   for i=#self.hits,1,-1 do local h=self.hits[i]
    if h.g==g and x>=h.x and x<h.x+h.w and y>=h.y and y<h.y+h.h then return h end
   end
  end
 end
end
local function paint(style,x,y,w,h,c)
 c=c or C.none;style.offset[1],style.offset[2]=x,y;style.size[1],style.size[2]=w,h
 style.color[1],style.color[2],style.color[3],style.color[4]=c[1],c[2],c[3],c[4]
end
local function place(widget,hit)
 if not hit or not hit.hv then widget.visible=false;widget.io_group=nil;return end
 local s,hv,x,y,w,h=widget.style,hit.hv,hit.x,hit.y,hit.w,hit.h
 widget.visible=true;widget.io_group=hit.g
 paint(s.bg,x,y,w,h,hv.bg);paint(s.top,x,y,w,1,hv.edge);paint(s.bottom,x,y+h-1,w,1,hv.edge or hv.under);paint(s.left,x,y,1,h,hv.edge);paint(s.right,x+w-1,y,1,h,hv.edge)
 -- a whole card glows: rings outside its edge, fading outward
 if s.glow1t then for k=1,3 do local c=hv.glow and D.copy(hv.glow,GLOW[k])or nil
  paint(s["glow"..k.."t"],x-k,y-k,w+2*k,1,c);paint(s["glow"..k.."b"],x-k,y+h+k-1,w+2*k,1,c);paint(s["glow"..k.."l"],x-k,y-k+1,1,h+2*k-2,c);paint(s["glow"..k.."r"],x+w+k-1,y-k+1,1,h+2*k-2,c)
 end end
end
-- What the hit under the pointer lights, drawn over the page on the page's own layer: built once when the pointer comes to it and let go when it leaves.
function View:_light(hit)
 local l=self._lit;if l and l.hit==hit or not l and not (hit and hit.lit)then return end
 if l then self:_drop({l});self._lit=nil end
 if hit and hit.lit then local cv=D.canvas();local ok,err=pcall(hit.lit,cv,hit)
  if not ok then if D.once(self,"lit|"..tostring(err))then mod:error("I/O %s: %s",tostring(self.page),tostring(err))end;return end
  local under,over=cv:widgets("io_lit",GROUPS[1][2]);self._lit={hit=hit,under=under,over=over}
 end
end
function View:_pointer(x,y,t)
 local span=self.rail_span;local was=self.drawer
 -- no names while the cog talks, pinned or not; they stay open while it explains the pin
 if self.intro and self.intro.phase=="talk"then self.open_at=nil;self.close_at=nil;self.drawer=false
 elseif self.pinned or self.intro and self.intro.hold_drawer then self.open_at=nil;self.close_at=nil;self.drawer=true
 elseif x and span and not self.dd then
  local icons=x>=22 and x<=66 and y>=span[1]and y<=span[2]
  local names=self.drawer and x>=-220 and x<=66 and y>=span[1]-14 and y<=span[2]+14
  if (icons or names)and not self.io_bar_drag and not self.io_slide then self.close_at=nil
   if not self.drawer then self.open_at=self.open_at or t+.18;if t>=self.open_at then self.drawer=true;self.open_at=nil end end
  else self.open_at=nil;if self.drawer then self.close_at=self.close_at or t+.12;if t>=self.close_at then self.drawer=false;self.close_at=nil end end end
 else self.open_at=nil;self.close_at=nil;self.drawer=false end
 if was~=self.drawer then if self.drawer then self.drawer_t0=t;self.drawer_k=0 end;self:_render()end
 -- while the scroll bar or a slider is held nothing under the pointer lights up
 local held=self.io_bar_drag or self.io_slide;local hit=not held and self:_top(x,y)or nil;local pair
 -- a hit that lights itself (lit) is drawn over the page by _light, so moving on to one, along them or off one draws no page again
 local key=hit and hit.key
 if key~=self.io_hkey then local was_lit=self.io_hkey==nil or self._hlit;local now_lit=key==nil or hit.lit~=nil
  self.io_hkey=key;self._hlit=key~=nil and hit.lit~=nil
  if not (was_lit and now_lit)then self:_render();hit=not held and self:_top(x,y)or nil end
 end
 self:_light(hit)
 if hit and hit.rail and self.drawer then for _,h in ipairs(self.hits)do if h.rail==hit.rail and h.g~=hit.g then pair=h end end end
 local w=self._widgets_by_name;place(w.io_hover_a,hit);place(w.io_hover_b,pair)
 self:_tip_at(hit,x,y)
end
function View:_cursor(input)
 local ok,cursor=pcall(input.get,input,"cursor");local node=self._ui_scenegraph and self._ui_scenegraph.panel;local origin=node and node.world_position
 if not ok or not cursor or not origin then return end
 local scale=self._render_scale and 1/self._render_scale or RESOLUTION_LOOKUP and RESOLUTION_LOOKUP.inverse_scale or 1
 return cursor[1]*scale-origin[1],cursor[2]*scale-origin[2]
end
local function no_side()return false end
local function side(name)if not Mouse then return false end;local ok,down=pcall(function()return Mouse.pressed(Mouse.button_index(name))end);return ok and down==true end
-- the bound key, read straight off the keyboard or mouse: DMF reads a held key through the game's input, which the open panel takes, so the key could open the panel but not close it
local MODS={ctrl={"left ctrl","right ctrl"},shift={"left shift","right shift"},alt={"left alt","right alt"}}
-- with held set, it reports whether the key is down at all rather than pressed this frame
local function bound_pressed(held)
 local k=mod:get("dashboard_key");local main=type(k)=="table"and k[1]
 if type(main)~="string"or not Keyboard then return false end
 local ok,down=pcall(function()
  local dev,name=Keyboard,main;if main:sub(1,6)=="mouse "then dev,name=Mouse,main:sub(7):gsub(" ","_")end
  local i=dev.button_index(name);if not i then return false end
  if held then return dev.button(i)>.5 end
  if not dev.pressed(i)then return false end
  for n=2,#k do local any=false
   for _,m in ipairs(MODS[k[n]]or {k[n]})do local j=Keyboard.button_index(m);if j and Keyboard.button(j)>.5 then any=true end end
   if not any then return false end
  end
  return true
 end)
 return ok and down==true
end
View.bound_pressed=bound_pressed
-- a click: the model is built again only when it changed what it is built from; a fn that returns true changed nothing it holds
function View:_press(hit,y)
 local before=hit and hit.fn and self:_snap()
 -- a press on a tick box starts a drag that sets every box the pointer passes over the way this press set its own
 if hit and hit.paint then self.io_paint={v=not hit.state,y=y,page=self.page}end
 self._top_drawn=nil;local k0=self:_inputs();local light=hit and hit.fn and hit.fn()
 local drawn=self._top_drawn;self._top_drawn=nil
 if before then self:_came_from(before)end
 if self.view_name and Managers.ui:view_active(self.view_name)then if light or self:_inputs()==k0 then if not drawn then self:_render()end else self:_refresh()end end
end
function View:update(dt,t,input)
 local pass_input,pass_draw=View.super.update(self,dt,t,input);self.now=t;self._typing=self.io_modal~=nil and self.io_modal.typing==true or self.io_type~=nil
 -- chat, or a popup or view over the panel, has the input: the keys and side buttons read straight off the devices are theirs too
 local shut=D.chatting()or input~=nil and input.is_null_service~=nil and input:is_null_service()==true;self._shut=shut or nil;local side=shut and no_side or side
 -- the press that opened the panel is still down as it opens, so the key only closes it once it has been let go
 if not self.io_key_armed then self.io_key_armed=not bound_pressed(true)
 elseif self.view_name and not shut and not (self.io_modal and self.io_modal.typing)and not self.io_type and bound_pressed()then mod.io_key_closed=os.clock();Managers.ui:close_view(self.view_name,true);return pass_input,pass_draw end
 if self.io_move then local x,y=self:_cursor(input);if side("extra_1")then local ok,err=pcall(Move.commit,self);Move.leave(self);if ok then self:_refresh()else self:_move_broke(err)end else self:_move_input(input,x,y)end;self:_pointer(x,y,t);return pass_input,pass_draw end
 local intro=self.intro
 if intro then local ok,dirty=pcall(intro.tick,intro,self,t);if not ok then self:_intro_broken(dirty)elseif dirty then self:_render()end end
 if self.io_dirty then self.io_dirty=nil;self:_render()end
 -- a page that changes on its own, such as the Build tab's turning curios, names when it next needs drawing
 if self.redraw_at and t>=self.redraw_at then self.redraw_at=nil;self:_render()end
 -- the bench's live readouts move while the player hits, so in the Psykhanium its page redraws twice a second
 if self.page=="psyk"and t>=(self.io_bench_at or 0)and mod.io_is_training and mod.io_is_training()then self.io_bench_at=t+.5;self:_render()end
 if t>=(self.poll_at or 0)then self.poll_at=t+1;local rev=self:_revision();if self.rev and rev~=self.rev then self:_refresh()end;self.rev=rev end
 local x,y=self:_cursor(input)
 -- a popup I/O drew takes every click and key until it closes; one that fails is closed as Cancel, never the panel, and logged, never in chat
 local modal=self.io_modal
 if modal then self.dd=nil;self.io_bar_drag=nil;self.io_slide=nil;self.io_paint=nil
  local ok,err=pcall(function()modal:tick(self,t);modal:point(x,y)
   if pressed(input,"left_pressed")then modal:click(self,x,y)
   elseif pressed(input,"right_pressed")or pressed(input,"back")or side("extra_1")then modal:back(self)end
  end)
  if not ok then if mod.info then mod:info("I/O popup: %s",tostring(err))end;self.io_modal=nil;pcall(modal.back,modal,self)end
  if self.io_modal~=modal then self:_render()end
  self:_pointer(nil,nil,t)
  return pass_input,pass_draw
 end
 local taken=false
 -- Skip is held, not clicked, and a press on it is never the intro's own click; let go early or moved off, it drains and reads Hold
 local sk,shown=self._skip_t,self:_skip_shown()
 local on=shown and x~=nil and x>=SKIP[1]and x<SKIP[1]+SKIP[3]and y>=SKIP[2]and y<SKIP[2]+SKIP[4];self._skip_on=on
 if sk and not shown then self._skip_t=nil
 elseif sk and (not on or not down(input,"left_hold"))then self._skip_t=nil;self._skip_off={t,math.min(1,(t-sk)/SKIP_HOLD)}
 elseif sk and t-sk>=SKIP_HOLD then self:_skip_intro();taken=true
 elseif on and pressed(input,"left_pressed")then self._skip_t=t;self._skip_off=nil;taken=true end
 if not taken and self.intro and pressed(input,"left_pressed")then local ok,r=pcall(self.intro.click,self.intro,self,x,y);if ok then taken=r==true else self:_intro_broken(r)end end
 if taken then
 elseif pressed(input,"left_pressed")then
  -- Back and the scroll bar leave the way forward as it was
  local hit=self:_top(x,y);if not (hit and (hit.fn==self.io_back_fn or hit.key=="io_bar"))then self.io_fwd=nil end
  if self.dd and (not hit or hit.g~="popup")then self.dd=nil end
  -- a press on something that can be dragged waits to see whether it drags or is a click, which runs on letting go
  if hit and hit.grab then self.io_grab={x0=x,lx=x,hit=hit,page=self.page}else self:_press(hit,y)end
 -- while the tutorial plays, right click and the side buttons do nothing, so they cannot step out of it
 elseif self.intro and self.intro.phase~="over"and (pressed(input,"right_pressed")or side("extra_1")or side("extra_2"))then
 elseif pressed(input,"right_pressed")then
  if self.dd then self.dd=nil else self:_step_back()end;self:_render()
 -- the mouse's rear side button is the Back button and its front one goes forward again, as in a browser; neither closes the panel
 elseif side("extra_1")then
  if self.dd then self.dd=nil else self:_back()end;self:_render()
 elseif side("extra_2")then
  if self.dd then self.dd=nil else self:_forward()end;self:_render()
 elseif pressed(input,"back")then
  local g=self.intro and self.intro.glow;if g and g.dd and g.dd==self.dd then g.dd=nil end
  if self.dd then self.dd=nil;self:_render()elseif self.page=="settings"then self:_close_settings();self:_refresh()else Managers.ui:close_view(self.view_name,true)end
 end
 -- a held scroll bar follows the pointer from the point it was taken by, or from its middle when the track was pressed, until let go anywhere
 local held=self.io_bar_drag
 if held then local b=self.io_bar
  if held.page~=self.page or not b or held.grab and not down(input,"left_hold")then self.io_bar_drag=nil;self:_render()
  elseif y then if not held.grab then held.grab=y>=b.ty and y<b.ty+b.th and y-b.ty or b.th/2 end
   local room=b.h-b.th;local at=room>0 and math.max(0,math.min(b.max,math.floor((y-held.grab-b.y0)*b.max/room+.5)))or 0
   self.scroll=self.scroll or {};if at~=(self.scroll[self.page]or 0)then self.scroll[self.page]=at;self:_render()end
  end
 end
 -- a held grab moves what it holds once the pointer has gone six pixels from the press; let go before that, it is a click
 local gb=self.io_grab
 if gb then if gb.page~=self.page then self.io_grab=nil
  elseif not down(input,"left_hold")then self.io_grab=nil;if not gb.moved then self:_press(gb.hit)else self:_render()end
  elseif x then if not gb.moved and math.abs(x-gb.x0)>6 then gb.moved=true end
   if gb.moved and x~=gb.lx then gb.hit.grab(x-gb.lx);self:_render()end;gb.lx=x end
 end
 local pt=self.io_paint
 if pt then if not down(input,"left_hold")or pt.page~=self.page then self.io_paint=nil
  -- every row between the last frame's point and this one, so a quick drag skips none
  elseif x then local y0=pt.y or y;local s=y>=y0 and 8 or -8;local any=false
   local function at(yy)local h=self:_top(x,yy);if h and h.paint and h.state~=pt.v then h.paint(pt.v);h.state=pt.v;any=true end end
   for yy=y0,y,s do at(yy)end;at(y);pt.y=y;if any then self:_render()end
  end
 end
 -- a held slider follows the pointer along its track until let go anywhere, or until it is no longer drawn; the press that took it sets it too
 local sl=self.io_slide
 if sl then local drawn=false;for _,h in ipairs(self.hits)do if h.key==sl.key then drawn=true;break end end
  if not drawn or not sl.fresh and not down(input,"left_hold")then self.io_slide=nil;self:_render()
  elseif x then sl.fresh=nil;local v=math.floor(sl.min+(sl.max-sl.min)*math.max(0,math.min(1,(x-sl.x-7)/math.max(1,sl.w-14)))+.5)
   if v~=sl.v then sl.v=v;sl.set(v);self:_render()end
  end
 end
 local span=self.sheet_span
 local ok,wheel=pcall(input.get,input,"scroll_axis");local amount=ok and (type(wheel)=="number"and wheel or wheel and wheel[2])or 0
 -- over a closed dropdown the wheel changes its choice instead of scrolling the page, unless the dropdown is on a sheet with more to scroll to
 local wh=amount~=0 and x and not self.dd and not self.io_bar_drag and not self.io_slide and self:_top(x,y)
 if wh and wh.on_sheet and (self.scroll_max or 0)>0 then wh=nil end
 -- a pick by wheel is a step as a click is, and builds the model again only when it changed what that is built from
 if wh and wh.wheel then local before,k0=self:_snap(),self:_inputs()
  if wh.wheel(amount>0 and -1 or 1)then self.io_fwd=nil;self:_came_from(before);if self:_inputs()==k0 then self:_render()else self:_refresh()end end;amount=0 end
 if span and x and x>=84 and x<=1306 and y>=span[1]and y<=span[2]and not self.dd and not self.io_bar_drag and not self.io_slide then
  if amount~=0 then self.scroll=self.scroll or {};local at=self.scroll[self.page]or 0;local new=math.max(0,math.min(self.scroll_max or 0,at-amount*60))
   if new~=at then self.scroll[self.page]=new;self:_render()end end
 end
 self:_pointer(x,y,t)
 -- the names panel opens leftward out of the rail, as the mockup clips it; _draw_widgets cuts what is drawn to how far it has come
 if self.drawer and self.drawer_t0 and self.drawer_k~=1 then local k=math.min(1,(t-self.drawer_t0)/.16);self.drawer_k=1-(1-k)^3 end
 return pass_input,pass_draw
end
function View:_draw_widgets(dt,t,input_service,ui_renderer,render_settings)
 local UIWidget=require("scripts/managers/ui/ui_widget")
 local w=self._widgets_by_name
 local fade=self.drawer_t0 and math.max(0,math.min(1,(t-self.drawer_t0-.06)/.14))or 1
 -- on a swap the old rows scroll out of the bar while the new ones scroll in behind them, up into Settings and down out of it
 local s=self.swap_t0 and t-self.swap_t0;local k=1
 if s then k=math.min(1,s/.3);if k>=1 then self.swap_t0=nil end end
 if not self.swap_t0 and self.leaving then self:_drop(self.leaving);self.leaving=nil end
 local e=k<.5 and 4*k^3 or 1-(2-2*k)^3/2;local dir=self.swap_dir or 1
 local cx=self.drawer_k and self.drawer_k<1 and 16-292*self.drawer_k or nil
 local function put(wd,dy,a,dx,edge)if wd then place_row(wd,dy,edge);wd.alpha_multiplier=a;wd.offset[1]=dx or 0;UIWidget.draw(wd,ui_renderer)end end
 -- a locked tab shakes its head when clicked
 local nope=self.io_nope;local n=nope and (t-nope[2])/.3
 if n and (n>=1 or n<0)then self.io_nope=nil;nope=nil end
 local shake=nope and (n<.25 and -16*n or n<.75 and -4+16*(n-.25)or 16*(1-n))or 0
 local function rows(list,dy)
  for _,r in ipairs(list or {})do local y=r.y+dy;local dx=nope and r.key==nope[1]and shake or 0
   if y+r.h>TOP and y<BOTTOM then put(r.ru,dy,1,dx);put(r.ro,dy,1,dx);if self.drawer then put(r.du,dy,1,nil,cx);put(r.dov,dy,fade,nil,cx)end end
  end
 end
 rows(self.leaving,-dir*772*e);rows(self.rows,dir*772*(1-e))
 -- the intro's highlight slides along the bar from one part to the next
 local sl=self.intro and self.intro.slide
 if sl and self.page=="settings"and not s then local a,b
  for _,r in ipairs(self.rows or {})do if r.key==sl.from then a=r.y end;if r.key==sl.to then b=r.y end end
  if a and b then local bx=self.io_slide_box
   if not bx then bx={};for i,x in ipairs({{22,44},{-208,216}})do local cv=D.canvas();cv.z=6
     cv:rect(x[1],0,x[2],40,D.rgba(221,183,99,.12));cv:edges(x[1],0,x[2],40,1,C.sel)
     for k,al in ipairs({.22,.14,.07})do cv:edges(x[1]-k,-k,x[2]+2*k,40+2*k,1,D.rgba(221,183,99,al))end
     bx[i]=cv:widgets("io_slide"..i,46)end;self.io_slide_box=bx end
   local y=a+(b-a)*Intro.slide_ease((t-sl.t0)/Intro.SLIDE_T)
   bx[1].offset[2]=y;UIWidget.draw(bx[1],ui_renderer);if self.drawer then bx[2].offset[2]=y;UIWidget.draw(bx[2],ui_renderer)end
  end
 end
 -- a tab its screen has just unlocked flashes gold and fades
 local u=self.io_unlock;local uk=u and (t-u[2])/1.2
 if uk and (uk>=1 or uk<0)then self.io_unlock=nil;u=nil end
 if u and self.page=="settings"and not s then
  for _,r in ipairs(self.rows or {})do if r.key==u[1]then local f=self.io_flash
   if not f then local cv=D.canvas();cv.z=6;cv:rect(22,0,44,40,D.rgba(221,183,99,.45));cv:edges(22,0,44,40,1,C.gold);f=cv:widgets("io_flash",12);self.io_flash=f end
   f.offset[2]=r.y;f.alpha_multiplier=1-uk;UIWidget.draw(f,ui_renderer)end end
 end
 for _,layer in ipairs(self.layers)do
  if layer.g=="drawer"then wipe(layer.under,cx);wipe(layer.over,cx);if layer.over then layer.over.alpha_multiplier=fade end end
  if layer.g=="base"or layer.g=="rail"or layer.g=="drawer"and self.drawer or layer.g=="popup"and self.dd then
   if layer.under then UIWidget.draw(layer.under,ui_renderer)end
   local lt=layer.g=="base"and self._lit
   if lt and lt.under then UIWidget.draw(lt.under,ui_renderer)end
   for _,hover in ipairs({w.io_hover_a,w.io_hover_b})do if hover.visible and hover.io_group==layer.g and not (s and (layer.g=="rail"or layer.g=="drawer"))then hover.offset[3]=layer.z+10;UIWidget.draw(hover,ui_renderer)end end
   if layer.over then UIWidget.draw(layer.over,ui_renderer)end
   if lt and lt.over then UIWidget.draw(lt.over,ui_renderer)end
  end
 end
 -- the hover tip sits over every layer, and a tip that fails to draw is dropped, never the page
 local tip=self.io_tip
 if tip and tip.on then local ok,err=pcall(UIWidget.draw,tip.under,ui_renderer);if ok and tip.over then ok,err=pcall(UIWidget.draw,tip.over,ui_renderer)end
  if not ok then tip.on=false;tip.broken=true;mod:error("I/O tip: %s",tostring(err))end
 end
 if self.intro then local ok,err=pcall(self.intro.draw,self.intro,self,ui_renderer);if not ok then self:_intro_broken(err)end end
 if not self.io_modal and self:_skip_shown()then local ok,err=pcall(self._draw_skip,self,t,ui_renderer);if not ok then self:_intro_broken(err)end end
 local modal=self.io_modal;if modal then local ok,err=pcall(modal.draw,modal,self,ui_renderer);if not ok then if mod.info then mod:info("I/O popup: %s",tostring(err))end;self.io_modal=nil;pcall(modal.back,modal,self)end end
end
return View
