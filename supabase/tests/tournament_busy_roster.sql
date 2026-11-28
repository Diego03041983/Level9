begin;
do $$
declare e uuid; u uuid; a uuid; t uuid; p uuid; ids uuid[]:='{}'; m uuid; station uuid; count_players integer; rejected boolean:=false;
begin
 select id into u from auth.users limit 1;
 perform set_config('request.jwt.claim.sub',u::text,true);
 insert into public.events(name,celebrant_name,starts_at,ends_at) values('Roster regression','Test',now(),now()+interval '1 day') returning id into e;
 insert into public.event_users(event_id,user_id,role) values(e,u,'owner');
 insert into public.activities(event_id,slug,name,activity_type) values(e,'metegol','Metegol','foosball') returning id into a;
 for i in 1..14 loop
  insert into public.participants(event_id,first_name,player_number,administrative_status,registration_status,operational_status)
  values(e,'Player '||i,i,'active','ACTIVATED',case when i<=8 then 'available' else 'competing' end) returning id into p;
  ids:=array_append(ids,p);
 end loop;
 perform public.set_competition_roster(e,a,'main',ids);
 t:=public.create_competition_tournament(e,a,'All fourteen',ids);
 select count(distinct tm.participant_id) into count_players from public.tournament_entries te join public.team_members tm on tm.team_id=te.team_id where te.tournament_id=t;
 if count_players<>14 then raise exception 'busy players excluded: %',count_players;end if;
 if (select count(*) from public.tournament_entries where tournament_id=t)<>7 then raise exception 'missing pairs';end if;
 insert into public.stations(event_id,name,code,station_type,capacity,status) values(e,'Table','TEST','foosball',4,'available') returning id into station;
 select mp.match_id into m from public.match_participants mp join public.tournament_entries te on te.id=mp.entry_id join public.team_members tm on tm.team_id=te.team_id join public.participants p on p.id=tm.participant_id
 where te.tournament_id=t and p.operational_status='competing' limit 1;
 begin
  perform public.call_competition_match(e,m);
 exception when others then
  if sqlerrm like '%unavailable%' or sqlerrm like '%assigned%' then rejected:=true; else raise;end if;
 end;
 if not rejected then raise exception 'busy players could be double booked';end if;
 update public.participants set operational_status='available' where event_id=e;
 perform public.call_competition_match(e,m);
 if (select count(*) from public.station_assignments where event_id=e and status='reserved')<>4 then raise exception 'match not callable after release';end if;
end $$;
rollback;
