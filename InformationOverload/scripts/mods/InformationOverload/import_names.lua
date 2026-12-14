-- The game's own names for what an imported match records: a danger, a mission's modifiers and the game modes of the missions I/O records,
-- shared by the Power DI conversion and the other mods' one.
local N={}
function N.load(path)local ok,v=pcall(require,path);if ok and type(v)=="table"then return v end end
function N.localized(key)
 if type(key)~="string"or type(Localize)~="function"then return end
 local ok,label=pcall(Localize,key)
 if ok and type(label)=="string"and label~=""and label~=key and not label:find("<unlocalized",1,true)then return label end
end
N.MODES={coop_complete_objective=true,coop=true,havoc=true}
-- a challenge and resistance, from the game's own table where it loads and both are known, else the pairs its missions use
local DANGER={[1]="sedition",[2]="uprising",[3]="malice",[4]="heresy",[5]="damnation"}
function N.danger_name(challenge,resistance)
 local Danger=N.load("scripts/utilities/danger")
 if Danger and type(Danger.danger_by_difficulty)=="function"and resistance then
  local ok,d=pcall(Danger.danger_by_difficulty,challenge,resistance)
  if ok and type(d)=="table"and type(d.name)=="string"and d.name~="undefined"then return d.name end
 end
 if challenge==5 and resistance==5 then return "auric"end
 return DANGER[challenge]
end
-- a list of circumstances as a match names them while played: each and its mutators by their game label, a name the game cannot say left
-- out; and whether any is a Maelstrom
function N.modifiers(chosen)
 local templates=N.load("scripts/settings/circumstance/circumstance_templates")or {}
 local mutators=N.load("scripts/settings/mutator/mutator_templates")or {}
 local out,maelstrom={},false
 for _,id in ipairs(chosen)do
  local t=templates[id];local ui=type(t)=="table"and t.ui or {}
  if type(ui.icon)=="string"and ui.icon:find("maelstrom",1,true)then maelstrom=true end
  local label=N.localized(type(t)=="table"and t.display_name or ui.display_name);if label then out[id]=label end
  for _,m in ipairs(type(t)=="table"and type(t.mutators)=="table"and t.mutators or {})do
   local mt=mutators[m];local l=type(mt)=="table"and N.localized(mt.display_name or mt.name);if l then out[m]=l end
  end
 end
 return out,maelstrom
end
return N
