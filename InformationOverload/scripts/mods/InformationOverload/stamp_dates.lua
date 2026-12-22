-- Information Overload: the date in a saved stamp, read in one place.
local D={}
local MONTHS={"Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"}
-- the year, month name and day; a month out of range has no name, and a stamp with no date gives nothing
function D.ymd(ts)local y,m,d=tostring(ts or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)");if y then return y,MONTHS[tonumber(m)],tonumber(d)end end
-- "14 Dec", or nothing
function D.day(ts)local _,m,d=D.ymd(ts);if m then return d.." "..m end end
return D
