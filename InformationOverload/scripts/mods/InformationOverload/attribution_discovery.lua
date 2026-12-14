-- The local player's loadout and class, read once per mission.
return function(loadouts)
 local D={}
 function D.loadout(run,player)
  if run.loadout or not player or not player.profile then return end
  local profile=player:profile()
  if not profile or not profile.archetype or not profile.loadout then return end
  local row=loadouts.capture(profile)
  row.class=type(profile.archetype)=="table"and profile.archetype.name or profile.archetype
  run.loadout=row
 end
 return D
end
