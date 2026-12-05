-- Same-sweep reach reference. Inputs are native budgets and consumed mass, never breed tables.
local M={}
local function finite(n)return type(n)=='number'and n==n and math.abs(n)<math.huge end
function M.budget(attack,impact,modifier,delta,impact_modifier,impact_delta)
 if not finite(attack)or not finite(impact)or not finite(modifier)or not finite(delta)
  or attack<0 or impact<0 or modifier<=0 or delta<0 or modifier<delta then return end
 -- An Impact share (Battering Momentum, 139) leaves the Impact budget the same way; without one the buffed Impact budget is kept.
 if impact_delta then if not finite(impact_modifier)or not finite(impact_delta)or impact_modifier<=0 or impact_delta<0 or impact_modifier<impact_delta then return end;impact=impact/impact_modifier*(impact_modifier-impact_delta)end
 return math.max(attack/modifier*(modifier-delta),impact)
end
function M.breed_stop(settings,special,breed)
 local tags=special and settings.force_abort_breed_tags_special_active or settings.force_abort_breed_tags
 if not breed or not breed.tags or not tags then return false end
 for _,tag in ipairs(tags)do if breed.tags[tag]then return true end end
 return false
end
function M.new()return {targets=0,mass=0,seen={},cases={}}end
function M.contact(s,target,enemy,before,after,live,ceilings,abort,armor,refund,costs,stops)
 if s.invalid then return end
 if not finite(before)or not finite(after)or not(finite(live)or live==math.huge)or live<0 or before<0 or after<before
  or math.abs(before-s.mass)>1e-6 or type(abort)~='boolean'or type(armor)~='boolean'or refund and not costs then s.invalid='native_mass';return end
 local count=0
 for key,limit in pairs(ceilings or {})do
  count=count+1
  if not finite(limit)or limit<0 then s.invalid='baseline';return end
  local c=s.cases[key]
  if not c then
   if s.started then s.invalid='changed_baseline';return end
   c={limit=limit,mass=0,targets=0};s.cases[key]=c
  elseif math.abs(c.limit-limit)>1e-6 then s.invalid='changed_baseline';return end
 end
 if count==0 then s.invalid='baseline';return end
 local existing=0;for _ in pairs(s.cases)do existing=existing+1 end
 if count~=existing then s.invalid='changed_baseline';return end
 local fresh=enemy and not s.seen[target]
 if fresh then s.seen[target]=true;s.targets=s.targets+1 end
 local cost=after-before
 for key,c in pairs(s.cases)do if not c.stopped and not c.invalid then
  local reference_cost=costs and costs[key]
  if reference_cost==nil then reference_cost=cost end
  local reference_stop=stops and stops[key]
  if refund and(not costs or costs[key]==nil)then c.invalid=true;c.invalid_reason='native_refund'
  elseif reference_stop~=nil and type(reference_stop)~='boolean'then c.invalid=true;c.invalid_reason='armor_stop'
  elseif not finite(reference_cost)or reference_cost<0 then c.invalid=true
  else
  c.seen=c.seen or {}
  if enemy and not c.seen[target]then c.seen[target]=true;c.targets=c.targets+1 end
  c.mass=c.mass+reference_cost
  c.hard_stop=c.hard_stop or reference_stop==true
  if c.mass>=c.limit or abort or reference_stop then c.stopped=true end
  end
 end end
 s.mass=after;s.started=true
 s.saturated=s.saturated or abort and after>=live
 s.hard_stop=s.hard_stop or armor or abort and after<live
end
function M.finish(s)
 if s.invalid then return nil,s.invalid end
 if not s.started then return {},'no_contacts'end
 if s.targets==0 then return {},'no_enemy_hits'end
 local out={}
 for key,c in pairs(s.cases)do
  if c.targets>s.targets then return nil,'reference_targets'end
  out[key]={measured=not c.invalid and s.targets>0 and (s.saturated or s.hard_stop or c.hard_stop or s.targets>c.targets)or false,
   actual=s.targets,baseline=c.targets,invalid=c.invalid,reason=c.invalid and (c.invalid_reason or 'consumption')or nil}
 end
 return out
end
return M
