-- Information Overload: a match's squad builds, each under its operative's id, read the same way by every page.
local S={}
-- a match saved from 7 to 27 October keys each build by character name: a name the identities or roster give an id is read under that id,
-- your own name under your character, and a teammate's name nothing gives an id stays its own entry, its class from the teammates list.
-- Returns the entries {id,snap,you,class,legacy} and the same keyed by id; c is the match's context when run holds none.
function S.squad(run,c)
 c=c or run.context or {}
 local mt=getmetatable(run)
 local snaps=(mt and mt.io_loadouts and mt.io_loadouts(run))or c.operative_loadouts or {}
 local roster,identities,teammates=c.operative_roster or {},c.operative_identities or {},c.teammates or {}
 local mine=c.character and tostring(c.character)or c.character_name
 local alias,hint={},{}
 if mine then hint[mine]=c.class;if c.character_name then alias[c.character_name]=mine end end
 for _,group in ipairs({identities,roster})do for id,who in pairs(group)do if type(who)=="table"then id=tostring(id)
  if who.name and alias[who.name]==nil then alias[who.name]=id end
  if hint[id]==nil then hint[id]=who.class end end end end
 local list,by={},{}
 for key,snap in pairs(snaps)do key=tostring(key);local id=alias[key]or key
  if not by[id]and type(snap)=="table"then
   if type(snaps[id])=="table"then snap=snaps[id]end
   local named=type(teammates[key])=="string"and teammates[key]or nil
   local e={id=id,snap=snap,you=id==mine,class=hint[id]or named,legacy=id==key and id~=mine and not roster[id]and not identities[id]and named~=nil}
   by[id]=e;list[#list+1]=e
  end
 end
 return list,by
end
-- each operative's build keyed by id
function S.builds(run,c)
 local _,by=S.squad(run,c);local out={}
 for id,e in pairs(by)do out[id]=e.snap end
 return out
end
return S
