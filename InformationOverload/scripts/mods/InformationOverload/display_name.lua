local D={}
-- ASCII spaces only: %s can take the last byte of a character such as à for one; a name of Unicode blanks alone
-- (no-break, ideographic and other spaces, Hangul fillers, the braille blank) is no name and trims to ""
function D.trim(s)
 if type(s)~="string"then return s end
 s=s:gsub("[ \t\r\n\f\v]+$",""):gsub("^[ \t\r\n\f\v]+","")
 local rest=s:gsub("\194\160",""):gsub("\227\128\128",""):gsub("\227\133\164",""):gsub("\226\128[\128-\143]",""):gsub("\239\187\191",""):gsub("\225\133[\159\160]",""):gsub("\239\190\160",""):gsub("\226\160\128",""):gsub("[ \t\r\n\f\v]","")
 return rest==""and ""or s
end
function D.clean(name)
 if type(name)~="string"then return name end
 for _,symbol in ipairs({"ツ","ãƒ„","□","�"})do name=name:gsub(symbol,"")end
 return D.trim(name)
end
-- the cleaned name, or nil when it cleans to nothing so the caller's fallback shows
function D.name(s)s=D.clean(s);if s~=""then return s end end
-- a name as plain words, since the engine reads {# as markup
function D.plain(name)
 if type(name)~="string"then return name end
 name=D.clean(name);local n;repeat name,n=name:gsub("{#","{")until n==0;return name
end
-- a name as it was saved, made plain only where it holds markup; nil when it is empty
function D.shown(name)
 if type(name)=="string"then if name:find("{#",1,true)then name=D.plain(name)end;if name==""then return nil end end;return name
end
-- a person's first saved name that is not empty once plain, else the fallback
function D.person(p,fallback)
 for _,k in ipairs({"steam_name","friend_name","name"})do local v=type(p)=="table"and p[k];if type(v)=="string"then v=D.plain(v);if v~=""then return v end end end
 return fallback
end
return D
