-- Observe selected native buff instances; recurring methods are not globally hooked.
return function(observer,settings)
 local R={};local enabled=false;local watched={};local own_unit
 local own_templates,enemy_templates,resource_templates,reducer_only,context_only,stack_reads={},{},{},{},{},{}
 local function weak()return setmetatable({},{__mode='k'})end
 local instances,attached,cache,inputs=weak(),weak(),weak(),weak()
 local active_buff;local errors={}
 local function fault(kind,err)if not errors[kind]then errors[kind]=true;observer:error('Attribution %s: %s',kind,tostring(err))end end
 local function pack(...)return {n=select('#',...),...}end
 local function name(buff)return buff._template_name or buff._template and buff._template.name end
 local function wanted(buff)
  if rawget(buff,'__deleted')then return false end
  local n=name(buff);if not watched[n]then return false end
  if not own_unit then return true end
  local context=buff._template_context or {}
  return context.unit==own_unit and own_templates[n]or context.unit~=own_unit and enemy_templates[n]
 end
 local function safe(kind,fn,...)
  local ok,value=pcall(fn,...);if ok then return value end;fault(kind,value)
 end
 -- the reducer runs every frame, so each buff keeps one input table and one cache entry, overwritten in place
 local function before(buff,stats)
  local keys=watched[name(buff)];if not keys or not next(keys)then return end
  local previous=inputs[buff];if not previous then previous={};inputs[buff]=previous end
  for stat in pairs(keys)do previous[stat]=stats[stat]or settings.stat_buff_type_base_values[stat]or 0 end
  return previous
 end
 local function after(buff,stats,previous)
  local entry=cache[buff];if not entry then entry={values={}};cache[buff]=entry end
  local values=entry.values;local unknown=false
  for stat,old in pairs(previous)do
   local new=stats[stat]or settings.stat_buff_type_base_values[stat]or 0
   if settings.stat_buff_types[stat]=='multiplicative_multiplier'then values[stat]=old~=0 and new/old-1 or nil;if old==0 then unknown=true end
   else values[stat]=new-old end
  end
  local stacks
  if (not reducer_only[name(buff)]or stack_reads[name(buff)])and type(buff.stat_buff_stacking_count)=='function'then stacks=safe('stack read',buff.stat_buff_stacking_count,buff)end
  entry.stacks=stacks;entry.unknown=unknown
 end
 local attach
 local function detach()
  for buff,methods in pairs(attached)do for method,entry in pairs(methods)do
   -- A later owner's instance override is left intact.
   if rawget(buff,method)==entry.wrapper then rawset(buff,method,entry.original)end
  end end
  attached=weak()
 end
 local function install(buff,method,callback)
  local original=buff[method];if type(original)~='function'then return end
  local wrapper=function(...)return callback(original,...)end
  local methods=attached[buff]or {};attached[buff]=methods
  methods[method]={original=rawget(buff,method),wrapper=wrapper};rawset(buff,method,wrapper)
 end
 -- the results pass straight through, so a frame's reduce builds no table
 local function reduced(buff,stats,previous,...)
  if previous then safe('buff read',after,buff,stats,previous)end
  return ...
 end
 local function reduce(func,buff,stats,t,...)
  if not enabled or not wanted(buff)then return func(buff,stats,t,...)end
  local previous=safe('buff input',before,buff,stats)
  return reduced(buff,stats,previous,func(buff,stats,t,...))
 end
 local function update(func,buff,...)
  if not enabled or not wanted(buff)then return func(buff,...)end
  local previous=active_buff;active_buff=buff
  local captured
  if not context_only[name(buff)]and R.before_update then captured=safe('update input',R.before_update,buff)end
  local result=pack(func(buff,...));active_buff=previous
  if captured~=nil and R.after_update then safe('update output',R.after_update,buff,captured)end
  return unpack(result,1,result.n)
 end
 local function proc(func,buff,...)
  if not enabled or not wanted(buff)then return func(buff,...)end
  local previous=active_buff;active_buff=buff
  local captured=R.before_proc and safe('proc input',R.before_proc,buff)
  local result=pack(func(buff,...));active_buff=previous
  if captured~=nil and R.after_proc then safe('proc output',R.after_proc,buff,captured)end
  if not context_only[name(buff)]and R.on_proc and type(result[2])=='table'then safe('proc',R.on_proc,buff,result[2])end
  return unpack(result,1,result.n)
 end
 local function refresh(func,buff,t,previous,...)
  local result=pack(func(buff,t,previous,...))
  if enabled and wanted(buff)and R.on_refresh then safe('refresh',R.on_refresh,buff,previous)end
  return unpack(result,1,result.n)
 end
 local function stack(func,buff,...)
  if not enabled or not wanted(buff)or not R.on_stack then return func(buff,...)end
  local previous=safe('stack input',buff.stat_buff_stacking_count,buff)
  local result=pack(func(buff,...));local current=safe('stack output',buff.stat_buff_stacking_count,buff)
  if type(previous)=='number'and type(current)=='number'and current>previous then safe('stack',R.on_stack,buff,current-previous)end
  return unpack(result,1,result.n)
 end
 attach=function(buff)
  if not enabled or attached[buff]or not wanted(buff)then return end
  instances[buff]=true
  -- One outer instance reducer includes inherited/class-specific contributions once.
  if next(watched[name(buff)])then install(buff,'update_stat_buffs',reduce)end
  if not reducer_only[name(buff)]then
   install(buff,'update_proc_events',proc)
   if not context_only[name(buff)]then install(buff,'refresh_func',refresh);install(buff,'add_stack',stack)end
  end
  if resource_templates[name(buff)]then install(buff,'update',update)end
 end
 -- Buffs made while attribution was off never reached the init hook, so take every unit's live buffs.
 local function populate()
  local manager=Managers and Managers.state and Managers.state.extension
  local system=manager and manager:system('buff_system')
  local extensions=system and system:unit_to_extension_map()
  if not extensions and own_unit and ScriptUnit then extensions={ScriptUnit.has_extension(own_unit,'buff_system')}end
  for _,ext in pairs(extensions or {})do if type(ext)=='table'then
   for _,buff in pairs(ext._buffs_by_index or {})do instances[buff]=true end
   for _,buff in pairs(ext._buffs or {})do instances[buff]=true end
  end end
  for buff in pairs(instances)do attach(buff)end
 end
 function R.context()return active_buff end
 function R.read(buff)attach(buff);return cache[buff]end
 -- bindings read only through the stat reducer, never through procs, refreshes or stacks
 local function reducer_binding(b)
  return b.penetration==true or b.stack_time~=nil or b.charge_bonus==true or b.activation_bonus==true or b.cleave_bonus==true or b.heat_bonus~=nil or b.connected_strength==true or b.crit_bonus==true or b.critical_damage==true or b.impact_bonus~=nil or b.reload_bonus==true
 end
 function R.configure(bindings,unit)
  detach();own_unit=unit;own_templates={};enemy_templates={};resource_templates={};reducer_only={};context_only={};stack_reads={};watched={};cache=weak();inputs=weak()
  for _,b in ipairs(bindings)do for template in pairs(b.templates)do
   if b.enemy and b.enemy[template]then enemy_templates[template]=true else own_templates[template]=true end
   if b.resource_update or (b.resource or b.has_resources)and not b.reload_bonus and not b.proc_resource then resource_templates[template]=true end
   -- a template shared by several bindings keeps a flag only when every binding has it
   context_only[template]=context_only[template]~=false and b.proc_resource==true
   if b.stack_time then stack_reads[template]=true end
   reducer_only[template]=reducer_only[template]~=false and reducer_binding(b)
   local keys=watched[template]or {};watched[template]=keys
   for stat in pairs(b.stats)do keys[stat]=true end
  end end
  populate()
 end
 function R.enable(value)
  value=value==true;if enabled==value then return end;enabled=value
  if enabled then populate()else detach()end
 end
 -- Initialisation is infrequent. Keep a weak inventory to attach buffs predating the loadout.
 local classes=require('scripts/settings/buff/buff_classes')
 for _,class in pairs(classes)do if type(class)=='table'and rawget(class,'init')then
  observer:wrap(class,'init',function(func,buff,context,template,...)
   if not enabled then instances[buff]=true;return func(buff,context,template,...)end
   local previous=active_buff
   if type(template)=='table'and resource_templates[template.name]and (not own_unit or type(context)=='table'and context.unit==own_unit)then active_buff=buff end
   local result=pack(func(buff,context,template,...));active_buff=previous
   instances[buff]=true;safe('attach',attach,buff)
   return unpack(result,1,result.n)
  end)
 end end
 return R
end
