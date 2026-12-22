local O={}
local mod=type(get_mod)=="function"and get_mod("information_overload")
local DisplayName=mod and mod.io_dofile and mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/display_name")or {plain=function(n)return n end,trim=function(s)return s end}
-- at: the mission clock. Each operative's row keeps when they were in the match, while the player was there to see it, as pairs of ms
-- under there: the first and last sample of each stretch. One back after a sample without them starts a new stretch, as does a sample
-- over 5 seconds after the last, or before it. me: the player's own player, whose time runs on while their unit is gone, dead or not
-- yet in, as the combat timeline's does.
function O.sample(tracker,players,local_unit,social,at,me)
    local m=tracker.mission;if not m then return end
    m.context.operative_roster=m.context.operative_roster or {};local roster=m.context.operative_roster
    local initial=not m.roster_initialized;local present={};local local_present=false;local back={};local own=false
    local ms=type(at)=="number"and at==at and at>=0 and at<math.huge and math.floor(at*1000+.5)or nil
    for _,player in pairs(players or {}) do
        if type(player.is_human_controlled)=="function" and player:is_human_controlled() then
            local profile=type(player.profile)=="function" and player:profile()
            local id=type(player.character_id)=="function" and player:character_id() or profile and profile.character_id
            if id then
                id=tostring(id);present[id]=true
                local row=roster[id] or {late_join=not initial};roster[id]=row;back[id]=row.present~=true
                if profile then local a=profile.archetype;row.name=profile.name or row.name;row.class=type(a)=="table" and a.name or a or row.class;row.level=tonumber(profile.current_level)or row.level end
                if type(player.account_id)=="function" then local value=player:account_id();if value then row.account_id=tostring(value) end end
                if player.player_unit~=nil and player.player_unit==local_unit then local_present=true end
                if social then row.steam_id=social.steam_identity(player)or row.steam_id;row.steam_name=social.steam_name(player)or row.steam_name;row.friend_name=social.friend_name(player)or row.friend_name end
                row.personal=player.player_unit~=nil and player.player_unit==local_unit or me~=nil and player==me or row.personal==true;row.present=true;row.left=false
                if row.personal then row.late_join=not m.full;own=true end
            end
        end
    end
    if ms and (local_present or own)then for id in pairs(present)do
        local row=roster[id];local t=row.there;local n=type(t)=="table"and #t or 0
        if n>=2 and not back[id]and ms>=t[n]and ms-t[n]<=5000 then t[n]=ms
        else if n==0 then t={};row.there=t end;t[#t+1]=ms;t[#t+1]=ms end
    end end
    -- with the player's unit gone nobody is marked as having left, and one not seen starts a new stretch when back
    if not local_present then if own then for id,row in pairs(roster)do if not present[id]then row.present=false end end end;return end
    for id,row in pairs(roster) do if not present[id] then
        row.present=false;row.left=true
    end end
    if next(present) then m.roster_initialized=true end
end
-- you and your Steam friends go by Steam name, everyone else by character name
local function friend(row)
 if row.personal then return true end
 if row.steam_id and Friends and Friends.relationship then return Friends.relationship(tostring(row.steam_id))==Friends.FRIEND end
 return row.friend_name~=nil
end
local function trim(s)if s==nil then return ""end;return DisplayName.trim(tostring(s))end
-- the name alone; known names them by Steam name as a friend is named, as Match History's Played With does a tracked player
-- never blank: a name cleaned to nothing shows as saved, then the character name, then the class, with true so a label does not give the class twice
function O.name(row,known,R)
 local name=row.name
 if not name or known or friend(row)then name=row.friend_name or row.steam_name or name
  if row.steam_id and Friends and Friends.name then local value=Friends.name(tostring(row.steam_id));if type(value)=="string"and value~=""then name=value end end
 end
 local s=trim(DisplayName.plain(name or "Name Unavailable"))
 if s==""then s=trim(name)end
 if s==""then s=trim(DisplayName.plain(row.name))end
 if s==""then s=trim(row.name)end
 if s~=""then return s end
 if not row.class then return "Name Unavailable"end
 return R and R.class_name and R.class_name(row.class)or tostring(row.class),true
end
function O.label(row,R,known)local name,class=O.name(row,known,R);return name..(class and ""or " ("..R.class_name(row.class)..")")end
return O
