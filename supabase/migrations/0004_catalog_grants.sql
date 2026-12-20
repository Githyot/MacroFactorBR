-- A busca da base de alimentos (search_food_catalog, food_by_barcode) usa extensions.unaccent.
-- Em projeto criado sem "Grant API access automatically", anon e authenticated não têm acesso ao
-- schema extensions: a função falhava com "permission denied for schema extensions" para o app e
-- para o conector do Claude (que mostrava só os alimentos da conta), embora funcionasse como postgres.

grant usage on schema extensions to anon, authenticated, service_role;

-- Avisa a API (PostgREST) para reler as funções e permissões.
notify pgrst, 'reload schema';
