-- Observe the finite native attack calculation before keyword overrides it.
return function(observer,engine,own,active,mod)
 local Profile=require('scripts/utilities/attack/damage_profile')
 local Power=require('scripts/utilities/attack/power_level')
 local Settings=require('scripts/settings/damage/power_level_settings')
 local current,last;local sequence=0;local reported=false
 local function pack(...)return {n=select('#',...),...}end
 local function report(err)if not reported then reported=true;mod:error('Attribution native budget: %s',tostring(err))end end
 local function eligible(critical,unit,kind)
  if not critical or not active()or unit~=own()or not engine.manstopper_wants(kind)then return false end
  local data=ScriptUnit.has_extension(unit,'unit_data_system')
  return not(data and data.is_resimulating)
 end
 observer:wrap(Power,'scale_power_level_to_power_type_curve',function(func,level,kind,stats,attack_type,...)
  local c=current
  if not c or kind~='cleave'or attack_type~=c.kind then return func(level,kind,stats,attack_type,...)end
  local result=pack(func(level,kind,stats,attack_type,...))
  local ok,err=pcall(function()
   stats=stats or {}
   local smite=c.profile.psyker_smite and stats.psyker_smite_max_hit_mass_attack_modifier or 1
   local melee=c.kind=='melee'and stats.max_melee_hit_mass_attack_modifier or 1
   local ranged=c.kind=='ranged'and stats.ranged_max_hit_mass_attack_modifier or 1
   c.modifier=(stats.max_hit_mass_attack_modifier or 1)+(smite or 1)+(melee or 1)+(ranged or 1)-3
   c.ready=true
  end)
  if not ok then report(err)end
  return unpack(result,1,result.n)
 end)
 observer:wrap(Power,'power_level_percentage',function(func,...)
  local c=current
  if not c or not c.ready or c.percent_read then return func(...)end
  local result=pack(func(...));c.percent=result[1];c.percent_read=true
  return unpack(result,1,result.n)
 end)
 observer:wrap(Profile,'max_hit_mass',function(func,profile,power,charge,lerps,critical,unit,kind,...)
  local ok,wanted=pcall(eligible,critical,unit,kind);if not ok then report(wanted)end
  if not ok or not wanted then return func(profile,power,charge,lerps,critical,unit,kind,...)end
  sequence=sequence+1;local c={sequence=sequence,profile=profile,kind=kind};local previous=current;current=c
  local result=pack(pcall(func,profile,power,charge,lerps,critical,unit,kind,...));current=previous
  if not result[1]then error(result[2],0)end
  local output=Settings.cleave_output
  local done,err=pcall(function()if output and type(c.percent)=='number'and type(c.modifier)=='number'then c.attack=(output.min+(output.max-output.min)*c.percent)*c.modifier end end)
  if not done then report(err)end
  c.impact=result[3];last=c
  return unpack(result,2,result.n)
 end)
 return {sequence=function()return sequence end,read=function(before,profile,kind)
  if last and sequence==before+1 and last.sequence==sequence and last.profile==profile and last.kind==kind then return last end
 end}
end
