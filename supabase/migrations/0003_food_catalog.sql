-- Base de alimentos do HeavyFactor: um catálogo nosso, lido por todos os apps e pelo conector do Claude.
--
-- Fontes (carregadas por scripts/foods/build_catalog.py na ação "Base de alimentos"):
--   taco        Tabela Brasileira de Composição de Alimentos (TACO, NEPA/Unicamp), alimentos comuns.
--   off         Open Food Facts, produtos vendidos no Brasil com código de barras (licença ODbL 1.0:
--               a base derivada continua aberta e com atribuição).
--   heavyfactor Rótulos conferidos à mão (scripts/foods/heavyfactor.csv).
-- Os rótulos que as pessoas leem no app (shared_foods) entram na busca pela função abaixo.
--
-- Não copiamos bases de terceiros que proíbem guardar os dados (ex.: FatSecret só permite cache de 24 h).

create extension if not exists pg_trgm with schema extensions;
create extension if not exists unaccent with schema extensions;

-- Texto de busca: minúsculo, sem acento e só com letras, números e espaços.
-- unaccent não é imutável (o dicionário pode mudar); fixar o dicionário deixa usar em índice.
create function public.food_search_key(t text) returns text
language sql immutable parallel safe set search_path = '' as $$
  select trim(regexp_replace(lower(extensions.unaccent('extensions.unaccent'::regdictionary, coalesce(t, ''))), '[^a-z0-9]+', ' ', 'g'))
$$;

create table public.food_catalog (
  id text primary key check (id ~ '^(taco|off|hf)-[A-Za-z0-9_-]{1,40}$'),
  source text not null check (source in ('taco', 'off', 'heavyfactor')),
  barcode text check (barcode ~ '^[0-9]{6,14}$'),
  name text not null check (length(name) between 2 and 160),
  brand text check (length(brand) <= 80),
  category text check (length(category) <= 80),
  -- Mesmas chaves e unidades do Nutrients do app (kcal, protein, carbs, fat, fiber, sodium em mg...).
  per100g jsonb not null check (jsonb_typeof(per100g) = 'object'),
  serving_grams numeric check (serving_grams > 0 and serving_grams < 5000),
  serving_description text check (length(serving_description) <= 60),
  liquid boolean not null default false,
  -- Quanto maior, mais para cima na busca (produtos mais escaneados no Open Food Facts).
  popularity int not null default 0,
  search text generated always as (public.food_search_key(name || ' ' || coalesce(brand, ''))) stored,
  loaded_at timestamptz not null default now()
);
create index food_catalog_barcode_idx on public.food_catalog (ltrim(barcode, '0')) where barcode is not null;
create index food_catalog_search_idx on public.food_catalog using gin (search extensions.gin_trgm_ops);

alter table public.food_catalog enable row level security;
-- Dado público (nutrição de produtos), sem nada de usuário: qualquer um lê, só o servidor grava.
create policy "ler catálogo" on public.food_catalog for select to anon, authenticated using (true);
grant select on public.food_catalog to anon, authenticated;
grant all on public.food_catalog to service_role;

-- Resultado único para o catálogo e para os rótulos compartilhados.
create type public.food_hit as (
  id text,
  source text,
  barcode text,
  name text,
  brand text,
  category text,
  per100g jsonb,
  serving_grams numeric,
  serving_description text,
  liquid boolean,
  status text
);

-- Busca por palavras (todas precisam aparecer, sem acento e em qualquer ordem).
-- Ordem: nome começando pela busca, TACO antes de produtos (genéricos primeiro), mais populares,
-- nomes mais curtos. Os rótulos compartilhados só aparecem para quem está logado (RLS de shared_foods).
create function public.search_food_catalog(q text, max_results int default 20)
returns setof public.food_hit
language sql stable set search_path = '' as $$
  with k as (
    select public.food_search_key(q) as key,
           array(select '%' || w || '%' from unnest(string_to_array(public.food_search_key(q), ' ')) w where w <> '') as pats
  ),
  hits as (
    select c.id, c.source, c.barcode, c.name, c.brand, c.category, c.per100g, c.serving_grams,
           c.serving_description, c.liquid, 'verified'::text as status,
           c.search, c.popularity, (c.source = 'taco') as generic
    from public.food_catalog c, k
    where cardinality(k.pats) > 0 and c.search like all (k.pats)
    union all
    select 'shared-' || s.id, 'shared', s.barcode, s.name, s.brand, null, s.per100g, s.serving_grams,
           s.serving_description, s.liquid, s.status,
           public.food_search_key(s.name || ' ' || coalesce(s.brand, '')), 1000000 + s.confirmations, false
    from public.shared_foods s, k
    where cardinality(k.pats) > 0 and s.status <> 'rejected'
      and public.food_search_key(s.name || ' ' || coalesce(s.brand, '')) like all (k.pats)
  )
  select h.id, h.source, h.barcode, h.name, h.brand, h.category, h.per100g, h.serving_grams,
         h.serving_description, h.liquid, h.status
  from hits h, k
  order by (h.search like k.key || '%') desc, h.generic desc, h.popularity desc, length(h.name)
  limit least(greatest(coalesce(max_results, 20), 1), 50)
$$;

-- Produto pelo código de barras (ignora zeros à esquerda: UPC-A de 12 dígitos = EAN-13 com 0 na frente).
-- Rótulo conferido por usuários vem antes do catálogo; rótulo ainda pendente, por último.
create function public.food_by_barcode(code text)
returns setof public.food_hit
language sql stable set search_path = '' as $$
  with k as (select ltrim(regexp_replace(coalesce(code, ''), '[^0-9]', '', 'g'), '0') as c)
  select id, source, barcode, name, brand, category, per100g, serving_grams, serving_description, liquid, status
  from (
    select 'shared-' || s.id as id, 'shared' as source, s.barcode, s.name, s.brand, null::text as category, s.per100g,
           s.serving_grams, s.serving_description, s.liquid, s.status,
           case when s.status = 'verified' then 0 else 2 end as rank, s.confirmations as pop
    from public.shared_foods s, k
    where k.c <> '' and ltrim(s.barcode, '0') = k.c and s.status <> 'rejected'
    union all
    select c.id, c.source, c.barcode, c.name, c.brand, c.category, c.per100g, c.serving_grams,
           c.serving_description, c.liquid, 'verified', 1, c.popularity
    from public.food_catalog c, k
    where k.c <> '' and ltrim(c.barcode, '0') = k.c
  ) x
  order by rank, pop desc
  limit 3
$$;

-- Vários itens do catálogo de uma vez (o conector copia o alimento para a conta ao registrar).
create function public.food_catalog_items(ids text[])
returns setof public.food_hit
language sql stable set search_path = '' as $$
  select c.id, c.source, c.barcode, c.name, c.brand, c.category, c.per100g, c.serving_grams,
         c.serving_description, c.liquid, 'verified'
  from public.food_catalog c where c.id = any (ids[1:50])
  union all
  select 'shared-' || s.id, 'shared', s.barcode, s.name, s.brand, null, s.per100g, s.serving_grams,
         s.serving_description, s.liquid, s.status
  from public.shared_foods s
  where s.status <> 'rejected'
    and 'shared-' || s.id::text = any (ids[1:50])
$$;

grant execute on function public.food_search_key(text) to anon, authenticated, service_role;
grant execute on function public.search_food_catalog(text, int) to anon, authenticated, service_role;
grant execute on function public.food_by_barcode(text) to anon, authenticated, service_role;
grant execute on function public.food_catalog_items(text[]) to anon, authenticated, service_role;
