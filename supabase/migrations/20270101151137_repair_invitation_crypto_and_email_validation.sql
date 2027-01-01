-- Repair invitation cryptography without broadening RPC privileges or search_path.
CREATE OR REPLACE FUNCTION public.accept_invitation(raw_token text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare invite invitations%rowtype; account_email text; caller_id text;
begin
  caller_id := public.ensure_current_profile(); account_email := public.current_user_email();
  select * into invite from invitations where token_hash=encode(extensions.digest(raw_token,'sha256'),'hex') for update;
  if invite.id is null then raise exception 'Invitation not found'; end if;
  if invite.revoked_at is not null then raise exception 'Invitation revoked'; end if;
  if invite.accepted_at is not null then raise exception 'Invitation already accepted'; end if;
  if invite.expires_at <= now() then raise exception 'Invitation expired'; end if;
  if nullif(trim(account_email), '') is null or lower(invite.email) is distinct from lower(account_email) then raise exception 'Invitation email does not match the signed-in account'; end if;
  if exists(select 1 from organization_members where user_id=caller_id and status='active') then raise exception 'Account already belongs to an active workspace'; end if;
  insert into organization_members(organization_id,user_id,role,status) values(invite.organization_id,caller_id,invite.role,'active')
  on conflict(organization_id,user_id) do update set role=excluded.role,status='active';
  update invitations set accepted_at=now(),accepted_by=caller_id where id=invite.id;
  insert into activity_log(organization_id,actor_id,action,record_type,record_id,summary) values(invite.organization_id,caller_id,'invitation_accepted','Invitation',invite.id,'Organization invitation accepted');
  return invite.organization_id;
end $function$;

CREATE OR REPLACE FUNCTION public.issue_invitation(target_email text, assigned_role member_role, ttl_hours integer DEFAULT 72)
 RETURNS TABLE(invitation_id uuid, raw_token text, expires_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare caller_id text; caller_org uuid; caller_role public.member_role; token text; invite_id uuid; expiry timestamptz;
begin
  caller_id := public.ensure_current_profile();
  select organization_id, role into caller_org, caller_role from organization_members where user_id = caller_id and status = 'active' limit 1;
  if caller_org is null or caller_role not in ('owner','admin') then raise exception 'Not authorized'; end if;
  if assigned_role = 'owner' or (caller_role = 'admin' and assigned_role = 'admin') then raise exception 'Role assignment not authorized'; end if;
  if ttl_hours < 1 or ttl_hours > 168 then raise exception 'Invalid invitation lifetime'; end if;
  if exists(select 1 from profiles p join organization_members m on m.user_id=p.id where m.organization_id=caller_org and lower(p.email)=lower(trim(target_email)) and m.status='active') then raise exception 'User is already a member'; end if;
  token := encode(extensions.gen_random_bytes(32), 'hex'); expiry := now() + make_interval(hours => ttl_hours);
  insert into invitations(organization_id,email,role,token_hash,invited_by,expires_at,last_sent_at)
  values(caller_org,lower(trim(target_email)),assigned_role,encode(extensions.digest(token,'sha256'),'hex'),caller_id,expiry,now())
  on conflict(organization_id,email) do update set role=excluded.role,token_hash=excluded.token_hash,invited_by=excluded.invited_by,expires_at=excluded.expires_at,accepted_at=null,accepted_by=null,revoked_at=null,revoked_by=null,resend_count=invitations.resend_count+1,last_sent_at=now()
  returning id into invite_id;
  insert into activity_log(organization_id,actor_id,action,record_type,record_id,summary) values(caller_org,caller_id,'invitation_sent','Invitation',invite_id,'Organization invitation issued');
  return query select invite_id, token, expiry;
end $function$;

-- Keep token generation and acceptance restricted to authenticated/server roles.
REVOKE EXECUTE ON FUNCTION public.issue_invitation(text, public.member_role, integer) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.accept_invitation(text) FROM PUBLIC, anon;
