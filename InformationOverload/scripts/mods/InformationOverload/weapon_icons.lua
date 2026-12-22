-- Information Overload: a weapon's HUD icon from the game's item list, found by its template and else by the name it shows; nil until
-- the material is loaded. The Weapons page and the End Screen card both draw it.
local mod=get_mod("information_overload")
local W={}
-- each icon is a package of its own, which the game lets go of as a mission ends, and it crashes if a page still draws it then; so each icon
-- shown is held from then on, one hold for every copy io_dofile runs and kept over a mods reload. Icons still on their way are in late
local held,late,MOST,came=mod.persistent_table and mod:persistent_table("io_weapon_icons")or {},{},16,0
local function ready(path)
 local pm=Managers and Managers.package;if not pm then return false end
 if held[path]==nil then
  if not Application.can_get_resource("package",path)then return false end
  local n=0;for _,on in pairs(late)do if on then n=n+1 end end
  -- a few at a time, so the game's own loads are not kept waiting
  if n>=MOST then late[path]=false;return false end
  local ok,id=pcall(pm.load,pm,path,"information_overload",nil);held[path]=ok and id or false
 end
 if not held[path]then late[path]=nil;return false end
 local ok,done=pcall(pm.has_loaded,pm,path);done=ok and done==true;if done and late[path]~=nil then came=came+1 end;late[path]=not done or nil;return done
end
local ICONS
local function build()
 local okm,Master=pcall(require,"scripts/backend/master_items");local oki,Items=pcall(require,"scripts/utilities/items")
 if not okm or not oki or type(Master)~="table"or type(Items)~="table"then return end
 local ok,items=pcall(Master.get_cached);if not ok or type(items)~="table"or not next(items)then return end
 local t,n={},{}
 for id,it in pairs(items)do if type(it)=="table"and type(it.hud_icon)=="string"and it.weapon_template and (it.item_type=="WEAPON_MELEE"or it.item_type=="WEAPON_RANGED")then
  local main=tostring(id):find("^content/items/weapons/player/")~=nil;t[it.weapon_template]=t[it.weapon_template]or it.hud_icon;t[tostring(id):match("([^/]+)$")]=it.hud_icon
  local okn,label=pcall(Items.display_name,it)
  if okn and type(label)=="string"and label~=""then for _,l in ipairs({label,(label:gsub("[Cc]hordclaw","Transonic Claw"))})do if main or not n[l]then n[l]=it.hud_icon end end end
 end end
 ICONS={t=t,n=n}
end
function W.of(name,tmpl)
 if not ICONS then build()end;if not ICONS then return end
 local path=tmpl and ICONS.t[tmpl]or ICONS.n[name]
 if path and Application and Application.can_get_resource and ready(path)and Application.can_get_resource("material",path)then return path end
end
-- whether an icon asked for is still loading; those on their way are looked at first, so the ones queued behind them get their turn
function W.waiting()
 for path,on in pairs(late)do if on then ready(path)end end
 for path,on in pairs(late)do if not on then ready(path)end end
 return next(late)~=nil
end
-- how many icons have come in after being waited for: a change means a layout made without one is out of date
function W.arrived()W.waiting();return came end
-- a page short of an icon is drawn again soon
function W.redraw(view)if W.waiting()then view.redraw_at=math.min(view.redraw_at or math.huge,(view.now or 0)+.25)end end
return W
