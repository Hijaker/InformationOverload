-- Same-shot reference for Efficiency. Caller must prove keyword ownership.
local M={}
local function finite(n)return type(n)=='number'and n==n and math.abs(n)<math.huge end
local function round(n)return math.floor(n+0.5)end
function M.cost(settings,charge,double,free,reduced)
 if free then return 0 end
 local cost
 if settings.use_charge then
  local low,high=settings.ammunition_usage_min,settings.ammunition_usage_max
  if not finite(low)or not finite(high)or not finite(charge)then return end
  cost=round(low+(high-low)*charge)
 else cost=settings.ammunition_usage end
 if not finite(cost)or cost<0 then return end
 if double then cost=round(cost*2)end
 if reduced then cost=round(cost/3)end
 return cost
end
function M.saved(current,actual,baseline)
 if not finite(current)or not finite(actual)or not finite(baseline)or current<0 or actual<0 or baseline<actual then return end
 return math.min(current,baseline)-math.min(current,actual)
end
return M
