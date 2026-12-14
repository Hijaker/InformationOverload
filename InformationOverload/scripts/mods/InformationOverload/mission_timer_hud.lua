return function(mod,collectors,Times)
 local Renderer=require("scripts/managers/ui/ui_renderer")
 local S=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/scoreboard")
 local function get(k)return mod:get(k)end
 local scenegraph={};local settings={material_flags=0};local text_options={}
 -- the mod's one UIHud.draw hook: the scoreboard draws from here too
 mod:hook_safe("UIHud","draw",function(hud,_,_,input)
  if not mod:is_enabled()then return end
  if mod.io_scoreboard then mod.io_scoreboard.hud(hud,input)end
  -- the clock is the Tracker's, so the Tracker screen off hides it too
 if not mod.io_display_options().mission_timer or mod:get("screen_tracker")==false then return end
  -- the HUD hiding its own panels, for a cutscene or a free camera, hides the clock with them
  local vis=hud._currently_visible_elements;if vis and vis.HudElementTeamPanelHandler==false then return end
  local seconds=collectors and collectors:timer_seconds();local renderer=hud._ui_renderer
  if not seconds or not renderer or not renderer.gui then return end
  local text=Times.format(seconds)
  -- where the Move screen put it and as big, in UI units on this screen; unmoved, 50 in and 25 down at full size
  local k=renderer.scale or RESOLUTION_LOOKUP.scale or 1
  local x,y,w,h,f=S.timer_box(get,RESOLUTION_LOOKUP.width/k,RESOLUTION_LOOKUP.height/k)
  Renderer.begin_pass(renderer,scenegraph,nil,0,settings)
  -- draw_text scales the box but not the font, so the font is scaled here
  local size=22*f*k
  Renderer.draw_text(renderer,text,size,"proxima_nova_bold",Vector3(x+1,y+1,901),Vector2(w,h),Color(255,0,0,0),text_options)
  Renderer.draw_text(renderer,text,size,"proxima_nova_bold",Vector3(x,y,902),Vector2(w,h),Color(255,235,235,235),text_options)
  Renderer.end_pass(renderer)
 end)
end
