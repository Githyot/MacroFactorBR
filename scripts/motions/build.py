"""Gera as animações próprias dos exercícios.

Rodar: python3 scripts/motions/build.py [--preview]
Saída: apple/HeavyFactorCore/Sources/HeavyFactorCore/Resources/exercise-motions.json
       (--preview também gera scripts/motions/preview/index.html para ver no navegador)
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from kit import M, V
from engine import Motion
from feet import FEET, VARIANTS
import check
import proto, lib_push, lib_pull, lib_arms, lib_legs, lib_core  # noqa: F401 (registram em M)

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "apple", "HeavyFactorCore", "Sources", "HeavyFactorCore", "Resources")
lib = json.load(open(os.path.join(ROOT, "exercises.json")))
byid = {e["id"]: e for e in lib}
missing = sorted(i for i in (set(M) | set(FEET) | set(VARIANTS)) - set(byid) if not i.startswith("_"))
assert not missing, f"ids fora da biblioteca: {missing}"
nofn = sorted(i for i in VARIANTS if i not in V)
assert not nofn, f"variações sem função com opções (use exv): {nofn}"


def variants(i, base):
    """Uma animação por posição dos pés (feet.VARIANTS). A primeira é a padrão: só rótulo, dica e músculos."""
    out = []
    for k, v in enumerate(VARIANTS[i]):
        e = {"key": v["key"], "label": v["label"], "tip": v["tip"]}
        if v["primary"] is not None:
            e["primary"] = v["primary"]
        if v["secondary"] is not None:
            e["secondary"] = v["secondary"]
        if k > 0:
            m = Motion(M[i].cam)
            V[i](m, **v["opts"])
            d = m.bake()
            for f in ("dur", "names", "frames", "fixed", "props"):
                if f in ("frames",) or d[f] != base[f]:
                    e[f] = d[f]
        out.append(e)
    return out


def bound(d):
    """Caixa que contém o corpo e os aparelhos em todos os quadros: [x0, y0, z0, x1, y1, z1].
    As pontas da barra e as anilhas podem passar um pouco da borda."""
    P = []
    skip = {k for k, n in enumerate(d["names"]) if n[:2] in ("be", "bp") or n[0] == "a"}
    for f in d["frames"]:
        P += [(f[3 * k], f[3 * k + 1], f[3 * k + 2]) for k in range(len(d["names"])) if k not in skip]
    P += [tuple(p) for p in d["fixed"].values()]
    for v in d.get("variants", []):   # a câmera não pode pular ao trocar de variação
        if "frames" in v:
            names = v.get("names", d["names"])
            sk = {k for k, n in enumerate(names) if n[:2] in ("be", "bp") or n[0] == "a"}
            for f in v["frames"]:
                P += [(f[3 * k], f[3 * k + 1], f[3 * k + 2]) for k in range(len(names)) if k not in sk]
            P += [tuple(p) for p in v.get("fixed", d["fixed"]).values()]
    lo = [min(p[i] for p in P) for i in range(3)]
    hi = [max(p[i] for p in P) for i in range(3)]
    pad = 9
    return [round(lo[0] - pad, 1), 0.0, round(lo[2] - pad, 1), round(hi[0] + pad, 1), round(hi[1] + pad + 3, 1), round(hi[2] + pad, 1)]


out = {}
for i, m in sorted(M.items()):
    d = m.bake()
    if i in VARIANTS:
        d["variants"] = variants(i, d)
    d["bound"] = bound(d)
    if i in FEET:   # onde pôr os pés e o que cada variação enfatiza (mostrado no app abaixo da animação)
        d["feet"] = {"pt": FEET[i][0], "en": FEET[i][1]}
    out[i] = d

MDIR = os.path.join(ROOT, "motions")
os.makedirs(MDIR, exist_ok=True)
for old in os.listdir(MDIR):
    if old.startswith("motion-") and old[len("motion-"):-5] not in out:
        os.remove(os.path.join(MDIR, old))
total = 0
for i, d in out.items():
    p = os.path.join(MDIR, f"motion-{i}.json")
    with open(p, "w") as f:
        json.dump(d, f, ensure_ascii=False, separators=(",", ":"))
    total += os.path.getsize(p)
print(f"{len(out)} animações → {os.path.relpath(MDIR)} ({total // 1024} KB)")

# regras de biomecânica (check.py): amplitude, ângulos do tornozelo, barra sobre o pé, pés no chão etc.
errs = check.run(out, quiet=True)
for e in errs:
    print("ERRO", e)
if errs:
    sys.exit(f"{len(errs)} animações quebram as regras de check.py")
print("check.py: 0 erros")

if "--preview" in sys.argv:
    muscles = {i: {"primary": [byid[i]["primary"]], "secondary": byid[i].get("secondary", []), "name": byid[i]["name"]} for i in out if i in byid}
    html = open(os.path.join(HERE, "preview", "template.html")).read()
    import base64, gzip
    gz = base64.b64encode(gzip.compress(json.dumps(out, separators=(",", ":")).encode(), 9, mtime=0)).decode()
    html = html.replace("/*DATA*/", 'const MOTIONS_GZ = "' + gz + '";\nconst INFO = ' + json.dumps(muscles, ensure_ascii=False) + ";")
    html = html.replace("/*RENDER*/", open(os.path.join(HERE, "preview", "render.js")).read().replace("export function", "function").replace("export const", "const"))
    p = os.path.join(HERE, "preview", "index.html")
    open(p, "w").write(html)
    print("prévia →", os.path.relpath(p))
