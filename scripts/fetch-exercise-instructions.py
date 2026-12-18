#!/usr/bin/env python3
"""Gera apple/HeavyFactorCore/.../exercise-instructions.json com o passo a passo (em inglês) do
Free Exercise DB (domínio público), para cada exercício da biblioteca que tem imagens de lá.
O app traduz para português no próprio iPhone (framework Translation).

    python3 scripts/fetch-exercise-instructions.py
"""
import json, re, urllib.request, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
RES = ROOT / "apple/HeavyFactorCore/Sources/HeavyFactorCore/Resources"
URL = "https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/dist/exercises.json"

fedb = {e["id"]: e for e in json.load(urllib.request.urlopen(URL))}
ours = json.load(open(RES / "exercises.json"))
out = {}
for e in ours:
    frames = e.get("frames") or []
    if not frames:
        continue
    m = re.search(r"/exercises/([^/]+)/", frames[0])
    src = fedb.get(m.group(1)) if m else None
    if src and src.get("instructions"):
        out[e["id"]] = [s.strip() for s in src["instructions"] if s.strip()]
json.dump(out, open(RES / "exercise-instructions.json", "w"), ensure_ascii=False, indent=0, sort_keys=True)
print(len(out), "exercícios com passo a passo")
