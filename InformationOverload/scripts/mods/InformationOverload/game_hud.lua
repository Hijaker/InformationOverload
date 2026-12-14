-- Information Overload: where the game's own squad panels, weapons and kill feed show, so Move can outline them behind I/O's boxes.
-- In a mission and in the Mourningstar the squad panels are read where the HUD has them now, which follows a mod that moved them
-- (Custom HUD moves them by the HUD's own layout). The weapons exist only in a mission; anywhere else they come from Custom HUD's
-- saved place when it has one, else the game's default. A panel Hud Studio hides is left out: it draws its own in its place.
-- Every figure returned is in Move's screen units (sw by sh); the game lays the HUD out in units of its HUD scale.
local G={}
-- the game's defaults (1.13.4), used when its own definitions cannot be read
local TEAM_DEFAULT={local_player={h="left",v="bottom",size={510,80},position={17,-50}}}
do local y=-50-35-80;for i=1,3 do TEAM_DEFAULT["player_"..i]={h="left",v="bottom",size={380,66},position={17,y}};y=y-(66+16)end end
local PIVOT_DEFAULT={h="right",v="bottom",size={200,80},position={-50,-40}}
-- the kill feed's background node: the notification feed's header width by 250, 50 down from the top left
local FEED_DEFAULT={h="left",v="top",size={470,250},position={0,50}}
-- the weapons as they stack up from the pivot's bottom right: the held weapon at full size, the other weapon, the blitz and a pocketable small
local WEAPONS_W,WEAPONS_H=456,80+3*(50+10)
G.TEAM={"local_player","player_1","player_2","player_3"}
G.NAMES={local_player="Your Operative",player_1="Teammate",player_2="Teammate",player_3="Teammate",weapons="Weapons",kill_feed="Kill Feed"}
-- Hud Studio's names for the panels it can hide
local STUDIO={local_player="player_1",player_1="player_2",player_2="player_3",player_3="player_4",weapons="equipment"}
local function try(fn,...)local ok,v=pcall(fn,...);if ok then return v end end
local function enabled(name)
 local m=type(get_mod)=="function"and try(get_mod,name)
 if type(m)~="table"then return nil end
 if m.is_enabled and try(m.is_enabled,m)==false then return nil end
 return m
end
-- the game's own layout for an element, where it can be read
local function definitions(path)local d=try(require,path);return type(d)=="table"and type(d.scenegraph_definition)=="table"and d.scenegraph_definition or nil end
local function node_default(scenegraph,id,fallback)
 local n=scenegraph and scenegraph[id]
 if type(n)=="table"and type(n.size)=="table"and type(n.position)=="table"then return {h=n.horizontal_alignment,v=n.vertical_alignment,size=n.size,position=n.position}end
 return fallback
end
-- a node placed by its alignment on a screen we by he, in the HUD's units
local function align(n,we,he)
 local w,h=n.size[1],n.size[2];local px,py=n.position[1]or 0,n.position[2]or 0
 local x=n.h=="right"and we-w+px or n.h=="center"and (we-w)/2+px or px
 local y=n.v=="bottom"and he-h+py or n.v=="center"and (he-h)/2+py or py
 return x,y,w,h
end
-- the HUD scale the game draws the HUD at, over the scale Move draws at
function G.ratio(k)
 local hs
 local Hud=try(require,"scripts/utilities/ui/hud");if type(Hud)=="table"and Hud.hud_scale then hs=try(Hud.hud_scale)end
 if type(hs)~="number"then
  local save=Managers and Managers.save;local data=save and try(save.account_data,save);local pct=type(data)=="table"and data.interface_settings and data.interface_settings.hud_scale or 100
  hs=(RESOLUTION_LOOKUP and RESOLUTION_LOOKUP.scale or 1)*pct/100 end
 return hs/(k or 1)
end
local function hud_element(name)
 local ui=Managers and Managers.ui;local hud=ui and ui._hud;if type(hud)~="table"or not hud.element then return nil end
 local e=try(hud.element,hud,name);return type(e)=="table"and e or nil
end
-- where a node shows now, if the HUD has it
local function live(e,id)
 local sg=e and e._ui_scenegraph;local n=type(sg)=="table"and rawget(sg,id)
 local p,s=type(n)=="table"and n.world_position,type(n)=="table"and n.size
 if p and s and p[1]and p[2]and s[1]and s[2]then return p[1],p[2],s[1],s[2]end
end
-- Custom HUD's saved place for a node, its top left corner in the HUD's units
local function custom(saved,element,id,w,h)
 local n=saved and saved[element.."|"..id];if type(n)~="table"then return nil end
 if n.is_hidden then return false end
 local x,y=n.x or (n.position and n.position[1]),n.y or (n.position and n.position[2]);if type(x)~="number"or type(y)~="number"then return nil end
 local size=type(n.size)=="table"and n.size or {};return x,y,size[1]or w,size[2]or h
end
local function studio_hidden(studio,id)
 if not studio then return false end
 local vanilla=try(function()return studio.hud_studio_session.canvas().vanilla end)
 return type(vanilla)=="table"and vanilla[STUDIO[id]]==false
end
-- The outlines: {id,name,x,y,w,h} in Move's units, for a screen sw by sh drawn at scale k
function G.boxes(sw,sh,k)
 local r=G.ratio(k);local we,he=sw/r,sh/r;local out={}
 local studio=enabled("hud_studio");local ch=enabled("custom_hud");local saved=ch and try(ch.get,ch,"saved_node_settings");if type(saved)~="table"then saved=nil end
 local function add(id,x,y,w,h)if x and not studio_hidden(studio,id)then out[#out+1]={id=id,name=G.NAMES[id],x=x*r,y=y*r,w=w*r,h=h*r}end end
 local team=hud_element("HudElementTeamPanelHandler");local team_sg=not team and definitions("scripts/ui/hud/elements/team_panel_handler/hud_element_team_panel_handler_definitions")
 if not (team and team._is_hidden)then
  for _,id in ipairs(G.TEAM)do
   local x,y,w,h=live(team,id)
   if not x and not team then local d=node_default(team_sg,id,TEAM_DEFAULT[id]);local dx,dy,dw,dh=align(d,we,he);x,y,w,h=custom(saved,"HudElementTeamPanelHandler",id,dw,dh);if x==nil then x,y,w,h=dx,dy,dw,dh end end
   if x then add(id,x,y,w,h)end
  end
 end
 local weapons=hud_element("HudElementPlayerWeaponHandler")
 if not (weapons and weapons._is_hidden)then
  local x,y,w,h=live(weapons,"weapon_pivot")
  if not x then local d=node_default(definitions("scripts/ui/hud/elements/player_weapon_handler/hud_element_player_weapon_handler_definitions"),"weapon_pivot",PIVOT_DEFAULT)
   local dx,dy,dw,dh=align(d,we,he);x,y,w,h=custom(saved,"HudElementPlayerWeaponHandler","weapon_pivot",dw,dh);if x==nil then x,y,w,h=dx,dy,dw,dh end end
  -- the weapons stack up and out to the left from the pivot's bottom right corner
  if x then add("weapons",x+w-WEAPONS_W,y+h-WEAPONS_H,WEAPONS_W,WEAPONS_H)end
 end
 local feed=hud_element("HudElementCombatFeed")
 if not (feed and feed._is_hidden)then
  local x,y,w,h=live(feed,"background")
  if not x then local d=node_default(definitions("scripts/ui/hud/elements/combat_feed/hud_element_combat_feed_definitions"),"background",FEED_DEFAULT)
   local dx,dy,dw,dh=align(d,we,he);x,y,w,h=custom(saved,"HudElementCombatFeed","background",dw,dh);if x==nil then x,y,w,h=dx,dy,dw,dh end end
  if x then add("kill_feed",x,y,w,h)end
 end
 return out
end
return G
