-- Registers the Information Overload view, its icon package and the /io command.
return function(mod)
 local path="InformationOverload/scripts/mods/InformationOverload/io_view"
 -- The game requires the view on every open, and DMF reruns a required file each time (about 460 files, a 0.2 s hitch); hand it a stub instead.
 local stub=path.."_require"
 local name="information_overload_view"
 local icons="packages/ui/views/system_view/system_view"
 mod:add_require_path(stub)
 local view
 mod:register_view({
  view_name=name,
  view_settings={init_view_function=function()return true end,validation_function=function()return view end,class="InformationOverloadView",path=stub,
   package="packages/ui/views/options_view/options_view",display_name="information_overload_view",state_bound=false,
   disable_game_world=false,game_world_blur=0,load_always=true,load_in_hub=true,use_transition_ui=false},
  view_transitions={},view_options={close_all=false,close_previous=false},
 })
 function mod.io_hold_icons()
  local state=mod:persistent_table("information_overload")
  if state.icons or not Managers.package then return end
  local ok,id=pcall(Managers.package.load,Managers.package,icons,"information_overload",nil)
  if ok then state.icons=id elseif not state.icons_told then state.icons_told=true;mod:error("I/O icons: %s",tostring(id))end
 end
 function mod.io_icons_ready()
  local packages=Managers.package;if not packages then return false end
  return packages:has_loaded(icons)==true
 end
 mod.io_hold_icons()
 -- tap: opened by the key's tap, which skips the intro
 local function open(tap)mod.io_hold_icons();Managers.ui:open_view(name,nil,false,false,nil,{use_transition_ui=false,io_tap=tap})end
 function mod.toggle_information_overload()
  local ui=Managers.ui
  if not ui then mod:echo("The panel opens once a character is loaded.");return end
  if ui:view_active(name)then mod.io_hold_icons();ui:close_view(name,true)
  else open()end
 end
 -- The key: in a mission and on its end screen a tap and a hold do what Settings' choice says, the scoreboard or the panel; on the end screen the panel opens as it opens anywhere else.
 -- With a Scoreboard Key bound, I/O's key only opens and closes the panel and the Scoreboard Key has the scoreboard's part of the choice.
 -- a text box being typed in on a view or on one of its elements, such as the mod options search or an operative's name
 local function writing(o,deep)
  for _,list in pairs(o)do if type(list)=="table"then for _,w in pairs(list)do
   local c=type(w)=="table"and rawget(w,"content");if type(c)=="table"and rawget(c,"is_writing")then return true end end end end
  if deep and type(o._elements)=="table"then for _,e in pairs(o._elements)do if type(e)=="table"and writing(e)then return true end end end
  return false
 end
 -- a key pressed while the player types is text: in chat, in any view's text box, in the report's note and in a figure typed on the Move
 -- screen; and with a popup over the panel it is the popup's
 local function typing()
  local ui=Managers.ui;if not ui then return false end
  if ui.chat_using_input then local ok,on=pcall(ui.chat_using_input,ui);if ok and on then return true end end
  if ui.view_instance and ui:view_active(name)then local ok,v=pcall(ui.view_instance,ui,name)
   if ok and type(v)=="table"and (v.io_modal and v.io_modal.typing or v.io_type or v._shut)then return true end end
  local ok,on=pcall(function()for _,n in pairs(ui:active_views())do local v=n~=name and ui:view_instance(n);if type(v)=="table"and writing(v,true)then return true end end end)
  return ok and on==true
 end
 -- Enter that ends a note or a figure is also the game's chat key, and chat reads it after the panel has let its box go: while the panel
 -- on top took typing as this frame began, chat does not open
 mod:hook("ConstantElementChat","_start_chatting",function(func,self,...)
  local ok,own=pcall(function()local ui=Managers.ui;if not ui:view_active(name)or ui:active_top_view()~=name then return false end
   local v=ui:view_instance(name);return v~=nil and (v._typing or v.io_modal and v.io_modal.typing or v.io_type)end)
  if ok and own then return end;return func(self,...)
 end)
 local made,lobby=pcall(function()return mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/lobby_key")(mod)end)
 if not made then mod:error("I/O lobby key: %s",tostring(lobby));lobby=nil end
 function mod.io_key(down)
  if down~=false and (typing()or lobby and lobby.games())then return end
  -- the panel closed itself on this press, so the same press must not open it again
  if mod.io_key_closed and os.clock()-mod.io_key_closed<.3 then return end
  local sb,ui=mod.io_scoreboard,Managers.ui
  if not sb or not ui then if down~=false then mod.toggle_information_overload()end;return end
  local o=sb.options();local fin=sb.finished()
  if down==false then
   if not o.own_key and sb.S.release(sb.state,os.clock())=="panel"and not ui:view_active(name)then open(not fin)end
   return
  end
  local r=o.own_key and "toggle"or sb.press(ui:view_active(name))
  if r=="close"or r=="toggle"then
   -- in a mission the panel opens without the intro, whether or not the scoreboard is on
   if not ui:view_active(name)and not(o.own_key and fin)and sb.live_mission()then open(true)else mod.toggle_information_overload()end
  end
 end
 function mod.io_scoreboard_key(down)
  local sb,ui=mod.io_scoreboard,Managers.ui;if not sb or not ui then return end
  if down~=false and typing()then return end
  if down==false then sb.S.release(sb.state,os.clock());return end
  if ui:view_active(name)then return end
  sb.press(false,true)
 end
 mod:command("io","Open or close Information Overload",mod.toggle_information_overload)
 mod:command("io_dashboard","Open or close Information Overload",mod.toggle_information_overload)
 -- the view and its pages load last, so a page that fails to load leaves the keys and /io in place, and a view that fails to load never opens
 view=mod:io_dofile(path)
end
