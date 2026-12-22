-- Combine attribution observers with collector hooks before registering them in DMF.
return function(owner,active)
 local entries={};local B={}
 local function get(class,method)
  local methods=entries[class];if not methods then methods={};entries[class]=methods end
  methods[method]=methods[method]or {};return methods[method]
 end
 local function pack(...)return {n=select("#",...),...}end
 -- a fault in an observer after the game's call is told once for its hook, not on every call it keeps failing
 local told={}
 local function after(fn,tag)
  return function(func,...)
   local results=pack(func(...));local ok,err=pcall(fn,...)
   if not ok and not told[tag]then told[tag]=true;owner:error("I/O attribution hook: %s",tostring(err))end
   return unpack(results,1,results.n)
  end
 end
 function B.add(class,method,fn,safe)local e=get(class,method);e[#e+1]=safe and after(fn,tostring(class)..":"..tostring(method))or fn end
 local function combined(e,core)
  -- DMF supplies the next callback. Bind once, rebuilding only if that callback changes.
  local previous_func,chain
  return function(func,...)
   if active and not active()then return core(func,...)end
   if func~=previous_func then
    previous_func=func
    chain=function(...)return core(func,...)end
    for i=1,#e do local previous,observer=chain,e[i];chain=function(...)return observer(previous,...)end end
   end
   return chain(...)
  end
 end
 function B.proxy()
  local proxy={}
  function proxy:hook(class,method,fn)
   local e=get(class,method)
   if #e>0 then e.installed=true;owner:hook(class,method,combined(e,fn))else owner:hook(class,method,fn)end
  end
  function proxy:hook_safe(class,method,fn)
   local e=get(class,method)
   if #e>0 then e.installed=true;owner:hook(class,method,combined(e,after(fn)))else owner:hook_safe(class,method,fn)end
  end
  return setmetatable(proxy,{__index=owner,__newindex=owner})
 end
 function B.install_remaining()
  for class,methods in pairs(entries)do for method,e in pairs(methods)do
   if #e>0 and not e.installed then
    e.installed=true;owner:hook(class,method,combined(e,function(func,...)return func(...)end))
   end
  end end
 end
 return B
end
