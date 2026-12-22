-- Measure only elapsed native reload action segments, including partial/cancelled actions.
return function(observer,engine,own,active,mod)
 local limits=require('scripts/settings/action/action_handler_settings').gameplay_time_scale_limits
 local wield_kinds={wield=true,ranged_wield=true,unwield=true,unwield_to_previous=true,unwield_to_specific=true}
 local pending=setmetatable({},{__mode='k'});local running=setmetatable({},{__mode='k'});local failed={}
 local function pack(...)return {n=select('#',...),...}end
 local function safe(kind,fn,...)
  local ok,value=pcall(fn,...);if ok then return value end
  if not failed[kind]then failed[kind]=true;mod:error('Attribution reload %s: %s',kind,tostring(value))end
 end
 local function start(handler,settings,actual)
  if handler._unit~=own()or not active()then return end
  local data=ScriptUnit.has_extension(handler._unit,'unit_data_system');if data and data.is_resimulating then return end
  local used={};for _,stat in ipairs(settings.time_scale_stat_buffs or {})do used[stat]=true end
  -- the game applies wield_speed by action kind, not through time_scale_stat_buffs
  if wield_kinds[settings.kind]then local swap={wield_speed=true};for k in pairs(used)do swap[k]=true end;engine.observe('swap','local',{used=swap},engine.snapshot(own()))end
  if not used.reload_speed or not engine.reload_wants()then return end
  local stats=handler._buff_extension:stat_buffs();local sum,count=0,0
  for _,stat in ipairs(settings.time_scale_stat_buffs)do if stats[stat]then sum=sum+stats[stat];count=count+1 end end
  local handling=handler._weapon_extension and handler._weapon_extension:weapon_handling_template()or {}
  local cap=NetworkConstants.action_time_scale
  local rows=pending[handler]or {};pending[handler]=rows
  rows[settings]={snapshot=engine.snapshot(own(),false,nil,nil,nil,'reload'),scale={modifier=sum-(count-1),handling=handling.time_scale or 1,actual=actual,min=cap.min,max=math.min(cap.max,limits[settings.kind]or cap.max)}}
 end
 observer:wrap('ActionHandler','_calculate_time_scale',function(func,handler,settings,...)
  local result=pack(func(handler,settings,...));safe('start',start,handler,settings,result[1]);return unpack(result,1,result.n)
 end)
 local function advance(handler,data,action,t)
  if not running[data]and not pending[handler]then return end
  if handler._unit~=own()or not engine.reload_wants()or not active()then pending[handler]=nil;running[data]=nil;return end
  local unit_data=ScriptUnit.has_extension(handler._unit,'unit_data_system');if unit_data and unit_data.is_resimulating then return end
  local component=data.component;local row=running[data]
  if not row or row.started~=component.start_t then
   local settings=action:action_settings();local fresh=pending[handler]and pending[handler][settings]
   if fresh then
    pending[handler][settings]=nil;if not next(pending[handler])then pending[handler]=nil end
    -- Component storage may round the native scale; this is the value driving the action.
    row=fresh;row.scale.actual=component.time_scale;row.started=component.start_t;row.last=component.start_t;row.settings=settings;running[data]=row
   -- a rollback restarted this reload without a live start: the kept row carries on from the new start
   elseif row and row.settings==settings then row.started=component.start_t;row.last=math.max(row.last,component.start_t)
   else return end
  end
  local stop=component.is_infinite_duration and t or math.min(t,component.end_t)
  local elapsed=stop-row.last
  if elapsed>0 then engine.reload(elapsed,component.time_scale==row.scale.actual and row.snapshot or nil,row.scale)end
  row.last=math.max(row.last,stop)
 end
 observer:wrap('ActionHandler','_update_action',function(func,handler,data,action,dt,t,...)
  safe('progress',advance,handler,data,action,t)
  return func(handler,data,action,dt,t,...)
 end)
 local function finish(handler,data,t)
  if data.running_action then safe('finish',advance,handler,data,data.running_action,t)end
  -- a resimulated finish may be undone by the replay, so the row waits for a live finish
  local unit_data=ScriptUnit.has_extension(handler._unit,'unit_data_system')
  if not (unit_data and unit_data.is_resimulating)then running[data]=nil end
 end
 observer:wrap('ActionHandler','_finish_action',function(func,handler,data,reason,detail,t,...)
  safe('finish',finish,handler,data,t)
  return func(handler,data,reason,detail,t,...)
 end)
end
