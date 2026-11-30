-- QC-007/QC-008 outbound binding and delayed register/revoke isolation.
\set ON_ERROR_STOP on
begin;
do $$
declare
  v_owner uuid := gen_random_uuid();
  v_cust uuid := gen_random_uuid();
  v_other uuid := gen_random_uuid();
  v_old uuid := gen_random_uuid();
  v_current uuid := gen_random_uuid();
  v_second uuid := gen_random_uuid();
  v_other_session uuid := gen_random_uuid();
  v_never_bound uuid := gen_random_uuid();
  v_stall uuid;
  v_order uuid;
  v_event uuid;
  v_time timestamptz := now();
  v_first_binding uuid;
  v_current_binding uuid;
  v_other_binding uuid;
  v_promoted_binding uuid;
  v_claim jsonb;
  v_call jsonb;
  v_error text;
  v_new_token text := 'synthetic-device-token-rotated';
begin
  insert into auth.users (id, email, email_confirmed_at, raw_app_meta_data)
  values
    (v_owner, 'fcm-owner@example.test', v_time, '{"kantin_role":"owner"}'),
    (v_cust, 'fcm-customer@example.test', v_time, '{}'),
    (v_other, 'fcm-other@example.test', v_time, '{}');

  insert into auth.sessions (id, user_id, created_at) values
    (v_old, v_cust, v_time - interval '4 minutes'),
    (v_current, v_cust, v_time - interval '3 minutes'),
    (v_second, v_cust, v_time - interval '2 minutes'),
    (v_other_session, v_other, v_time - interval '1 minute'),
    (v_never_bound, v_cust, v_time);

  assert public.kc_rt_revoke_bound_push_device(
    v_cust, 'fixture-install-unacknowledged', false, v_never_bound
  )->>'revoked' = 'false', 'first registration was never acknowledged';
  begin
    perform public.kc_rt_register_bound_push_device(
      v_cust, 'fixture-install-unacknowledged', 'synthetic-late-first-token',
      'android', v_never_bound
    );
    raise exception 'late first register must fail';
  exception when raise_exception then
    get stacked diagnostics v_error = pg_exception_detail;
    assert v_error = 'KC_PUSH_SESSION_STALE', 'logout fence must exist before first POST creates a row';
  end;
  delete from auth.sessions where id = v_never_bound;
  assert not exists (
    select 1 from public.user_push_device_session_fences where session_id = v_never_bound
  ), 'GoTrue session deletion must prune the fence';

  v_first_binding := (public.kc_rt_register_bound_push_device(
    v_cust, 'fixture-install-a', 'synthetic-device-token-a', 'android', v_old
  )->>'binding_id')::uuid;
  assert v_first_binding is not null, 'authenticated registration must return a binding';
  perform public.kc_rt_register_bound_push_device(
    v_cust, 'fixture-install-b', 'synthetic-device-token-b', 'android', v_second
  );
  v_current_binding := (public.kc_rt_register_bound_push_device(
    v_cust, 'fixture-install-a', 'synthetic-device-token-a', 'android', v_current
  )->>'binding_id')::uuid;
  assert v_first_binding <> v_current_binding, 'same-account sign-in must rebind';
  assert (select push_session_id = v_second and is_active from public.user_push_devices
    where device_id = 'fixture-install-b'), 'a separate installation must remain active';

  begin
    perform public.kc_rt_register_bound_push_device(
      v_cust, 'fixture-install-a', 'synthetic-device-token-a', 'android', v_old
    );
    raise exception 'old registration must fail';
  exception when raise_exception then
    get stacked diagnostics v_error = pg_exception_detail;
    assert v_error = 'KC_PUSH_SESSION_STALE', 'older request must not restore binding';
  end;
  v_call := public.kc_rt_revoke_bound_push_device(
    v_cust, 'fixture-install-a', true, v_old
  );
  assert v_call->>'revoked' = 'false', 'delayed logout must not revoke newer login';

  perform public.kc_owner_create_stall(v_owner, 'FCM Test', 'USU', 'Blok B', '', 0);
  select id into v_stall from public.catalog_stalls where owner_id = v_owner;
  insert into public.orders (order_number, stall_id, customer_id, customer_name, status, total_amount)
  values ('FCM-BINDING-1', v_stall, v_cust, 'Fixture', 'diproses', 5000)
  returning id into v_order;
  insert into public.order_notification_events (order_id, recipient_id, recipient_role, event_type, created_at)
  values (v_order, v_cust, 'customer', 'order_accepted', clock_timestamp())
  returning id into v_event;
  v_call := public.kc_push_claim_bound_deliveries(25, 5, 60, clock_timestamp());
  select item into v_claim from jsonb_array_elements(v_call->'items') item
   where item->>'notification_event_id' = v_event::text and item->>'device_id' = 'fixture-install-a';
  assert v_claim->>'binding_id' = v_current_binding::text, 'claim must carry the bound session';

  v_call := public.kc_rt_register_bound_push_device(
    v_cust, 'fixture-install-a', v_new_token, 'android', v_current
  );
  assert v_call->>'binding_id' = v_current_binding::text, 'same-session token refresh must retain binding';
  perform public.kc_push_complete_bound_delivery(
    (v_claim->>'delivery_id')::uuid, 'failed_permanent', 'UNREGISTERED', null, 30, true,
    clock_timestamp(), v_current_binding, v_claim->>'fcm_token', (v_claim->>'attempt_count')::int
  );
  assert (select is_active and fcm_token = v_new_token from public.user_push_devices
    where device_id = 'fixture-install-a' and user_id = v_cust), 'late bad-token report must leave rotated token active';

  v_other_binding := (public.kc_rt_register_bound_push_device(
    v_other, 'fixture-install-a', v_new_token, 'android', v_other_session
  )->>'binding_id')::uuid;
  assert v_current_binding <> v_other_binding, 'account switch must rebind';
  assert (select not is_active from public.user_push_devices
    where user_id = v_cust and device_id = 'fixture-install-a'), 'previous account must be detached';
  assert (select is_active from public.user_push_devices
    where user_id = v_cust and device_id = 'fixture-install-b'), 'other physical installation must stay active';

  -- Old outbox rows may be claimed for finalization but cannot get a fresh binding.
  insert into public.order_notification_events (order_id, recipient_id, recipient_role, event_type, created_at)
  values (v_order, v_cust, 'customer', 'order_accepted', v_time - interval '10 minutes')
  returning id into v_event;
  v_call := public.kc_push_claim_bound_deliveries(25, 5, 60, clock_timestamp());
  select item into v_claim from jsonb_array_elements(v_call->'items') item
   where item->>'notification_event_id' = v_event::text and item->>'device_id' = 'fixture-install-b';
  assert v_claim is not null and v_claim->>'binding_id' is null, 'old event must not receive a new binding';

  delete from auth.sessions where id = v_second;
  insert into public.order_notification_events (order_id, recipient_id, recipient_role, event_type, created_at)
  values (v_order, v_cust, 'customer', 'order_accepted', clock_timestamp())
  returning id into v_event;
  v_call := public.kc_push_claim_bound_deliveries(25, 5, 60, clock_timestamp());
  select item into v_claim from jsonb_array_elements(v_call->'items') item
   where item->>'notification_event_id' = v_event::text and item->>'device_id' = 'fixture-install-b';
  assert v_claim is not null and v_claim->>'binding_id' is null, 'revoked provider session must not be dispatched';

  update auth.users set raw_app_meta_data = '{"kantin_role":"owner"}' where id = v_other;
  v_promoted_binding := (public.kc_rt_register_bound_push_device(
    v_other, 'fixture-install-a', v_new_token, 'android', v_other_session
  )->>'binding_id')::uuid;
  assert v_other_binding <> v_promoted_binding, 'verified role change must rebind even in the same session';
  v_call := public.kc_rt_revoke_bound_push_device(
    v_other, 'fixture-install-a', true, v_other_session, v_other_binding
  );
  assert v_call->>'revoked' = 'false', 'delayed role cleanup must not revoke a new binding';

  perform public.kc_rt_revoke_bound_push_device(
    v_other, 'fixture-install-a', true, v_other_session, v_promoted_binding
  );
  begin
    perform public.kc_rt_register_bound_push_device(
      v_other, 'fixture-install-a', v_new_token, 'android', v_other_session
    );
    raise exception 'closed scope register must fail';
  exception when raise_exception then
    get stacked diagnostics v_error = pg_exception_detail;
    assert v_error = 'KC_PUSH_SESSION_STALE', 'old pending POST must not reopen a logged-out scope';
  end;
  assert not has_function_privilege(
    'authenticated', 'public.kc_rt_register_bound_push_device(uuid,text,text,text,uuid)', 'EXECUTE'
  ), 'client roles cannot invoke the service-only RPC';
  assert not has_function_privilege(
    'anon', 'public.kc_push_claim_bound_deliveries(integer,integer,integer,timestamptz)', 'EXECUTE'
  ), 'unauthenticated users cannot claim a delivery';
end;
$$;
rollback;
