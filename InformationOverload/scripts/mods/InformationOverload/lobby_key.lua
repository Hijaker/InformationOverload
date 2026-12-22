-- The mission lobby, where the game's weapons button is Tab, as I/O's key is out of the box. With both on one keyboard key, the key alone opens
-- I/O and Ctrl with it works the weapons button, and the lobby's own hint says so. The keys follow the hint: where it can't be changed, as on a
-- pad or with either key moved, the lobby is as the game made it.
return function(mod)
 local L={}
 local ACTION,VIEW="lobby_switch_loadout","lobby_view"
 -- the shared key's index on the keyboard and its name as the hint writes it, nil when the two are not one plain key
 local function shared()
  if mod.is_enabled and not mod:is_enabled()then return end
  local key=mod:get("dashboard_key");if type(key)~="table"or type(key[1])~="string"or key[2]~=nil or key[1]:find("ctrl",1,true)then return end
  local Input=require("scripts/managers/input/input_utils");local alias=Managers.ui:get_input_alias_key(ACTION,"View")
  local info=Managers.input:alias_object("View"):get_keys_for_alias(alias,{"keyboard"})
  if not info or info.enablers and #info.enablers>0 or info.disablers and #info.disablers>0 or info.main~=Input.local_to_global_name(key[1],"keyboard")then return end
  return Keyboard.button_index(Input.local_key_name(info.main,"keyboard")),Input.input_text_for_device_types("View",alias,nil,{"keyboard"})
 end
 local function ctrl()
  for _,n in ipairs({"left ctrl","right ctrl"})do local i=Keyboard.button_index(n);if i and Keyboard.button(i)>.5 then return true end end
  return false
 end
 -- the hint with Ctrl in it; io_ctrl_key, the lobby's own, is set only while it reads so
 local function hint(view,entry)
  view.io_ctrl_key=nil
  local ok,i,name=pcall(shared);if not ok or not i or type(name)~="string"or name==""then return end
  local c=entry.widget.content;local a,b=c.text:find(name,1,true);if not a then return end
  c.text=c.text:sub(1,a-1)..(name:sub(1,1)=="["and "[CTRL+"..name:sub(2)or "CTRL+"..name)..c.text:sub(b+1);view.io_ctrl_key=i
 end
 local function legend(view)
  local el=view._input_legend_element;local entry;for _,e in ipairs(el._entries)do if e.input_action==ACTION then entry=e end end
  local write,rename=el._update_widget_text,el.set_display_name
  if not entry or type(write)~="function"or type(rename)~="function"then return end
  function el._update_widget_text(self,e,...)write(self,e,...);if e==entry then pcall(hint,view,e)end end
  -- the game names the button each frame; once a second that also finds a key changed in the options meanwhile
  local at=0
  function el.set_display_name(self,id,...)rename(self,id,...)
   if id~=entry.id or os.clock()<at then return end;at=os.clock()+1
   local ok,i=pcall(shared);if (ok and i or nil)~=view.io_ctrl_key then self:_update_widget_text(entry)end
  end
  el:_update_widget_text(entry)
 end
 -- a press of the shared key without Ctrl is I/O's; a click on the hint, or a pad's button, still works the weapons
 local function ours(view)local i=view.io_ctrl_key;return i~=nil and Keyboard.pressed(i)==true and not ctrl()end
 mod:hook_require("scripts/ui/views/lobby_view/lobby_view",function(Lobby)
  if type(Lobby._setup_input_legend)~="function"or type(Lobby.cb_on_loadout_pressed)~="function"then return end
  -- the game requires the view again on each visit and the class outlives a mods reload, so it is hooked once per load of the mod
  if Lobby.io_lobby_key==L then return end;Lobby.io_lobby_key=L
  mod:hook_safe(Lobby,"_setup_input_legend",function(self)pcall(legend,self)end)
  mod:hook(Lobby,"cb_on_loadout_pressed",function(func,self,...)
   local ok,mine=pcall(ours,self);if ok and mine then return end;return func(self,...)
  end)
 end)
 -- whether a press of I/O's key is the lobby's: Ctrl is held, the lobby is on top and its hint says Ctrl
 function L.games()
  local ok,yes=pcall(function()local ui=Managers.ui;if ui:active_top_view()~=VIEW then return false end
   local v=ui:view_instance(VIEW);return v~=nil and v.io_ctrl_key~=nil and ctrl()end)
  return ok and yes==true
 end
 return L
end
