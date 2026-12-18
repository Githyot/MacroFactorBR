"""Gera apple/HeavyFactorCore/Sources/HeavyFactorCore/Resources/exercise-guides.json.

Guias próprios (pt/en) no estilo do "Guia de Execução dos Treinos" do HP, termos de busca no ExerciseDB
(as animações são baixadas pelo app na hora; nada da ExerciseDB fica no repositório) e as regras gerais.
Rodar: python3 scripts/guides/build.py
"""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(__file__))
from base import G
import g_upper, g_arms, g_legs  # noqa: F401 (registram em G)

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "apple", "HeavyFactorCore", "Sources", "HeavyFactorCore", "Resources")
lib = json.load(open(os.path.join(ROOT, "exercises.json")))
ids = {e["id"] for e in lib}
missing = sorted(set(G) - ids)
assert not missing, f"ids fora da biblioteca: {missing}"

EQUIP = {"maquina": "lever", "articulada": "lever", "polia": "cable", "halter": "dumbbell", "barra": "barbell",
         "barra_w": "ez barbell", "smith": "smith", "elastico": "band", "kettlebell": "kettlebell", "suspenso": "suspension"}

def query(e):
    if e["id"] in G:
        return G[e["id"]]["edb"]
    frames = e.get("frames") or []
    if not frames:
        return None
    name = frames[0].split("/")[-2]
    name = re.sub(r"_-_.*$", "", name).replace("_", " ").replace("-", " ").lower()
    eq = EQUIP.get(e["equipment"])
    if eq and eq.split()[-1] not in name:
        name = f"{eq} {name}"
    return name

edb = {e["id"]: q for e in lib if (q := query(e))}

rules = {
    "pt": [
        "**Dupla progressão:** mantenha a carga fixa em todas as séries. Só suba quando bater o topo da faixa em todas (ex.: 12, 12, 12 em 8–12). Suba o menor degrau possível.",
        "**Queda de reps:** cair 1–3 reps entre as séries é o ideal. Se cair mais, descanse o tempo todo do timer ou deixe 1 rep a mais na reserva na série anterior.",
        "**RPE:** 8–9 nos compostos (sobram 1–2 reps); 9–10 na última série dos isoladores.",
        "**Cadência:** desça em 2–3 s, suba com força, amplitude completa.",
        "**Aquecimento:** 5 min de air bike. No 1º exercício de cada grupo, faça séries de aquecimento: ~50% × 10 e ~75% × 5. Descanse 30–60 s depois da 1ª e 1:00–1:30 depois da 2ª.",
        "**Máquinas:** use sempre a mesma máquina. Se trocar, crie outro exercício.",
        "**Cardio pós-treino:** 15–20 min leves (bike, elíptico ou esteira inclinada).",
    ],
    "en": [
        "**Double progression:** keep the same load on every set. Only go up once you hit the top of the range on all of them (e.g. 12, 12, 12 in 8–12). Use the smallest jump available.",
        "**Rep drop:** losing 1–3 reps between sets is ideal. If you lose more, rest the full timer or leave 1 more rep in reserve on the previous set.",
        "**RPE:** 8–9 on compounds (1–2 reps left); 9–10 on the last set of isolations.",
        "**Tempo:** lower in 2–3 s, lift with intent, full range of motion.",
        "**Warm-up:** 5 min on the air bike. On the first exercise for each muscle group, do warm-up sets: ~50% × 10 and ~75% × 5. Rest 30–60 s after the first and 1:00–1:30 after the second.",
        "**Machines:** always use the same machine. If you switch, log it as a different exercise.",
        "**Post-workout cardio:** 15–20 easy minutes (bike, elliptical or incline treadmill).",
    ],
}

guides = {k: {"pt": v["pt"], "en": v["en"]} for k, v in sorted(G.items())}
out = {"guides": guides, "edb": dict(sorted(edb.items())), "rules": rules}
path = os.path.join(ROOT, "exercise-guides.json")
with open(path, "w") as f:
    json.dump(out, f, ensure_ascii=False, indent=1)
print(f"{len(guides)} guias, {len(edb)} buscas → {os.path.relpath(path)}")
