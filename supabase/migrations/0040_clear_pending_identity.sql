-- A pending/cancelled guest owns no gamer identity. This runs after the
-- existing activation trigger, so the legacy direct check-in remains valid.
create or replace function public.clear_pending_player_identity()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.registration_status in ('PRELOADED','CANCELLED') then
    new.gamer_tag := null;
    new.avatar_key := null;
    new.photo_path := null;
    new.activated_at := null;
    new.arrived_at := null;
    new.departed_at := null;
  end if;
  return new;
end; $$;
create trigger participants_clear_pending_identity
before insert or update on public.participants
for each row execute function public.clear_pending_player_identity();

-- Repair abandoned identities without changing activated players or live registrations.
update public.participants p set gamer_tag=null,avatar_key=null,photo_path=null,
  activated_at=null,arrived_at=null,departed_at=null
where p.registration_status in ('PRELOADED','CANCELLED')
  and not exists(select 1 from public.reception_sessions s
    where s.participant_id=p.id and s.status in ('active','paused'));
