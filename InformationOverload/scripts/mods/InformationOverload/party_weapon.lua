local W={};local cached=setmetatable({},{__mode="k"})
function W.profiles(template)
 if type(template)~="table"then return {}end;if cached[template]then return cached[template]end
 local result,seen={},{};local count=0
 local function walk(t,depth)
  if type(t)~="table"or seen[t]or depth>10 or count>20000 then return end;seen[t]=true;count=count+1
  for key,v in pairs(t)do
   if type(key)=="string"and key:find("damage_profile",1,true)then
    if type(v)=="table"then result[v]=true;if v.name then result[v.name]=true end
    elseif type(v)=="string"then result[v]=true end
   end
   if type(v)=="table"then walk(v,depth+1)end
  end
 end;walk(template,0)
 -- the staff's held lightning ticks from a buff the template only names
 if result.default_chain_lighting_attack then result.default_chain_lighting_interval=true end
 cached[template]=result;return result
end
function W.matches(template,profile)
 local set=W.profiles(template);return set[profile]==true or type(profile)=="table"and set[profile.name]==true
end
function W.slot(template)
 for _,keyword in ipairs(template.keywords or {})do
  if keyword=="melee"or keyword=="ranged"then return keyword end
 end
end
local function ranged_bash(slot,kind)
 return slot=="ranged" and kind=="melee"
end
function W.action_special(template,action,slot,kind,name)
 action=action or {}
 name=name or action.name
 return ranged_bash(slot,kind) or action.kind=="melee_explosive"
  or (action.start_input or ""):match("^special_action")~=nil
  or name~=nil and (name==template.special_action_name or name:find("_special",1,true)~=nil)
  or type(action.damage_profile)=="table"and action.damage_profile.weapon_special==true
end
-- the shell a shotgun loads by its special action, as its firing keeps it; a double-barrel shot kept the same way is no loaded special
local loads=setmetatable({},{__mode="k"})
function W.special_shell(template,action)
 local fire=type(action)=="table"and action.fire_configuration;local shell=type(fire)=="table"and fire.shotshell_special
 if type(shell)~="table"or type(template)~="table"then return nil end
 if loads[template]==nil then loads[template]=false;for _,a in pairs(template.actions or {})do if a.kind=="ranged_load_special"then loads[template]=true end end end
 return loads[template]and shell or nil
end
-- a profile a weapon deals by the shell, whose pellets report once for each body part they struck
local shells=setmetatable({},{__mode="k"})
function W.shell(template,profile)
 if type(template)~="table"or type(profile)~="table"then return false end
 local set=shells[template]
 if not set then set={};shells[template]=set;for _,a in pairs(template.actions or {})do if a.kind=="shoot_pellets"then for p in pairs(W.profiles(a))do set[p]=true end end end end
 return set[profile]==true or set[profile.name]==true
end
-- Uncorrelated reports can still identify a weapon when exactly one equipped
-- template owns the profile. Powered variants sharing a profile stay unknown.
local special_profiles=setmetatable({},{__mode="k"})
local function special_mode(template,profile)
 local modes=special_profiles[template]
 if not modes then
  modes={}
  local function mark(profiles,mode)
   for p in pairs(profiles)do
    local previous=modes[p]
    if previous==nil then modes[p]=mode elseif previous~=mode then modes[p]="unknown"end
   end
  end
  for name,action in pairs(template.actions or {})do
   local special=W.action_special(template,action,nil,nil,name)
   if special then mark(W.profiles(action),true)
   else
    for key,value in pairs(action)do
     if type(key)=="string" and key:find("damage_profile",1,true)then
      mark(W.profiles({[key]=value}),key:find("special",1,true)~=nil)
     elseif type(value)=="table" then
      local shell=key=="fire_configuration"and W.special_shell(template,action)
      if shell then
       local rest={};for k,v in pairs(value)do if k~="shotshell_special"then rest[k]=v end end
       mark(W.profiles(rest),false);mark(W.profiles(shell),true)
      else mark(W.profiles(value),type(key)=="string"and key:find("special",1,true)~=nil)end
     end
    end
   end
  end
  special_profiles[template]=modes
 end
 local mode=modes[profile]
 if mode==nil and type(profile)=="table"then mode=modes[profile.name]end
 if type(mode)=="boolean"then return mode end
end
-- the weapon shouts the game reports with no attack type
W.UNTYPED={maul_2h_p1_m1_special_shout=true,powermaul_shield_block_special=true}
function W.damage_slot(info,profile,kind)
 -- Force Greatsword wind slash is emitted by a buff after the swing.
 local tweaks=info.melee_template and info.melee_template.weapon_special_tweak_data
 if tweaks and W.matches(tweaks.slash_settings,profile)then return "melee",true end
 if kind~="melee"and kind~="ranged"and kind~="explosion"and kind~="arc"and kind~="shout"and not (kind==nil and profile and W.UNTYPED[profile.name])then return end
 local melee,ranged=W.matches(info.melee_template,profile),W.matches(info.ranged_template,profile)
 if melee==ranged then return end
 local slot=melee and "melee"or "ranged"
 if ranged_bash(slot,kind)then return slot,true end
 return slot,special_mode(info[slot.."_template"],profile)
end
-- a squad hit's weapon name, by the same slot rule as the local player's damage
function W.attribute(info,profile,kind)
 local slot=W.damage_slot(info,profile,kind);return slot and info[slot]
end
-- whether the action in hand is a swing whose blade can stick in an enemy and saw it, reporting it many times
function W.saws(component,current_template)
 local a=current_template.actions and current_template.actions[component.current_action_name]
 return a~=nil and (a.hit_stickyness_settings~=nil or a.hit_stickyness_settings_special_active~=nil)
end
function W.group(info,profile,kind,component,current_template)
 if kind~="melee"or not component or current_template~=info.melee_template then return nil end
 local name=component.current_action_name;local start=component.start_t
 local settings=type(current_template)=="table"and current_template.actions and current_template.actions[name]
 if type(start)~="number"or type(name)~="string"or not W.matches(settings,profile)then return nil end
 return tostring(component.template_name)..":"..name..":"..string.format("%.17g",start)
end
return W
