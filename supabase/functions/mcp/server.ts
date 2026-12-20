// Servidor MCP (Model Context Protocol) do HeavyFactor, no transporte "Streamable HTTP" sem sessão:
// cada POST traz uma mensagem JSON-RPC e recebe a resposta em JSON. O login é OAuth 2.1 feito pelo
// próprio Supabase Auth; aqui só validamos o token e anunciamos onde fica o servidor de autorização
// (RFC 9728, "protected resource metadata").
//
// Este arquivo não depende do Deno nem do Supabase: index.ts injeta a autenticação e o banco,
// e os testes usam versões falsas.

import { adoptCatalogFoods, repairState, AppState, CatalogApi, CatalogHit, isCatalogId, referencedFoodIds, ToolContext, ToolError, TOOL_BY_NAME, toolList } from './tools.ts';

export const SUPPORTED_PROTOCOL_VERSIONS = ['2025-11-25', '2025-06-18', '2025-03-26', '2024-11-05'];
const SERVER_VERSION = '1.0.0';

const INSTRUCTIONS = `HeavyFactor é um app brasileiro de dieta e treino focado em musculação e ganho de massa magra.
Comece por get_overview para ver perfil, metas e o dia de hoje. Valores de alimentos são por 100 g; o diário guarda gramas.
Para achar um alimento use search_foods (conta + base de alimentos do HeavyFactor) ou lookup_barcode com o código de barras, antes de cadastrar um novo.
Antes de gravar (log_foods, log_weight, update_goals, save_routine, delete_diary_entries), mostre ao usuário o que vai mudar e peça confirmação.
Responda em português do Brasil. Não sugira doses de medicamentos.`;

export type StoredState = { data: AppState; updatedAt: string };

export type Deps = {
  /** URL pública deste servidor (ex.: https://<ref>.supabase.co/functions/v1/mcp). */
  resourceUrl: string;
  /** Emissor OAuth (ex.: https://<ref>.supabase.co/auth/v1). */
  authorizationServer: string;
  authenticate: (token: string) => Promise<{ userId: string } | null>;
  load: (userId: string, token: string) => Promise<StoredState | null>;
  /** Grava só se ninguém mudou desde prevUpdatedAt; devolve false se houve conflito. */
  save: (userId: string, token: string, data: AppState, prevUpdatedAt: string, newUpdatedAt: string) => Promise<boolean>;
  /** Base de alimentos do HeavyFactor, lida com o token do usuário. Sem ela, só os alimentos da conta. */
  catalog?: (token: string) => CatalogApi;
  timeZone?: string;
  now?: () => Date;
  newId?: () => string;
};

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, content-type, mcp-protocol-version, mcp-session-id, last-event-id',
  'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
  'Access-Control-Expose-Headers': 'www-authenticate, mcp-session-id',
};

function json(body: unknown, status = 200, extra: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(body), { status, headers: { ...CORS, 'Content-Type': 'application/json', ...extra } });
}

function rpcError(id: unknown, code: number, message: string) {
  return { jsonrpc: '2.0', id: id ?? null, error: { code, message } };
}

export function todayIn(timeZone: string, now: Date): string {
  // en-CA formata como AAAA-MM-DD.
  return new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(now);
}

function defaultId(): string {
  return `${Date.now().toString(36)}-${crypto.randomUUID().slice(0, 8)}`;
}

export function metadataUrl(resourceUrl: string): string {
  return `${resourceUrl.replace(/\/$/, '')}/.well-known/oauth-protected-resource`;
}

