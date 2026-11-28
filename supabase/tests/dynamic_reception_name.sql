-- Production fixture regression; transaction always rolls back.
begin;
do $$
declare e uuid:='556ba287-bf5e-4b18-93b7-dd404f36092d'; p uuid:='cc158958-36e1-4d40-a4c4-e5f5dc85b95e'; s uuid; scene uuid; owner_id uuid; expected text; replacement uuid; actual jsonb;
begin
 select user_id into owner_id from public.event_users where event_id=e limit 1;
 insert into public.reception_sessions(event_id,participant_id,protocol_mode,protocol_state,status,created_by)
 values(e,p,'quick','DETECTION','cancelled',owner_id) returning id into s;
 select ma.storage_path into expected from public.participant_audio_assets paa join public.media_assets ma on ma.id=paa.media_asset_id where paa.participant_id=p and paa.audio_role='name';
 if expected is null then raise exception 'Eva name fixture missing';end if;
 scene:=public.enqueue_reception_scene(s,'DETECTION','test-dynamic-name-1');
 select sound into actual from public.scene_events where id=scene;
 if jsonb_array_length(actual->'sequence')<>3 or actual#>>'{sequence,1,path}'<>expected then raise exception 'uploaded name not resolved: %',actual;end if;
 select id into replacement from public.media_assets where event_id=e and name='nexus-registration-03.wav' limit 1;
 update public.participant_audio_assets set media_asset_id=replacement where participant_id=p and audio_role='name';
 scene:=public.enqueue_reception_scene(s,'DETECTION','test-dynamic-name-2');
 select sound into actual from public.scene_events where id=scene;
 if actual#>>'{sequence,1,path}'=expected then raise exception 'replacement name ignored';end if;
 delete from public.participant_audio_assets where participant_id=p and audio_role='name';
 scene:=public.enqueue_reception_scene(s,'DETECTION','test-dynamic-name-3');
 select sound into actual from public.scene_events where id=scene;
 if actual ? 'sequence' then raise exception 'missing name used stale sequence';end if;
end $$;
rollback;
