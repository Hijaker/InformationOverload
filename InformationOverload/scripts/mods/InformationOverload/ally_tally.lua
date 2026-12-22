-- one match of one person added to a tally's ally row under id: games, wins, classes and clutches; gives the row. The live ally overview and
-- the Friends summaries both count through it, each under its own key
return function(tally,id,p,victory)
 tally.allies=tally.allies or {}
 local row=tally.allies[id]or {name=p.steam_name,games=0,wins=0,classes={},clutch_wins=0,clutch_episodes=0,failed_clutches_game=0};tally.allies[id]=row;row.name=p.steam_name or row.name;row.personal=p.personal==true
 local class_id=p.class or "unknown";local class=row.classes[class_id]or {games=0,wins=0};row.classes[class_id]=class
 row.games=row.games+1;class.games=class.games+1;if victory then row.wins=row.wins+1;class.wins=class.wins+1 end
 local clutch=p.clutches
 if clutch then
  if victory and clutch.seen then row.clutch_wins=row.clutch_wins+1;class.clutch_wins=(class.clutch_wins or 0)+1
   if (clutch.episodes or 0)>row.clutch_episodes then row.clutch_episodes=clutch.episodes;row.clutch_record_class=p.class end
   for _,kind in ipairs({"full","semi"})do local n=clutch[kind.."_episodes"]or 0;if n>0 then row[kind.."_clutch_wins"]=(row[kind.."_clutch_wins"]or 0)+1;if n>(row[kind.."_clutch_episodes"]or 0)then row[kind.."_clutch_episodes"]=n;row[kind.."_clutch_record_class"]=p.class end end end
  elseif not victory and (clutch.failed_stands or math.max(0,(clutch.attempts or 0)-(clutch.episodes or 0)))>row.failed_clutches_game then row.failed_clutches_game=(clutch.failed_stands or math.max(0,(clutch.attempts or 0)-(clutch.episodes or 0)));row.failed_clutch_record_class=p.class end
 end
 return row
end
