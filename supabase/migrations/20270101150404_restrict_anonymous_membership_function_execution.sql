-- Reduce public RPC exposure while preserving authenticated and server access.
REVOKE EXECUTE ON FUNCTION public.is_org_member(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.has_org_role(uuid, public.member_role[]) FROM PUBLIC, anon;

-- Fail the migration if an unexpected role inheritance or missing grant remains.
DO $$
BEGIN
  IF has_function_privilege('anon', 'public.is_org_member(uuid)', 'EXECUTE') OR has_function_privilege('anon', 'public.has_org_role(uuid, public.member_role[])', 'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous membership function access remains';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.is_org_member(uuid)', 'EXECUTE') OR NOT has_function_privilege('authenticated', 'public.has_org_role(uuid, public.member_role[])', 'EXECUTE') OR NOT has_function_privilege('service_role', 'public.is_org_member(uuid)', 'EXECUTE') OR NOT has_function_privilege('service_role', 'public.has_org_role(uuid, public.member_role[])', 'EXECUTE') THEN
    RAISE EXCEPTION 'Required authenticated or server access is missing';
  END IF;
END $$;
