-- Forward-only migration: safe lookup for latest deactivation reason on banned accounts.
-- Service-role only; returns only sanitized reason text when the account is currently
-- deactivated (banned_until > now()) and the latest status-change audit entry is
-- 'user_deactivated' (never leaks stale reasons after reactivation or internal admin data).
begin;

create function public.kc_auth_deactivation_reason(
  p_email text default null,
  p_user_id uuid default null
)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when latest.action_type = 'user_deactivated'
      then nullif(btrim(latest.reason), '')
    else null
  end
  from auth.users as u
  join lateral (
    select l.action_type, l.reason
    from public.admin_action_logs as l
    where l.target_user_id = u.id
      and l.action_type in ('user_deactivated', 'user_reactivated')
    order by l.created_at desc, l.id desc
    limit 1
  ) as latest on true
  where u.banned_until > now()
    and (
      (p_user_id is not null and u.id = p_user_id)
      or (
        p_user_id is null
        and p_email is not null
        and lower(u.email) = lower(btrim(p_email))
      )
    )
  limit 1
$$;

revoke all on function public.kc_auth_deactivation_reason(text, uuid)
  from public, anon, authenticated;
grant execute on function public.kc_auth_deactivation_reason(text, uuid)
  to service_role;

commit;
