-- whether a saved match counts in games, wins and their bests: the one rule the Overview, Classes and their sources share
local M={}
-- left_out also takes a match a Counting switch leaves out
function M.counted(run,left_out)
 local c=run and run.context
 return c~=nil and not run.discarded and not run.hidden_contributions and (left_out or not run.stats_excluded)and not run.data_only and not c.training_history_test and c.difficulty~="psykhanium"and c.difficulty~="TEST ONLY"and type(run.victory)=="boolean"
end
return M
