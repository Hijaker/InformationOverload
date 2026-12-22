-- Information Overload: a weapon's saved blessings, "Wrath IV, Shred III", as a list. A blessing's own name can hold a comma ("No Guts, No Glory"),
-- so the text is cut only at a comma after a tier; a text with no tier in it is cut at every comma.
local function tier(s)return s:find("%s[IV]+%s*$")~=nil or s:find("%s%d+%s*$")~=nil end
return function(text)
 text=tostring(text or "")
 local every=not tier(text)and not text:find("%s[IV]+%s*,")and not text:find("%s%d+%s*,")
 local out,from={},1
 local function add(s)s=s:match("^%s*(.-)%s*$");if s~=""then out[#out+1]=s end end
 for at in text:gmatch("(),")do local part=text:sub(from,at-1)
  if every or tier(part)then add(part);from=at+1 end
 end
 add(text:sub(from))
 return out
end
