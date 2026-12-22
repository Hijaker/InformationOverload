-- Imported Matches Count For Records, on Settings > Data: off, a match imported from Power DI holds no record or best and its estimated
-- clear time counts for nothing; on, it holds them as this PC's own matches do, its estimate counted as a clear time and still shown with ~
local R={KEY="imported_records"}
function R.on()
 local mod=type(get_mod)=="function"and get_mod("information_overload")or nil
 return mod~=nil and type(mod.get)=="function"and mod:get(R.KEY)==true
end
-- a match that may hold a record or best
function R.ranked(run)return not run.imported or R.on()end
-- your kills of one kind in a match: nil where they are not known, as a kind a DOPAMINE save did not hold; any other match's missing kind is a 0
function R.kind(run,k)
 local c,i=run.kill_categories,run.imported;if type(c)~="table"then return nil end
 if c[k]==nil and type(i)=="table"and i.from=="dopamine"then return nil end;return c[k]or 0
end
return R
