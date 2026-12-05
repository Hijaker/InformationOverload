-- Per-ray references, united per shot. Native capture supplies costs and stop inputs.
local P={}
local function finite(n)return type(n)=='number'and n==n and math.abs(n)<math.huge end
local function count(set)local n=0;for _ in pairs(set)do n=n+1 end;return n end
local function merge(a,b)for unit in pairs(b)do a[unit]=true end end
function P.new(keys)
 local s={actual={},cases={}}
 for key in pairs(keys)do s.cases[key]={baseline={},opportunity=false}end
 return s
end
function P.ray(s,attack,impact,overrides)
 local r={actual={},cases={}}
 for key in pairs(s.cases)do
  local override=overrides and overrides[key];local a=override and override.attack or attack;local i=override and override.impact or impact
  r.cases[key]={attack=a,impact=i,baseline={},invalid=not finite(a)or not finite(i)or a<0 or i<0}
 end
 return r
end
function P.contact(r,target,enemy,alive,costs,armor,destroy,actual_stop)
 if r.closed then return end
 if r.actual_stopped then r.invalid=true;return end
 if type(alive)~='boolean'or type(armor)~='boolean'or type(destroy)~='boolean'or type(actual_stop)~='boolean'then r.invalid=true;return end
 if enemy then r.actual[target]=true end
 r.actual_stopped=r.actual_stopped or actual_stop
 for key,c in pairs(r.cases)do if not r.invalid and not c.invalid and not c.stopped then
  local cost=costs and costs[key]
  if not finite(cost)or cost<0 then c.invalid=true else
   if enemy then c.baseline[target]=true end
   c.attack=math.max(0,c.attack-cost);c.impact=math.max(0,c.impact-cost)
   c.stopped=destroy or alive and(c.attack<=0 and c.impact<=0 or armor)
  end
 end end
end
function P.close_ray(s,r)
 if not r or r.closed then return end;r.closed=true
 merge(s.actual,r.actual);local actual=count(r.actual)
 for key,c in pairs(r.cases)do local out=s.cases[key]
  if actual>0 then
   out.invalid=out.invalid or r.invalid or c.invalid
   merge(out.baseline,c.baseline)
   out.opportunity=out.opportunity or r.actual_stopped or actual>count(c.baseline)
  end
 end
end
function P.finish(s)
 local out={};local actual=count(s.actual)
 for key,c in pairs(s.cases)do local baseline=count(c.baseline)
  out[key]={actual=actual,baseline=baseline,invalid=c.invalid,
   measured=not c.invalid and actual>0 and(c.opportunity or actual>baseline)or false}
 end
 return out
end
return P
