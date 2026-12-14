-- Keep Private Games Separate, on Settings > Counting, the one place that decides which mode a private game counts in: on, as it ships,
-- its own Private mode; off, its real mode with the rest. Its context keeps the real mode either way. A SoloPlay match counts as one
local R={KEY="keep_private_games_separate",OLD_KEY="count_private_games",MODE="private"}
local function dmf()
 local mod=type(get_mod)=="function"and get_mod("information_overload")or nil
 return mod~=nil and type(mod.get)=="function"and mod or nil
end
-- true when private games count in their real mode
function R.on()local mod=dmf();return mod~=nil and mod:get(R.KEY)==false end
-- once: the old Count Private Games switched on becomes this switched off
function R.carry_over()
 local mod=dmf();if mod==nil or type(mod.set)~="function"or mod:get(R.OLD_KEY)~=true then return end
 mod:set(R.KEY,false);mod:set(R.OLD_KEY,nil)
end
function R.is(c)return type(c)=="table"and (c.private_game==true or c.solo==true)end
function R.mode(c)
 if type(c)~="table"then return nil end
 if R.is(c)and not R.on()then return R.MODE end
 return c.mode
end
-- once: a private game an older build kept as data only counts as a public one does, one left part way as a loss. How many moved
function R.migrate(data)
 if type(data)~="table"or data.private_mode_v1 then return 0 end
 local moved=0
 for _,run in ipairs(type(data.run_history)=="table"and data.run_history or {})do local c=run.context
  if run.private_counted==nil and run.data_only and type(c)=="table"and c.private_game==true and not c.solo and (type(run.victory)=="boolean"or run.victory==nil and run.interrupted==true)and not run.discarded and not run.hidden_contributions then
   run.data_only=nil;run.private_counted=run.victory==nil and "left"or true;if run.victory==nil then run.victory=false end;moved=moved+1 end
 end
 data.private_mode_v1=true
 return moved
end
return R