export function createHandler(deps: Deps) {
  const timeZone = deps.timeZone ?? 'America/Sao_Paulo';
  const now = deps.now ?? (() => new Date());
  const newId = deps.newId ?? defaultId;

  const unauthorized = (description: string) =>
    json({ error: 'invalid_token', error_description: description }, 401, {
      // Só ASCII: o gateway do Supabase descarta o cabeçalho inteiro se houver acento,
      // e sem ele o Claude não acha o login ("doesn't seem to be a connector").
      'WWW-Authenticate': `Bearer resource_metadata="${metadataUrl(deps.resourceUrl)}", error="invalid_token"`,
    });

  async function callTool(name: string, args: Record<string, unknown>, userId: string, token: string) {
    const tool = TOOL_BY_NAME.get(name);
    if (!tool) return { error: rpcError(null, -32602, `Ferramenta desconhecida: ${name}`) };
    const catalog = deps.catalog?.(token);
    // Consultas à base de alimentos ficam fora do laço de gravação (não mudam entre tentativas).
    // Se a base falhar, a ferramenta segue só com os alimentos da conta (prefetched fica undefined).
    let prefetched: unknown;
    if (tool.prefetch && catalog) {
      prefetched = await tool.prefetch(args ?? {}, catalog).catch((e) => {
        // Aparece nos logs da função; a ferramenta segue com os alimentos da conta.
        console.error(`base de alimentos falhou em ${name}:`, e?.message ?? e);
        return undefined;
      });
    }
    // Escrita que cita alimento da base (off-…, hf-…, shared-…) que a conta ainda não tem:
    // busca uma vez para copiar para a conta.
    let adopt: CatalogHit[] | undefined;
    const cited = tool.readOnly || !catalog ? [] : referencedFoodIds(args ?? {}).filter(isCatalogId);
    // Escritas usam controle otimista: se o app gravou no meio, relê e tenta de novo.
    for (let attempt = 0; attempt < 3; attempt++) {
      const stored = await deps.load(userId, token);
      if (!stored) {
        return {
          result: toolError(
            'Ainda não há dados do HeavyFactor na nuvem para esta conta. No app, entre com o mesmo e-mail (Perfil › Conta) para sincronizar, e tente de novo.',
          ),
        };
      }
      const d = now();
      const ctx: ToolContext = { today: todayIn(timeZone, d), timeZone, nowIso: d.toISOString().replace(/\.\d{3}Z$/, 'Z'), newId, prefetched };
      const state = structuredClone(stored.data);
      const missing = cited.filter((id) => !state.customFoods?.[id]);
      if (missing.length && catalog && adopt === undefined) adopt = await catalog.items(missing.slice(0, 50)).catch((e) => {
        console.error('base de alimentos falhou ao copiar itens:', e?.message ?? e);
        return [];
      });
      if (missing.length && adopt?.length) adoptCatalogFoods(state, adopt, ctx.nowIso);
      let out: unknown;
      try {
        out = tool.run(state, args ?? {}, ctx);
      } catch (e) {
        if (e instanceof ToolError) return { result: toolError(e.message) };
        throw e;
      }
      if (!tool.readOnly) {
        const updatedAt = d.toISOString();
        // O app Expo compara este campo para saber qual versão é a mais nova.
        state.updatedAt = updatedAt;
        repairState(state);
        const ok = await deps.save(userId, token, state, stored.updatedAt, updatedAt);
        if (!ok) continue;
      }
      return { result: { content: [{ type: 'text', text: JSON.stringify(out, null, 2) }], structuredContent: out, isError: false } };
    }
    return { result: toolError('Os dados mudaram enquanto eu gravava (o app estava sincronizando). Tente de novo.') };
  }

  async function handleMessage(msg: Record<string, unknown>, userId: string, token: string): Promise<unknown | undefined> {
    const id = msg.id;
    const isNotification = id === undefined;
    if (msg.jsonrpc !== '2.0' || typeof msg.method !== 'string') {
      // Respostas do cliente (não usamos requisições do servidor) são ignoradas.
      return isNotification || 'result' in msg || 'error' in msg ? undefined : rpcError(id, -32600, 'Requisição inválida');
    }
    if (isNotification) return undefined;
    const params = (msg.params ?? {}) as Record<string, unknown>;
    switch (msg.method) {
      case 'initialize': {
        const asked = String(params.protocolVersion ?? '');
        return {
          jsonrpc: '2.0',
          id,
          result: {
            protocolVersion: SUPPORTED_PROTOCOL_VERSIONS.includes(asked) ? asked : SUPPORTED_PROTOCOL_VERSIONS[0],
            capabilities: { tools: { listChanged: false } },
            serverInfo: { name: 'heavyfactor', title: 'HeavyFactor', version: SERVER_VERSION },
            instructions: INSTRUCTIONS,
          },
        };
      }
      case 'ping':
        return { jsonrpc: '2.0', id, result: {} };
      case 'tools/list':
        return { jsonrpc: '2.0', id, result: { tools: toolList() } };
      case 'tools/call': {
        const { result, error } = await callTool(String(params.name), (params.arguments ?? {}) as Record<string, unknown>, userId, token);
        return error ? { ...error, id } : { jsonrpc: '2.0', id, result };
      }
      case 'resources/list':
        return { jsonrpc: '2.0', id, result: { resources: [] } };
      case 'prompts/list':
        return { jsonrpc: '2.0', id, result: { prompts: [] } };
      default:
        return rpcError(id, -32601, `Método não suportado: ${msg.method}`);
    }
  }

  return async function handle(req: Request): Promise<Response> {
    const path = new URL(req.url).pathname;
    if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });

    if (path.endsWith('/.well-known/oauth-protected-resource')) {
      return json({
        resource: deps.resourceUrl,
        authorization_servers: [deps.authorizationServer],
        bearer_methods_supported: ['header'],
        resource_name: 'HeavyFactor',
        resource_documentation: 'https://github.com/Githyot/MacroFactorBR/blob/main/docs/conector-claude.md',
      });
    }

    const header = req.headers.get('authorization') ?? '';
    const token = /^Bearer\s+(.+)$/i.exec(header)?.[1]?.trim();
    if (!token) return unauthorized('Faça login no HeavyFactor');
    const auth = await deps.authenticate(token);
    if (!auth) return unauthorized('Sessão expirada ou inválida');

    // Sem SSE: não há mensagens iniciadas pelo servidor nem sessão para encerrar.
    if (req.method === 'GET' || req.method === 'DELETE') return new Response(null, { status: 405, headers: { ...CORS, Allow: 'POST' } });
    if (req.method !== 'POST') return new Response(null, { status: 405, headers: { ...CORS, Allow: 'POST' } });

    let body: unknown;
    try {
      body = await req.json();
    } catch {
      return json(rpcError(null, -32700, 'JSON inválido'), 400);
    }
    try {
      if (Array.isArray(body)) {
        const out = (await Promise.all(body.map((m) => handleMessage(m, auth.userId, token)))).filter((r) => r !== undefined);
        return out.length ? json(out) : new Response(null, { status: 202, headers: CORS });
      }
      if (!body || typeof body !== 'object') return json(rpcError(null, -32600, 'Requisição inválida'), 400);
      const out = await handleMessage(body as Record<string, unknown>, auth.userId, token);
      return out === undefined ? new Response(null, { status: 202, headers: CORS }) : json(out);
    } catch (e) {
      console.error('mcp', e);
      const id = !Array.isArray(body) && body && typeof body === 'object' ? (body as Record<string, unknown>).id : null;
      return json(rpcError(id, -32603, 'Erro interno no servidor do HeavyFactor'), 500);
    }
  };
}

function toolError(message: string) {
  return { content: [{ type: 'text', text: message }], isError: true };
}
