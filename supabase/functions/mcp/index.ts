// Conector do HeavyFactor para o Claude (servidor MCP remoto).
// Endereço para colar no Claude: https://<ref>.supabase.co/functions/v1/mcp
// Passo a passo de configuração em docs/conector-claude.md.
//
// verify_jwt fica desligado (config.toml) porque o Claude precisa chegar aqui sem token para
// descobrir onde fazer login; o token é validado em authenticate() e o banco é lido com ele,
// então a RLS de user_state garante que cada pessoa só vê os próprios dados.

import { createClient } from 'npm:@supabase/supabase-js@2.118.0';

import { createHandler } from './server.ts';
import type { CatalogHit } from './tools.ts';

const url = Deno.env.get('SUPABASE_URL')!;
const anonKey = Deno.env.get('SUPABASE_ANON_KEY')!;
// Endereço público da função (o SUPABASE_URL de dentro da função já é o público do projeto).
const resourceUrl = Deno.env.get('MCP_RESOURCE_URL') ?? `${url}/functions/v1/mcp`;

function userClient(token: string) {
  return createClient(url, anonKey, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

const handler = createHandler({
  resourceUrl,
  authorizationServer: `${url}/auth/v1`,
  timeZone: Deno.env.get('APP_TIMEZONE') ?? 'America/Sao_Paulo',
  // Base de alimentos (migration 0003): funções do banco, lidas com o token do usuário.
  catalog: (token) => {
    const db = userClient(token);
    const rpc = async (fn: string, params: Record<string, unknown>) => {
      const { data, error } = await db.rpc(fn, params);
      if (error) throw error;
      return (data ?? []) as CatalogHit[];
    };
    return {
      search: (query, limit) => rpc('search_food_catalog', { q: query, max_results: limit }),
      byBarcode: (code) => rpc('food_by_barcode', { code }),
      items: (ids) => rpc('food_catalog_items', { ids }),
    };
  },
  authenticate: async (token) => {
    const { data, error } = await userClient(token).auth.getUser(token);
    return error || !data.user ? null : { userId: data.user.id };
  },
  load: async (userId, token) => {
    const { data, error } = await userClient(token).from('user_state').select('data, updated_at').eq('user_id', userId).maybeSingle();
    if (error) throw error;
    return data ? { data: data.data, updatedAt: data.updated_at } : null;
  },
  save: async (userId, token, state, prevUpdatedAt, newUpdatedAt) => {
    const { data, error } = await userClient(token)
      .from('user_state')
      .update({ data: state, updated_at: newUpdatedAt })
      .eq('user_id', userId)
      .eq('updated_at', prevUpdatedAt)
      .select('user_id');
    if (error) throw error;
    return (data ?? []).length === 1;
  },
});

Deno.serve(handler);
