-- Permissões explícitas da API. Projetos novos do Supabase podem ser criados sem
-- "Grant API access to new tables automatically"; sem estes grants o app e as funções
-- recebem "permission denied" mesmo com as políticas de RLS certas. A RLS continua valendo.

grant usage on schema public to anon, authenticated, service_role;

grant all on all tables in schema public to service_role;

grant select on public.profiles to authenticated;
grant update (consent_at) on public.profiles to authenticated;
grant select, insert, update, delete on public.user_state to authenticated;
grant select, insert on public.shared_foods to authenticated;
grant select, insert on public.food_reports to authenticated;
grant select on public.ai_usage to authenticated;
