-- Kills Before Taking A Hit and Kills Before Losing Health form one feature.
-- Shared collection supplies observations; per-segment state is never module-global.
-- each metric owns one saved field on its timeline segment.
local function make(field,title,tip,definition)
 local H={field=field,title=title,tip=tip}
 function H.new()return {current=0,best=0,resets=0,definition=definition}end
 function H.kill(segment)local s=segment[field];s.current=s.current+1;s.best=math.max(s.best,s.current)end
 function H.reset(segment)local s=segment[field];s.current=0;s.resets=s.resets+1 end
 -- segments saved before a metric existed lack its field and read as unrecorded.
 function H.best(run)
  local best
  for _,s in ipairs(run and run.combat_timeline and run.combat_timeline.segments or {})do
   if s[field]then best=math.max(best or 0,s[field].best or 0)end
  end
  return best
 end
 return H
end
local Hit=make("streak","Kills Before Taking A Hit",
 {"Kills Before Taking A Hit","Taking damage resets it, even a hit to Toughness alone.","A down, a death, a reconnect or a gap in observation resets it too.","Blocks and dodges do not."},
 "local credited kills since positive incoming damage or absorbed/broken Toughness report; blocks/dodges excluded; down/death resets")
local Health=make("health_streak","Kills Before Losing Health",
 {"Kills Before Losing Health","Health damage or corruption resets it; Toughness-only hits do not.","A down, a death, a reconnect or a gap in observation resets it too."},
 "local credited kills since health damage or corruption increase; Toughness-only hits excluded; down/death resets")
function Health.resets_with_hit(cause)
 return cause=="knocked_down"or cause=="died"or cause=="observation_gap"
end
local K={hit=Hit,health=Health}
K.install=function(mod,api,C,Timeline,timeline,local_unit)
    -- Authority setters catch each loss; clients observe replicated health changes.
    local function health_snapshot(health)
        local own=local_unit()
        if not own or health._unit~=own or not api.enabled()or not api.tracker().mission then return end
        return health:damage_taken(),health:permanent_damage_taken()
    end
    local function health_changed(health,damage,permanent)
        if damage and (health:damage_taken()>damage or health:permanent_damage_taken()>permanent)then
            local data,t=timeline();if data then Timeline.reset_health(data,t,"health_loss")end
        end
    end
    local function standing_damage(health,husk)
        if health._is_knocked_down or husk and health._health==0 then return end
        return health._damage
    end
    -- spawn, respawn and carried-over health set damage directly; that is no loss.
    local setting
    for _,method in ipairs({"on_player_unit_spawn","on_player_unit_respawn","apply_persistent_data"})do
        mod:hook("PlayerUnitHealthExtension",method,function(func,health,...)
            local outer=setting;setting=health
            local function done(...)setting=outer;return ... end
            return done(func(health,...))
        end)
    end
    local function squad_health_changed(support,health,before)
        -- The normal counter still holds the hit that caused a down on a replicated update.
        local loss=health._damage-before
        if loss>0 then support.health_lost(health._unit,loss)end
    end
    local health_hook_failed=false
    local function health_contained(ok,value,extra)
        if not ok and not health_hook_failed then health_hook_failed=true;mod:error("I/O collector health: %s",tostring(value))end
        if ok then return value,extra end
    end
    for _,spec in ipairs({{"PlayerUnitHealthExtension","_set_damage"},{"PlayerUnitHealthExtension","_set_permanent_damage"},{"PlayerHuskHealthExtension","fixed_update"}})do
        local measures_hp=spec[2]~="_set_permanent_damage"
        local husk=spec[2]=="fixed_update"
        mod:hook(spec[1],spec[2],function(func,health,...)
            local damage,permanent=health_contained(pcall(health_snapshot,health))
            local support=measures_hp and C.support
            local before
            if support and setting~=health then
                before=health_contained(pcall(standing_damage,health,husk))
            end
            local result=func(health,...)
            health_contained(pcall(health_changed,health,damage,permanent))
            if before then health_contained(pcall(squad_health_changed,support,health,before))end
            return result
        end)
    end
end
return K
