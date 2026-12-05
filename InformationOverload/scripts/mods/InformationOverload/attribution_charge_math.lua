-- Same-charge threshold estimate using the native linear progress mapping.
local M={}
local function finite(n)return type(n)=='number'and n==n and math.abs(n)<math.huge end
function M.saved(duration,total,own,min,max)
 if not finite(duration)or not finite(total)or not finite(own)or not finite(min)or not finite(max)
  or duration<=0 or total<=0 or total-own<=0 or own>0 or min<0 or min>=1 or max<=min or max>1 then return end
 local fraction=(max-min)/(1-min)
 return duration*fraction*(-own)
end
return M
