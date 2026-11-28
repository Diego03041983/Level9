-- Run inside a transaction; all fixture records are rolled back.
begin;
do $$
declare
  e uuid; a uuid; b uuid; u uuid; n integer;
begin
  select id into u from auth.users limit 1;
  perform set_config('request.jwt.claim.sub',u::text,true);
  insert into public.events(name,celebrant_name,starts_at,ends_at)
    values('Identity regression','Test',now(),now()+interval '1 day') returning id into e;
  insert into public.event_users(event_id,user_id,role) values(e,u,'owner');
  insert into public.participants(event_id,first_name,player_number,registration_status,gamer_tag,avatar_key,photo_path)
    values(e,'One',1,'NICKNAME_CONFIRMED','Feli','bolt','test.jpg') returning id into a;
  insert into public.participants(event_id,first_name,player_number) values(e,'Two',2) returning id into b;
  begin
    update public.participants set registration_status='NICKNAME_CONFIRMED',gamer_tag='feli' where id=b;
    raise exception 'duplicate nickname was allowed';
  exception when unique_violation then null;
  end;
  update public.participants set registration_status='CANCELLED' where id=a;
  if exists(select 1 from public.participants where id=a and (gamer_tag is not null or avatar_key is not null or photo_path is not null)) then
    raise exception 'cancelled identity was retained';
  end if;
  update public.participants set registration_status='NICKNAME_CONFIRMED',gamer_tag='feli' where id=b;
  update public.participants set registration_status='ACTIVATED',administrative_status='active',arrived_at=now(),avatar_key='bolt',photo_path='test.jpg' where id=b;
  n:=public.reset_event_player_activations(e);
  if n<>1 or exists(select 1 from public.participants where event_id=e and (gamer_tag is not null or avatar_key is not null or photo_path is not null)) then
    raise exception 'reset did not clear identity';
  end if;
  update public.participants set gamer_tag='must-not-reserve',avatar_key='bolt',photo_path='test.jpg' where id=b;
  if exists(select 1 from public.participants where id=b and (gamer_tag is not null or avatar_key is not null or photo_path is not null)) then
    raise exception 'pending guest reserved identity';
  end if;
end $$;
rollback;
