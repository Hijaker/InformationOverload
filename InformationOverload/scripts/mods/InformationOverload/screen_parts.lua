-- Information Overload: what the screens share.
local S={}
-- a reader of a screen's option rows: a row's switch as it is set, or the row's default while it is not
function S.rows(mod,rows)
 local defaults={};for _,r in ipairs(rows)do if r.key then defaults[r.key]=r.default end;for _,t in ipairs(r.toggles or {})do defaults[t.key]=t.default end end
 return function(key)local v=mod:get(key);if v==nil then return defaults[key]end;return v==true end
end
-- an input's value, nothing when there is no input or it fails
function S.input_get(input,name)if not input then return nil end;local ok,v=pcall(input.get,input,name);if ok then return v end end
return S
