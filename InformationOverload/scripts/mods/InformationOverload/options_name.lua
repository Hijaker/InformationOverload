-- the name in the mod list, repainting the drawn text only; the display name DMF sorts and selects by stays plain
-- Heat: the name warms from its own colour to amber to red, then a bright band runs back across it right to left,
-- breaking the letters under it into code, and they land in their own colour
return function(mod)
local O={}
local JUNK="#%&$@01<>/*+=?"
local AMBER,RED,HOT={255,160,60},{232,64,52},{255,240,214}
-- the list's own text colour, read from the game; nil below means "leave it its own colour", so hover still lights it
local OWN={216,229,207}
local claimed=setmetatable({},{__mode="k"})
local last=-1
local function rnd(t,i)local x=math.sin(t*12.9898+i*78.233)*43758.5453;return x-math.floor(x)end
local function writer()
 local out,current={},nil
 return function(ch,c)
  if c then local code=c[1]..","..c[2]..","..c[3];if code~=current then out[#out+1]="{#color("..code..")}";current=code end
  elseif current then out[#out+1]="{#reset()}";current=nil end
  out[#out+1]=ch
 end,function()out[#out+1]="{#reset()}";return table.concat(out)end
end
local function between(a,b,f)return {math.floor(a[1]+(b[1]-a[1])*f+.5),math.floor(a[2]+(b[2]-a[2])*f+.5),math.floor(a[3]+(b[3]-a[3])*f+.5)}end
-- 74 ticks: 48 heating, 17 venting, 9 resting on its own colour
local CYCLE,VENT=74,17
function O.heat(t)
 local k=t%CYCLE
 if k==0 or k>=48 then return nil end
 if k<24 then return between(OWN,AMBER,k/24)end
 return between(AMBER,RED,(k-24)/23)
end
function O.named(t,text)
 local put,done=writer()
 local e,n=t%CYCLE-48,#text
 if e<0 or e>=VENT then put(text,O.heat(t));return done()end
 local pos=n+1-e*(n+3)/VENT
 for i=1,n do
  local ch,j=text:sub(i,i),i-1
  local b=math.max(0,1-math.abs(j-pos)/2.2)
  local base=j>pos and OWN or RED
  local c
  if b>0 or base==RED then c=between(base,HOT,b)end
  if b>.3 and ch~=" "then local m=1+math.floor(rnd(t,i)*#JUNK);ch=JUNK:sub(m,m)end
  put(ch,c)
 end
 return done()
end
-- a pinned mod's name keeps the pin DMF draws in front of it, by DMF's own helper
local pin
local function pinned(text)
 if pin==nil then local ok,u=pcall(function()return get_mod("DMF"):io_dofile("dmf/scripts/mods/dmf/modules/ui/options/options_display_utils")end);pin=ok and type(u)=="table"and u.pinned_category_name or false end
 return pin and pin(text)or text
end
-- the list entry is found by its mod rather than its text, as a pinned name reads differently
local function mine(content)local e=content and content.entry;return e~=nil and e.mod_name==mod:get_name()and type(e.display_name)=="string"end
-- SortModMenu's Remove Colors & Glyphs from Mod Names, when on, leaves this name plain like the rest
local function plain()local ok,on=pcall(function()local s=get_mod("SortModMenu");return s~=nil and s:is_enabled()and s:get("modname_cleaned")==true end);return ok and on end
local broken
local function paint(self)
 local now=Application.time_since_launch()
 if now-last<.12 then return end
 last=now
 if plain()then O.off();return end
 local t=math.floor(now/.12)
 for _,widget in ipairs(self._category_content_widgets or {})do
  local content=widget.content
  if mine(content)then claimed[content]=true;local e=content.entry
   local text=O.named(t,e.display_name);content.text=e.is_favorited and pinned(text)or text end
 end
end
-- every view's update runs this, so a fault in it is told once and the name then left as DMF draws it
mod:hook_safe("BaseView","update",function(self)
 if broken or self.view_name~="dmf_options_view"then return end
 local ok,err=pcall(paint,self);if not ok then broken=true;mod:error("I/O mod list name: %s",tostring(err));pcall(O.off)end
end)
-- switched off, the hook no longer runs, so each name it painted is put back as DMF draws it
function O.off()for content in pairs(claimed)do local e=content.entry;if e and e.display_name then content.text=e.is_favorited and pinned(e.display_name)or e.display_name end end;claimed=setmetatable({},{__mode="k"})end
return O
end
