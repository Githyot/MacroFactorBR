#!/usr/bin/env python3
"""Envia a base montada por build_catalog.py para a tabela public.food_catalog do Supabase.

Usa a API de gerenciamento (a mesma de scripts/supabase-migrate.sh), então só precisa do token de
acesso. Grava em lotes com upsert e, no fim, apaga o que não veio nesta carga (produto que saiu da
fonte). Se um lote falhar, a carga para antes de apagar qualquer coisa.

Uso: SUPABASE_ACCESS_TOKEN=... PROJECT_REF=... load_catalog.py catalog.jsonl
     load_catalog.py --sql-dir pasta catalog.jsonl   (só gera os arquivos .sql, sem enviar)
"""
import argparse, json, os, sys, time, urllib.error, urllib.request
from datetime import datetime, timezone

COLS = ["id", "source", "barcode", "name", "brand", "category", "per100g", "serving_grams",
        "serving_description", "liquid", "popularity"]
BATCH = 1500


def lit(v):
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, dict):
        return "'" + json.dumps(v, ensure_ascii=False, separators=(",", ":")).replace("'", "''") + "'::jsonb"
    return "'" + str(v).replace("'", "''") + "'"


def batches(rows, stamp):
    for i in range(0, len(rows), BATCH):
        values = ",\n".join("(" + ", ".join(lit(r[c]) for c in COLS) + f", '{stamp}')" for r in rows[i:i + BATCH])
        updates = ", ".join(f"{c} = excluded.{c}" for c in COLS[1:] + ["loaded_at"])
        yield (f"insert into public.food_catalog ({', '.join(COLS)}, loaded_at) values\n{values}\n"
               f"on conflict (id) do update set {updates};")


def cleanup_sql(stamp, sources):
    srcs = ", ".join(lit(s) for s in sorted(sources))
    return f"delete from public.food_catalog where source in ({srcs}) and loaded_at < '{stamp}';"


def run(sql, token, ref):
    body = json.dumps({"query": sql, "read_only": False}).encode()
    for attempt in range(4):
        req = urllib.request.Request(f"https://api.supabase.com/v1/projects/{ref}/database/query", data=body, method="POST",
                                     headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=120) as res:
                return json.loads(res.read() or b"null")
        except urllib.error.HTTPError as e:
            msg = e.read().decode(errors="replace")[:500]
            if e.code < 500 and e.code != 429:
                raise SystemExit(f"::error::Supabase respondeu {e.code}: {msg}")
            print(f"Supabase respondeu {e.code}, tentando de novo…", file=sys.stderr)
        except urllib.error.URLError as e:
            print(f"falha de rede ({e.reason}), tentando de novo…", file=sys.stderr)
        time.sleep(2 ** attempt * 3)
    raise SystemExit("::error::Não deu para falar com o Supabase.")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("jsonl")
    ap.add_argument("--sql-dir")
    a = ap.parse_args()
    rows = [json.loads(l) for l in open(a.jsonl, encoding="utf-8") if l.strip()]
    if len(rows) < 500:
        raise SystemExit(f"::error::Só {len(rows)} alimentos na carga; algo deu errado na montagem.")
    stamp = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    sqls = list(batches(rows, stamp)) + [cleanup_sql(stamp, {r["source"] for r in rows})]
    if a.sql_dir:
        os.makedirs(a.sql_dir, exist_ok=True)
        for i, s in enumerate(sqls):
            open(os.path.join(a.sql_dir, f"{i:03d}.sql"), "w", encoding="utf-8").write(s)
        print(f"{len(sqls)} arquivos em {a.sql_dir}")
        return
    token, ref = os.environ.get("SUPABASE_ACCESS_TOKEN"), os.environ.get("PROJECT_REF")
    if not token or not ref:
        raise SystemExit("::error::Defina SUPABASE_ACCESS_TOKEN e PROJECT_REF.")
    for i, s in enumerate(sqls[:-1]):
        run(s, token, ref)
        print(f"lote {i + 1}/{len(sqls) - 1}")
    run(sqls[-1], token, ref)
    counts = run("select source, count(*) as n from public.food_catalog group by source order by source;", token, ref)
    print("na base:", ", ".join(f"{c['source']}: {c['n']}" for c in counts or []))


if __name__ == "__main__":
    main()
