local D={}
function D.new()return {version=1,timeout=5}end
-- a pause of the timeout starts a new burst: the time spent hitting adds up in all_span, the damage and hits in all_total and all_hits
function D.hit(s,t,total)
 if not total or total<=0 then return end
 if s.last and t-s.last>=s.timeout then s.all_span=(s.all_span or 0)+(s.last-(s.first or s.last));s.first=nil end
 s.all_total=(s.all_total or 0)+total;s.all_hits=(s.all_hits or 0)+1;s.first=s.first or t;s.last=t
end
return D
