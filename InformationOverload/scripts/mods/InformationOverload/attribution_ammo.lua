-- Observe expenditure without changing native ammo writes or proc ordering.
return function(observer,engine,maths,own,active,mod)
 local context;local reported=false
 local id='weapon_trait_bespoke_lasgun_p1_first_shot_ammo_cost_reduction'
 local function pack(...)return {n=select('#',...),...}end
 local function contains(list,key)for _,v in ipairs(list or {})do if v==key then return true end end end
 local function capture(action,t,charge,config)
  local ext=action._buff_extension
  local other_free=action._leadbelcher_shot or ext:has_keyword('no_ammo_consumption')
  local crit_free=not other_free and action._critical_strike_component.is_active and ext:has_keyword('no_ammo_consumption_on_crits')or false
  local free=other_free or crit_free
  local reduced=ext:has_keyword('reduced_ammo_consumption')
  local double=ext:has_keyword('double_ammo_consumption')
  local actual=maths.cost(action._action_settings,charge,double,free,reduced)
  local baseline=maths.cost(action._action_settings,charge,double,free,false)
  -- Shock Trooper: native saved_ammo is the base usage (action_shoot.lua:506-517), but the free crit saved what the shot would have cost
  -- without it, with any doubling or reduction in force; a Mortis-trials buff with the same keyword makes the owner unknown.
  local crit=false
  if crit_free then
   local list=ext._buffs_by_index or ext._buffs
   if type(list)=='table'then for _,buff in pairs(list)do if not buff._finished and not buff.__deleted then local name=buff._template_name or buff._template and buff._template.name
    if name=='hordes_buff_no_ammo_consumption_on_crits'then crit=nil;break elseif name=='veteran_no_ammo_consumption_on_lasweapon_crit'then crit=true end
   end end else crit=nil end
  end
  local crit_saved
  if crit then
   -- a shot takes no more than the clip holds
   local cost,clip=maths.cost(action._action_settings,charge,double,false,reduced),action:_current_ammo(config)
   crit_saved=cost and type(clip)=='number'and math.max(0,math.min(clip,cost))or cost
  end
  if free or not reduced then return {action=action,actual=actual,baseline=actual,free=free,crit=crit,crit_saved=crit_saved}end
  local list=ext._buffs_by_index or ext._buffs;if type(list)~='table'then return end
  local found=false
  for _,buff in pairs(list)do if not buff._finished and not buff.__deleted then
   local name=buff._template_name or buff._template and buff._template.name
   if name==id then
    if type(buff._is_cooling_down)~='function'or buff:_is_cooling_down(t)then return end
    found=true
   else
    local template=buff._template
    if not template then return end
    for _,field in ipairs({'keywords','conditional_keywords','off_cooldown_keywords'})do
     if contains(template[field],'reduced_ammo_consumption')then return end
    end
   end
  end end
  if found then return {action=action,actual=actual,baseline=baseline,crit=false}end
 end
 local function eligible(action)
  if not active()or not engine.ammo_wants()or action._player_unit~=own()or not action._inventory_component or action._inventory_component.wielded_slot~='slot_secondary'then return false end
  -- the Melta Gun's beam pays on its first shot alone, and calls this on every one
  local shooting=action._action_shoot_component
  if action._action_settings.only_consume_ammo_on_first_shot and shooting and shooting.num_shots_fired>1 then return false end
  local data=action._unit_data_extension or ScriptUnit.has_extension(own(),'unit_data_system')
  return not(data and data.is_resimulating)
 end
 local function safe(fn,...)
  local ok,value=pcall(fn,...);if ok then return value end
  if not reported then reported=true;mod:error('Attribution ammo: %s',tostring(value))end
 end
 local function spend(func,action,dt,t,charge,config,...)
  if context or not safe(eligible,action)then return func(action,dt,t,charge,config,...)end
  local ok,c=pcall(capture,action,t,charge,config)
  if not ok then if not reported then reported=true;mod:error('Attribution ammo: %s',tostring(c))end;c=nil end
  -- capture returns nil on paths where the shot is known not free; only an error is unknown
  local crit;if ok then crit=false end
  context=c or {action=action,crit=crit}
  local result=pack(pcall(func,action,dt,t,charge,config,...));local finished=context;context=nil
  if not result[1]then error(result[2],0)end
  safe(engine.ammo_result,finished.free and 0 or finished.saved,finished.crit,finished.crit_saved)
  return unpack(result,2,result.n)
 end
 local function current(func,action,...)
  local result=pack(func(action,...));if context and context.action==action then context.current=result[1]end
  return unpack(result,1,result.n)
 end
 local function write(func,action,value,...)
  local c=context
  if c and c.action==action and type(c.current)=='number'and type(c.actual)=='number'and value==math.max(c.current-c.actual,0)then c.saved=safe(maths.saved,c.current,c.actual,c.baseline)end
  return func(action,value,...)
 end
 for _,class in ipairs({'ActionShoot','ActionShootHitScan','ActionShootPellets','ActionShootBeam'})do
  observer:wrap(class,'_spend_ammunition',spend)
  observer:wrap(class,'_current_ammo',current)
  observer:wrap(class,'_set_current_ammo',write)
 end
end
