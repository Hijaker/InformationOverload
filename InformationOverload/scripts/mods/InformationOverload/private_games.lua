-- Count Private Games, on Settings > Counting, the one place that decides whether a private game counts. Off, a private game is kept as data
-- only, out of every statistic; on, it counts as a public match does: a saved private game that counts carries private_counted, which off
-- takes back. Match History's Private mode lists them, counted or not
local R={KEY="count_private_games"}
function R.on()
 local mod=type(get_mod)=="function"and get_mod("information_overload")or nil
 return mod~=nil and type(mod.get)=="function"and mod:get(R.KEY)==true
end
-- whether Match History's Private mode lists a saved private game: one that counts, and one kept as data only while Count would count it, with
-- a result or left part way; one a mission kept as data only on its own, I/O switched off in it, stays out as a public one does
function R.listed(run)
 if not run.data_only then return true end
 return run.private_counted==nil and not run.context.solo and (type(run.victory)=="boolean"or run.victory==nil and run.interrupted==true)
end
-- a private game kept as data only, as it is while the switch is off
function R.held(c)return type(c)=="table"and c.private_game==true and not R.on()end
-- each saved private game follows the switch: on, one kept as data only with its result counts, and one left part way counts as a public
-- one left part way does, as a loss; off, every one that counted goes back to data only, its result as it was. One a mission kept as data only on its own, I/O switched off in it, is marked false and left so, and
-- SoloPlay's history keeps its own rule. How many moved
function R.follow(data)
 local on,moved=R.on(),0
 for _,run in ipairs(type(data)=="table"and type(data.run_history)=="table"and data.run_history or {})do local c=run.context
  if on then
   if run.private_counted==nil and run.data_only and type(c)=="table"and c.private_game==true and not c.solo and (type(run.victory)=="boolean"or run.victory==nil and run.interrupted==true)and not run.discarded and not run.hidden_contributions then
    run.data_only=nil;run.private_counted=run.victory==nil and "left"or true;if run.victory==nil then run.victory=false end;moved=moved+1 end
  elseif run.private_counted==true or run.private_counted=="left"then if run.private_counted=="left"then run.victory=nil end;run.data_only=true;run.private_counted=nil;moved=moved+1 end
 end
 return moved
end
-- a private game saved while the switch is on
function R.mark(run)if type(run)=="table"and type(run.context)=="table"and run.context.private_game==true and R.on()then run.private_counted=not run.data_only end end
return R
