-- Replicated Hyper-Critical execution reports use the default damage profile,
-- preserving the triggering melee critical flag. Ordinary weapon kills retain
-- their weapon damage profile; they must never be counted as executions.
local H={}
local Counting;local function counted(run,left_out)if not Counting then local P="InformationOverload/scripts/mods/InformationOverload/match_counting";local mod=type(get_mod)=="function"and get_mod("information_overload")or nil;Counting=mod and type(mod.io_dofile)=="function"and mod:io_dofile(P)or dofile(P..".lua")end;return Counting.counted(run,left_out)end
local Private;local function counting(c)if Private==nil then local mod=type(get_mod)=="function"and get_mod("information_overload");Private=mod and mod.io_dofile and mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/private_games")or false end;if Private then return Private.mode(c)end;return c.mode end
function H.selected(profile)
 local value=profile and profile.talents and profile.talents.broker_passive_melee_crit_instakill
 if type(value)=="table"then value=value.tier end
 if value==nil then return nil end
 return value==true or type(value)=="number"and value>0
end
function H.register(m,id,profile,personal)
 local selected=H.selected(profile);if selected==nil then return end
 m.hyper_critical=m.hyper_critical or {};local row=m.hyper_critical[id]
 if not row then row={selected=selected,kills=0,personal=personal==true};m.hyper_critical[id]=row end
 row.selected=row.selected or selected;return row
end
function H.signature(profile,result,attack_type,critical)
 return profile and profile.name=="default"and result=="died"and attack_type=="melee"and critical==true
end
-- bosses, monsters and captains are never executed
function H.counts(breed)return breed~=nil and not breed.is_boss and not(breed.tags and(breed.tags.monster or breed.tags.captain))end
function H.summary(tracker,patch,mode)
 local out={games=0,total=0,highest=0}
 for _,run in ipairs(tracker.data.run_history or {})do
  local c=run.context or {};local row=run.hyper_critical and run.hyper_critical[tostring(c.character)]
  if c.class=="broker"and (not patch or c.patch==patch)and (not mode or counting(c)==mode)and counted(run)and row and row.selected then
   out.games=out.games+1;out.total=out.total+(row.kills or 0);out.highest=math.max(out.highest,row.kills or 0)
  end
 end
 out.average=out.games>0 and out.total/out.games or 0;return out
end
return H
