local I={}
-- Account ids identify people; saved platform ids remain aliases for older history and settings.
local mod=type(get_mod)=="function"and get_mod("information_overload")or nil
local state=mod and mod.io_identity or {maps=setmetatable({},{__mode="k"})};if mod then mod.io_identity=state end
function I.learn(data)
 local list=data and data.run_history;if type(list)~="table"then return end
 local m=state.maps[data];local seq,pol,n=data.run_sequence,data.history_policy_revision,#list
 if not (m and m.own and m.seq==seq and m.pol==pol and m.n==n)then local ids,own,names={},{},{}
  for _,run in ipairs(list)do for _,set in ipairs({run.context and run.context.operative_roster or {},run.operative_clutches or {}})do for _,p in pairs(type(set)=="table"and set or {})do
   if type(p)=="table"and p.account_id then local a=tostring(p.account_id);if p.personal then own[a]=true end
    if p.steam_id then ids[a]=tostring(p.steam_id);names[a]=p.steam_name or names[a]end end end end end
  local acc={};for a,s in pairs(ids)do acc[s]=a end
  m={seq=seq,pol=pol,n=n,ids=ids,acc=acc,own=own,names=names};state.maps[data]=m end
 state.ids=m.ids;state.acc=m.acc;state.own=m.own;state.names=m.names
end
-- the oldest matches saved who played only as undashed account ids: each one a roster ties to a Steam id stands in for that match's roster row, never yours
function I.team_accounts(data,c)
 local out={};if type(c)~="table"or type(c.team_accounts)~="table"or next(c.operative_roster or {})then return out end
 I.learn(data);local ids,own,names=state.ids or {},state.own or {},state.names or {}
 for key in pairs(c.team_accounts)do local acc=tostring(key):gsub("^(%x%x%x%x%x%x%x%x)(%x%x%x%x)(%x%x%x%x)(%x%x%x%x)(%x+)$","%1-%2-%3-%4-%5")
  if ids[acc]and not own[acc]then out[acc]={account_id=acc,steam_id=ids[acc],steam_name=names[acc]}end end
 return out
end
-- the teammates a run saved, yours left out, once each by identity key: a list of {key, row}
function I.teammates(data,c)
 local out,seen={},{};if type(c)~="table"then return out end
 for _,set in ipairs({c.operative_roster or {},I.team_accounts(data,c)})do for id,p in pairs(set)do
  if type(p)=="table"and not p.personal and tostring(id)~=tostring(c.character)then local k=I.key(p)
   if k and not seen[k]then seen[k]=true;out[#out+1]={k,p}end end end end
 return out
end
function I.key(p)if p.account_id then return "account:"..tostring(p.account_id)elseif p.steam_id then local sid=tostring(p.steam_id);local acc=state.acc and state.acc[sid];return acc and "account:"..acc or sid end end
-- the Steam id a person key stands for: itself for a Steam key, the one a saved row tied the account to, or nil for any other key
function I.steam_id(id)id=tostring(id);local acc=id:match("^account:(.+)$");if acc then return state.ids and state.ids[acc]end;if not id:find(":",1,true)then return id end end
-- Read old Steam-keyed settings and newer account-keyed settings in either direction.
function I.lookup(t,id)if t[id]~=nil then return t[id]end;local acc=tostring(id):match("^account:(.+)$");if acc then local sid=state.ids and state.ids[acc];return sid and t[sid]end;acc=state.acc and state.acc[tostring(id)];if acc then return t["account:"..acc]end end
-- every key a saved row answers to: its own, its Steam id's and the Steam id its account is known by
function I.keys(p)return I.key(p),p.steam_id and tostring(p.steam_id)or nil,p.account_id and state.ids and state.ids[tostring(p.account_id)]or nil end
function I.matches(p,id)return I.key(p)==tostring(id)or p.steam_id and tostring(p.steam_id)==tostring(id)or p.account_id and state.ids and state.ids[tostring(p.account_id)]==tostring(id)end
-- a bot by its saved flags or the [BOT] tag in its name
function I.is_bot(p)if p.human==false or p.is_bot then return true end;return type(p.name)=="string"and p.name:find("[BOT]",1,true)~=nil end
return I
