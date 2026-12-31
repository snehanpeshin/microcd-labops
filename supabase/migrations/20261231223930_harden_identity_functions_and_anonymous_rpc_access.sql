ALTER FUNCTION public.current_user_id() SET search_path TO pg_catalog;
ALTER FUNCTION public.current_user_email() SET search_path TO pg_catalog;
REVOKE EXECUTE ON FUNCTION public.accept_invitation(text), public.create_workspace(text,text), public.issue_invitation(text,public.member_role,integer) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;
