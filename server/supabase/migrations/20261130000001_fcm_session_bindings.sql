-- QC-007/QC-008: scope Android FCM data to an acknowledged installation session.
-- Legacy RPCs remain available to service_role only. The live worker claims bound deliveries.

begin;

alter table public.user_push_devices
  add column push_session_id uuid,
  add column push_session_started_at timestamptz,
  add column push_binding_id uuid,
  add column push_binding_role text,
  add column push_bound_at timestamptz,
  add column push_scope_closed boolean not null default false;

create index idx_user_push_devices_client_device
on public.user_push_devices (device_id);

-- An unacknowledged first POST may not have inserted a device row yet.
-- Remember its closed scope until GoTrue retires the owning session.
create table public.user_push_device_session_fences (
  session_id uuid not null references auth.sessions(id) on delete cascade,
  device_id text not null check (char_length(device_id) between 1 and 128),
  primary key (session_id, device_id)
);

alter table public.user_push_device_session_fences enable row level security;
revoke all on table public.user_push_device_session_fences
from public, anon, authenticated, service_role;

create or replace function public.kc_rt_register_bound_push_device(
  p_user_id uuid,
  p_device_id text,
  p_fcm_token text,
  p_platform text,
  p_session_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_device_id text := btrim(coalesce(p_device_id, ''));
  v_token text := btrim(coalesce(p_fcm_token, ''));
  v_started_at timestamptz;
  v_role text;
  v_previous public.user_push_devices%rowtype;
  v_lock bigint;
  v_result jsonb;
  v_binding uuid;
  v_bound_at timestamptz;
begin
  if p_session_id is null
     or char_length(v_device_id) not between 1 and 128
     or char_length(v_token) not between 16 and 512 then
    raise exception 'KC_RT_INVALID_INPUT'
      using errcode = 'P0001', detail = 'KC_RT_INVALID_INPUT';
  end if;

  -- Serialize shared installations and token handovers. Lock order is independent of request order.
  for v_lock in
    select distinct resource_key
      from unnest(array[
        pg_catalog.hashtextextended('kc-push-device:' || v_device_id, 0),
        pg_catalog.hashtextextended('kc-push-token:' || v_token, 0)
      ]) as keys(resource_key)
     order by resource_key
  loop
    perform pg_catalog.pg_advisory_xact_lock(v_lock);
  end loop;

  -- Match the account-before-device lock order of the role/deactivation trigger.
  select public.kc_rt_user_role(u.raw_app_meta_data)
    into v_role from auth.users u where u.id = p_user_id for share;

  select sess.created_at
    into v_started_at
    from auth.sessions sess
   where sess.id = p_session_id and sess.user_id = p_user_id
     and (sess.not_after is null or sess.not_after > clock_timestamp())
   for share;
  if v_started_at is null then
    raise exception 'KC_PUSH_SESSION_STALE'
      using errcode = 'P0001', detail = 'KC_PUSH_SESSION_STALE';
  end if;

  if exists (
    select 1 from public.user_push_device_session_fences fence
     where fence.session_id = p_session_id and fence.device_id = v_device_id
  ) or exists (
    select 1 from public.user_push_devices dev
     where (dev.device_id = v_device_id or dev.fcm_token = v_token)
       and dev.push_session_id <> p_session_id
       and (dev.push_session_started_at, dev.push_session_id)
         >= (v_started_at, p_session_id)
  ) then
    raise exception 'KC_PUSH_SESSION_STALE'
      using errcode = 'P0001', detail = 'KC_PUSH_SESSION_STALE';
  end if;

  select * into v_previous from public.user_push_devices
   where user_id = p_user_id and device_id = v_device_id for update;

  if v_previous.push_session_id = p_session_id
     and v_previous.push_binding_role = v_role then
    if v_previous.push_scope_closed then
      raise exception 'KC_PUSH_SESSION_STALE'
        using errcode = 'P0001', detail = 'KC_PUSH_SESSION_STALE';
    end if;
    if v_previous.is_active and v_previous.revoked_at is null then
      v_binding := v_previous.push_binding_id;
      v_bound_at := v_previous.push_bound_at;
    end if;
  end if;
  if v_binding is null then
    v_binding := gen_random_uuid();
    v_bound_at := clock_timestamp();
  end if;

  v_result := public.kc_rt_register_push_device(
    p_user_id, v_device_id, v_token, p_platform
  );
  update public.user_push_devices
     set is_active = false, revoked_at = now(), updated_at = now()
   where fcm_token = v_token and is_active
     and id <> (v_result->>'id')::uuid;

  update public.user_push_devices
     set push_session_id = p_session_id,
         push_session_started_at = v_started_at,
         push_binding_id = v_binding,
         push_binding_role = v_role,
         push_bound_at = v_bound_at,
         push_scope_closed = false
   where id = (v_result->>'id')::uuid;

  return v_result || jsonb_build_object('binding_id', v_binding);
end;
$$;

create or replace function public.kc_rt_revoke_bound_push_device(
  p_user_id uuid,
  p_device_id text,
  p_rotate_topics boolean,
  p_session_id uuid,
  p_binding_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_device_id text := btrim(coalesce(p_device_id, ''));
  v_id uuid;
begin
  if p_session_id is null or char_length(v_device_id) not between 1 and 128 then
    raise exception 'KC_RT_INVALID_INPUT'
      using errcode = 'P0001', detail = 'KC_RT_INVALID_INPUT';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('kc-push-device:' || v_device_id, 0)
  );
  select id into v_id from public.user_push_devices
   where user_id = p_user_id and device_id = v_device_id
     and push_session_id = p_session_id
     and (p_binding_id is null or push_binding_id = p_binding_id)
   for update;
  if v_id is null then
    if p_binding_id is null then
      insert into public.user_push_device_session_fences (session_id, device_id)
      select sess.id, v_device_id
        from auth.sessions sess
       where sess.id = p_session_id and sess.user_id = p_user_id
         and (sess.not_after is null or sess.not_after > clock_timestamp())
      on conflict (session_id, device_id) do nothing;
    end if;
    return jsonb_build_object('device_id', v_device_id, 'revoked', false);
  end if;
  update public.user_push_devices set push_scope_closed = true where id = v_id;
  return public.kc_rt_revoke_push_device(p_user_id, v_device_id, p_rotate_topics);
end;
$$;

create or replace function public.kc_push_claim_bound_deliveries(
  p_batch_size integer,
  p_max_attempts integer,
  p_lock_seconds integer,
  p_now timestamptz
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_claim jsonb;
  v_item jsonb;
  v_binding uuid;
  v_items jsonb := '[]'::jsonb;
begin
  v_claim := public.kc_push_claim_pending_deliveries(
    p_batch_size, p_max_attempts, p_lock_seconds, p_now
  );
  for v_item in select value from jsonb_array_elements(v_claim->'items')
  loop
    select dev.push_binding_id into v_binding
      from public.order_push_deliveries d
      join public.order_notification_events e on e.id = d.notification_event_id
      join public.user_push_devices dev on dev.id = d.device_id
      join auth.users u on u.id = dev.user_id
      join auth.sessions sess on sess.id = dev.push_session_id and sess.user_id = dev.user_id
     where d.id = (v_item->>'delivery_id')::uuid
       and d.recipient_id = dev.user_id and dev.is_active and dev.revoked_at is null
       and not dev.push_scope_closed
       and dev.fcm_token = v_item->>'fcm_token'
       and e.created_at >= dev.push_bound_at
       and public.kc_rt_is_user_active(u.banned_until, coalesce(p_now, now()))
       and public.kc_rt_user_role(u.raw_app_meta_data) = dev.push_binding_role
       and (sess.not_after is null or sess.not_after > coalesce(p_now, now()));
    v_items := v_items || jsonb_build_array(
      v_item || jsonb_build_object('binding_id', v_binding)
    );
  end loop;
  return jsonb_build_object('items', v_items);
end;
$$;

create or replace function public.kc_push_complete_bound_delivery(
  p_delivery_id uuid,
  p_outcome text,
  p_error_code text,
  p_provider_message_id text,
  p_retry_delay_seconds integer,
  p_deactivate_device boolean,
  p_now timestamptz,
  p_binding_id uuid,
  p_claimed_token text,
  p_claimed_attempt integer
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_device uuid;
  v_now timestamptz := coalesce(p_now, now());
begin
  if p_deactivate_device and p_outcome = 'failed_permanent' and p_binding_id is not null then
    -- Take the device lock before the delivery lock, as the revoke path does.
    select device_id into v_device
      from public.order_push_deliveries where id = p_delivery_id;
    perform 1 from public.user_push_devices where id = v_device for update;
  end if;

  perform 1 from public.order_push_deliveries
   where id = p_delivery_id and status = 'in_flight' and attempt_count = p_claimed_attempt
   for update;
  if not found then
    return jsonb_build_object('delivery_id', p_delivery_id, 'completion_ignored', true);
  end if;

  if v_device is not null then
    update public.user_push_devices
       set is_active = false, revoked_at = v_now, updated_at = v_now
     where id = v_device and push_binding_id = p_binding_id and fcm_token = p_claimed_token;
  end if;

  return public.kc_push_complete_delivery(
    p_delivery_id, p_outcome, p_error_code, p_provider_message_id,
    p_retry_delay_seconds, false, v_now
  );
end;
$$;

revoke all on function
  public.kc_rt_register_bound_push_device(uuid, text, text, text, uuid),
  public.kc_rt_revoke_bound_push_device(uuid, text, boolean, uuid, uuid),
  public.kc_push_claim_bound_deliveries(integer, integer, integer, timestamptz),
  public.kc_push_complete_bound_delivery(uuid, text, text, text, integer, boolean, timestamptz, uuid, text, integer)
from public, anon, authenticated;

grant execute on function
  public.kc_rt_register_bound_push_device(uuid, text, text, text, uuid),
  public.kc_rt_revoke_bound_push_device(uuid, text, boolean, uuid, uuid),
  public.kc_push_claim_bound_deliveries(integer, integer, integer, timestamptz),
  public.kc_push_complete_bound_delivery(uuid, text, text, text, integer, boolean, timestamptz, uuid, text, integer)
to service_role;

commit;
