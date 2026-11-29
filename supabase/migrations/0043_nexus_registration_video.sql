-- The short registration uses a real MP4 of Nexus, with the recorded WAV sequence
-- selected per player. The video loops only until that narration finishes.
insert into public.media_assets(event_id,name,asset_type,storage_path,mime_type,metadata,category,status)
values ('556ba287-bf5e-4b18-93b7-dd404f36092d','nexus-registration-intro.mp4','video',
  '556ba287-bf5e-4b18-93b7-dd404f36092d/reception/nexus-registration-intro.mp4',
  'video/mp4','{"durationMs":12050,"embeddedAudio":false,"source":"nexus-face-capture"}'::jsonb,'videos','active')
on conflict(event_id,storage_path) do update set metadata=excluded.metadata,status='active';

insert into public.reception_media_assignments(event_id,scene_key,media_kind,media_asset_id,loop)
select event_id,'DETECTION','video',id,true from public.media_assets
where event_id='556ba287-bf5e-4b18-93b7-dd404f36092d'
  and name='nexus-registration-intro.mp4'
on conflict(event_id,participant_id,scene_key,media_kind)
do update set media_asset_id=excluded.media_asset_id,loop=true;

create or replace function public.enqueue_reception_scene(
  p_session_id uuid,p_scene_key text,p_idempotency_key text,p_extra_payload jsonb default '{}'::jsonb
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  s public.reception_sessions%rowtype; p public.participants%rowtype;
  v_path text; v_loop boolean:=false; v_duration integer:=0; embedded_audio boolean:=false;
  a_path text; a_volume numeric:=1; a_cue integer:=0; a_duration integer:=0;
  intro_before public.media_assets%rowtype; intro_after public.media_assets%rowtype;
  name_audio public.media_assets%rowtype;
  nexus_video public.media_assets%rowtype;
  narration jsonb;
  media_key text; queued_id uuid; scene_duration integer:=12000;
begin
  select * into s from public.reception_sessions where id=p_session_id;
  if not found then raise exception 'reception session not found'; end if;
  select * into p from public.participants where id=s.participant_id;
  media_key:=case when p.is_celebrant and p_scene_key='PLAYER_UNLOCKED' then 'BIRTHDAY_HERO' else p_scene_key end;
  select ma.storage_path,rma.loop,coalesce((ma.metadata->>'durationMs')::integer,0),coalesce((ma.metadata->>'embeddedAudio')::boolean,false)
    into v_path,v_loop,v_duration,embedded_audio from public.reception_media_assignments rma
    join public.media_assets ma on ma.id=rma.media_asset_id
    where rma.event_id=s.event_id and rma.scene_key=media_key and rma.media_kind='video'
      and (rma.participant_id=s.participant_id or rma.participant_id is null)
    order by (rma.participant_id is not null) desc limit 1;
  if s.protocol_mode='quick' and p_scene_key='DETECTION' then media_key:='IDENTITY_REVEAL'; end if;
  select ma.storage_path,rma.volume,rma.cue_ms,coalesce((ma.metadata->>'durationMs')::integer,0)
    into a_path,a_volume,a_cue,a_duration from public.reception_media_assignments rma
    join public.media_assets ma on ma.id=rma.media_asset_id
    where rma.event_id=s.event_id and rma.scene_key=media_key and rma.media_kind='audio'
      and (rma.participant_id=s.participant_id or rma.participant_id is null)
    order by (rma.participant_id is not null) desc limit 1;
  if s.protocol_mode='quick' and p_scene_key='DETECTION' then
    select ma.* into intro_before from public.media_assets ma
      where ma.event_id=s.event_id and ma.name='nexus-registration-01.wav' and ma.status='active'
      order by ma.created_at desc limit 1;
    select ma.* into intro_after from public.media_assets ma
      where ma.event_id=s.event_id and ma.name='nexus-registration-02.wav' and ma.status='active'
      order by ma.created_at desc limit 1;
    select ma.* into name_audio from public.participant_audio_assets paa
      join public.media_assets ma on ma.id=paa.media_asset_id and ma.event_id=paa.event_id
      where paa.event_id=s.event_id and paa.participant_id=s.participant_id
        and paa.audio_role='name' and paa.status='active' and ma.status='active';
    if intro_before.id is not null and intro_after.id is not null then
      select ma.* into nexus_video from public.reception_media_assignments rma
        join public.media_assets ma on ma.id=rma.media_asset_id
        where rma.event_id=s.event_id and rma.scene_key='DETECTION'
          and rma.media_kind='video' and rma.participant_id is null and ma.status='active'
        limit 1;
      if nexus_video.id is not null then
        v_path:=nexus_video.storage_path;
        v_loop:=true;
        v_duration:=coalesce((nexus_video.metadata->>'durationMs')::integer,0);
      else
        v_path:=null;
        v_loop:=false;
        v_duration:=0;
      end if;
      if name_audio.id is not null then
        narration:=jsonb_build_array(
          jsonb_build_object('kind','audio','path',intro_before.storage_path,'durationMs',coalesce((intro_before.metadata->>'durationMs')::integer,0),'volume',1,'label','Presentación'),
          jsonb_build_object('kind','audio','path',name_audio.storage_path,'durationMs',coalesce((name_audio.metadata->>'durationMs')::integer,0),'volume',1,'label','Nombre del jugador'),
          jsonb_build_object('kind','audio','path',intro_after.storage_path,'durationMs',coalesce((intro_after.metadata->>'durationMs')::integer,0),'volume',1,'label','Solicitud de nickname')
        );
      else
        narration:=jsonb_build_array(
          jsonb_build_object('kind','audio','path',intro_before.storage_path,'durationMs',coalesce((intro_before.metadata->>'durationMs')::integer,0),'volume',1,'label','Presentación'),
          jsonb_build_object('kind','audio','path',intro_after.storage_path,'durationMs',coalesce((intro_after.metadata->>'durationMs')::integer,0),'volume',1,'label','Solicitud de nickname')
        );
      end if;
      a_duration:=coalesce((intro_before.metadata->>'durationMs')::integer,0)
        +coalesce((name_audio.metadata->>'durationMs')::integer,0)
        +coalesce((intro_after.metadata->>'durationMs')::integer,0);
      a_cue:=0;
    end if;
  end if;
  scene_duration:=least(600000,greatest(scene_duration,v_duration+1000,a_cue+a_duration+1000));
  if p_scene_key in ('WAITING_NICKNAME','WAITING_PHOTO','STANDBY') then scene_duration:=600000; end if;
  update public.scene_events set status='expired' where event_id=s.event_id
    and payload->>'sessionId'=s.id::text and status in ('queued','delivered','playing');
  insert into public.scene_events(event_id,scene_type,payload,priority,duration_ms,sound,animation,
    interrupt_policy,target_device_id,idempotency_key,created_by)
  values(s.event_id,'NEXUS_'||p_scene_key,
    jsonb_strip_nulls(jsonb_build_object('sessionId',s.id,'participantId',p.id,
      'firstName',p.first_name,'lastName',p.last_name,'gamerTag',p.gamer_tag,
      'playerNumber',p.player_number,'avatarKey',p.avatar_key,'photoPath',p.photo_path,
      'isCelebrant',p.is_celebrant,'state',p_scene_key,'videoPath',v_path,
      'videoLoop',coalesce(v_loop,false)))||coalesce(p_extra_payload,'{}'::jsonb),
    case when p_scene_key in ('PLAYER_UNLOCKED','IDENTITY_REVEAL') then 95 else 88 end,
    scene_duration,case when narration is not null then jsonb_build_object('sequence',narration,'totalDurationMs',a_duration) when embedded_audio then '{}'::jsonb else jsonb_strip_nulls(jsonb_build_object('path',a_path,'volume',a_volume,'cueMs',a_cue)) end,
    jsonb_build_object('preset','nexus','reducedMotionSafe',true),'force',s.display_device_id,
    p_idempotency_key,s.created_by)
  on conflict(event_id,idempotency_key) do update set idempotency_key=excluded.idempotency_key
  returning id into queued_id;
  return queued_id;
end $$;
