-- Complete-activation reference; never reopen an exhausted baseline.
local M={}
local function finite(n)return type(n)=='number'and n==n and math.abs(n)<math.huge end
function M.new()return {used=0,extra=0,expected=0}end
function M.consume(s,before,after,base,total,own)
 if s.invalid then return end
 if not finite(before)or not finite(after)or before~=s.expected or after<before or after>before+1 then s.invalid=true;return end
 if after==before then return end
 if not finite(base)or not finite(total)or not finite(own)or own<0 or total<own then s.invalid=true;return end
 local baseline=base+total-own
 if baseline<=0 or s.baseline and math.abs(s.baseline-baseline)>1e-6 then s.invalid=true;return end
 s.baseline=baseline;s.expected=after;s.used=s.used+1
 if s.stopped then s.extra=s.extra+1 end
 if after>=baseline then s.stopped=true end
end
return M
