-- Production fixture regression. Transaction rolls back all scenes and sessions.
begin;
do $$
declare
  e uuid:='556ba287-bf5e-4b18-93b7-dd404f36092d';
  p uuid:='cc158958-36e1-4d40-a4c4-e5f5dc85b95e';
  s uuid; scene uuid; owner_id uuid; payload jsonb; soundtrack jsonb;
begin
  select user_id into owner_id from public.event_users where event_id=e limit 1;
  insert into public.reception_sessions(event_id,participant_id,protocol_mode,protocol_state,status,created_by)
    values(e,p,'quick','DETECTION','cancelled',owner_id) returning id into s;
  scene:=public.enqueue_reception_scene(s,'DETECTION','test-nexus-animated-intro');
  select se.payload,se.sound into payload,soundtrack from public.scene_events se where se.id=scene;
  if payload ? 'videoPath' then raise exception 'opening still uses the portrait video'; end if;
  if jsonb_array_length(soundtrack->'sequence')<>3 then raise exception 'name narration is incomplete'; end if;
  delete from public.participant_audio_assets where participant_id=p and audio_role='name';
  scene:=public.enqueue_reception_scene(s,'DETECTION','test-nexus-animated-generic');
  select se.payload,se.sound into payload,soundtrack from public.scene_events se where se.id=scene;
  if payload ? 'videoPath' or jsonb_array_length(soundtrack->'sequence')<>2 then
    raise exception 'generic opening is incomplete';
  end if;
end $$;
rollback;
