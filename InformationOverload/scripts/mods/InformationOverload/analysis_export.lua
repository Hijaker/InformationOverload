local mod=get_mod("information_overload")
local TeamDamage=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/team_damage")
local Enemies=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/enemy_breakdown")
local Counting=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/match_counting")
local X={}
local Timeline=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/combat_timeline")
X.definitions={status="Observed measurements; research saved before 1.0.4 is not kept",selection="All accepted history",averaging="Enemy kills: equal match denominator including recorded zeroes. Damage/distance: pooled observed events.",missing="Absent fields are Not recorded, never zero. Excluded from new measurement denominators.",partial="Full games and accepted partial results: observed intervals only. Data-only, discarded and hidden contributions excluded. Rejoined segments remain separate."}
X.definitions.engagement_distance="Match-wide matched local report counters, independent of the 256 detailed-group cap. Categories stay separate. Close Range uses strict distance < saved close threshold; a class without curve bands keeps it as its bands alone, and close_range sits only beside curve bands. Curve bands use 0/25/50/75/100% far interpolation weight, with exact close boundary separated. Curve exposure is not talent-attributed damage. Missing distance/kill distance stays outside known-distance denominators. Absent engagement_distance is Not recorded; recording that starts mid-segment covers only subsequent reports."
local function segments(e,out)if e.segments then for _,part in ipairs(e.segments)do segments(part,out)end else out[#out+1]=e end end
X.definitions.peril="Time-weighted distribution of observed Peril, 101 percentage bins plus weighted mean; with a separate 0.5s timestamped timeline from 0.6.7. Sampled about every 0.1s. Consecutive observations of the same active human Psyker only. Local component and replicated HUD sources labelled separately. Missing, absent and incapacitated intervals are not zero. Remote replication may be delayed or quantised; not validated against a second client."
X.definitions.distance_scope="Local player ranged/explosion reports only; range counters independent of attack timing and detailed sample cap. No teammate distance or ordinary melee. Gradients collected only for Zealot, Veteran and Hive Scum regardless of selected talents; other classes use close/non-close. Explosion distance is owner-to-target at report time, not reconstructed at throw time. Per-weapon range attribution can cover fewer reports than the category totals."
function X.summary(segment)
 local out={status=segment.status,weapons={},coverage=segment.coverage,peril=segment.peril,engagement_distance=segment.engagement_distance,distance_definitions=segment.distance_definitions,distance_status=segment.engagement_distance and "observed_reports"or "Not recorded"}
 for id,w in pairs(segment.weapons or {})do out.weapons[id]={label=w.label,engagement_distance=w.engagement_distance}end
 return out
end
function X.live(data,context)
 return {context=context,measurements=data,status="ongoing_observation_not_a_completed_result",summary=X.summary(data)}
end
-- the player's own row, as the other readers find it: marked personal, else the match's character
function X.personal(team,context)
 local me=tostring((context or {}).character);local named
 for id,p in pairs(team and team.members or {})do if type(p)=="table"then if p.personal==true then return id end;if tostring(id)==me then named=named or id end end end
 return named
end
-- each, when given, takes every match's row as it is made, so the caller can write it out and let it go, and may pause there; the enemy
-- summary is then counted a match at a time too, so no step reads more than one match's file
function X.build(runs,filters,each)
 local f=filters or {}
 local ok,enemies
 if each then enemies={selected=0,games=0,enemies={}}
 else ok,enemies=pcall(Enemies.build,runs,f.enemy_group,f.enemy_role,f.enemy_scope);if not ok then enemies={status="Unreadable",error=tostring(enemies)}end end
 local function count(run)
  if not enemies.enemies then return end
  local good,one=pcall(Enemies.build,{run},f.enemy_group,f.enemy_role,f.enemy_scope)
  if not good then enemies={status="Unreadable",error=tostring(one)};return end
  enemies.selected=enemies.selected+one.selected;enemies.games=enemies.games+one.games
  for id,e in pairs(one.enemies)do local row=enemies.enemies[id];if row then row.kills=row.kills+e.kills else enemies.enemies[id]=e end end
 end
 local out={format=2,measurements=true,definitions=X.definitions,filters=filters or {},selected=0,recorded=0,matches={},enemy_summary=enemies}
 -- each match keeps only what its timeline gives, never the timeline itself, and one that cannot be read is listed as unreadable
 local function match(run)
  local row={id=run.id,context=run.context,full=run.full,run_kind=run.run_kind,status=run.measurements and "observed"or "Not recorded",segments={}}
  local timeline=run.combat_timeline
  if timeline then row.damage_buckets=Timeline.buckets(timeline,10);row.best_ten_seconds=Timeline.best_window(timeline,10);row.best_kills_before_damage=Timeline.best_streak(run);row.best_kills_before_health_loss=Timeline.best_health_streak(run)end
  if run.measurements then out.recorded=out.recorded+1;segments(run.measurements,row.segments);row.summaries={};for _,segment in ipairs(row.segments)do row.summaries[#row.summaries+1]=X.summary(segment)end end
  row.damage_capture=TeamDamage.from_run(run);if row.damage_capture then local own=X.personal(row.damage_capture,run.context);row.attribution_coverage={personal_reported_damage=own and TeamDamage.summary(row.damage_capture,own,"total").reported or "Not recorded"}end
  return row
 end
 for _,run in ipairs(runs or {})do
  if each then count(run);out.enemy_summary=enemies end
  if Counting.counted(run)then
   out.selected=out.selected+1;local ok,row=pcall(match,run);if not ok then row={id=run.id,context=run.context,status="Unreadable",error=tostring(row)}end
   if each then each(row)else out.matches[#out.matches+1]=row end
  end
 end;return out
end
return X
