-- whether a saved match counts in games, wins and their bests: the one rule the Overview, Classes and their sources share
local M={}
-- what the pages go through as tables. A match holding anything else there, as only a damaged or edited file brought in does, counts
-- nowhere and is listed nowhere, so one can't empty every page
local FIELDS={"completion_time","completion_markers","timing_diagnostics","incidents","kill_categories","clutches","operative_clutches","boss_kills","boss_operatives","lethality_events","records","enemy_kill_counts"}
local CONTEXT={"modifiers","operative_roster","operative_identities","operative_loadouts","teammates","team_accounts"}
local ROWS={"operative_clutches","boss_operatives","boss_kills","lethality_events"}
local function is(v,kind)return not v or type(v)==kind end
local function each(t,kind)for _,v in pairs(t or {})do if not is(v,kind)then return false end end;return true end
local function sources_ok(e)if not (is(e.sources,"table")and each(e.sources,"table"))then return false end
 for _,s in pairs(e.sources or {})do if s and not is(s.label,"string")then return false end end;return true end
local function check(run)
 local c=run.context;if c~=nil and type(c)~="table"then return false end
 for _,k in ipairs(FIELDS)do if not is(rawget(run,k),"table")then return false end end
 for _,k in ipairs(ROWS)do if not each(rawget(run,k),"table")then return false end end
 local clock,own,clutch=rawget(run,"timing_diagnostics"),rawget(run,"incidents")or {},rawget(run,"clutches")or {}
 if clock and not is(clock.backend,"table")or not is(rawget(run,"kills"),"number")or not each(rawget(run,"kill_categories"),"number")or not is(clutch.episodes,"number")then return false end
 for _,k in ipairs({"personal","team","members"})do if not is(own[k],"table")then return false end end
 if not each(own.members,"table")then return false end;for _,p in pairs(own.members or {})do if p and not is(p.counts,"table")then return false end end
 local mine=own.personal or {};if not is(mine.downs,"number")or not is(mine.deaths,"number")then return false end
 for _,e in pairs(rawget(run,"boss_kills")or {})do if not is(e and e.count,"number")then return false end end
 for _,p in pairs(rawget(run,"operative_clutches")or {})do if p and not is(p.clutches,"table")then return false end end
 for _,e in pairs(rawget(run,"lethality_events")or {})do if e and not sources_ok(e)then return false end end
 if c then for _,k in ipairs(CONTEXT)do if not is(c[k],"table")then return false end end;return each(c.operative_roster,"table")and each(c.operative_identities,"table")and each(c.operative_loadouts,"table")end
 return true
end
-- kept on the mod, as every file that loads this one runs it again and would check every match again
local m=type(get_mod)=="function"and get_mod("information_overload")or nil
local kept=m and type(m.io_sound)=="table"and m.io_sound or setmetatable({},{__mode="k"});if m then m.io_sound=kept end
function M.sound(run)local s=kept[run];if s==nil then s=check(run);kept[run]=s end;return s end
local function whole(run)
 local c=run and run.context
 return c~=nil and not run.discarded and not run.hidden_contributions and not run.data_only and not c.training_history_test and c.difficulty~="psykhanium"and c.difficulty~="TEST ONLY"and type(run.victory)=="boolean"and M.sound(run)
end
-- left_out also takes a match a Counting switch leaves out; one a game patch left partly recorded counts nowhere
function M.counted(run,left_out)return whole(run)and not run.part_lost and (left_out or not run.stats_excluded)end
-- Match History lists every match that counts, and those a game patch left partly recorded
function M.listed(run)return M.counted(run)or whole(run)and run.part_lost~=nil end
return M
