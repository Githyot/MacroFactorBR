"""Verificação automática das animações (roda no fim do build.py e falha o build se uma regra quebrar).

Mede ângulos de joelho, quadril, tornozelo e cotovelo em todos os quadros e confere regras de biomecânica:
  1. tornozelo dentro do limite (dorsiflexão ≤ 35°, flexão plantar ≤ 60°), com exceções;
  2. amplitude mínima por padrão de movimento (agachamento/leg press, hinge, empurrar/puxar);
  3. barra sobre o meio do pé nos hinges e remadas curvadas;
  4. nada atravessa o chão (calcanhar, bola e ponta do pé);
  5. animações repetidas entre ids diferentes (aviso);
  6. aparelho do tamanho certo (plataforma do leg press).

Uso: python3 scripts/motions/check.py [id ...]   (sem ids: todas, a partir dos JSON gerados)
     python3 scripts/motions/check.py --table id ...   (mostra as medidas)
"""
import glob, hashlib, json, math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
MDIR = os.path.join(HERE, "..", "..", "apple", "HeavyFactorCore", "Sources", "HeavyFactorCore", "Resources", "motions")


# ---------- geometria ----------
def sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def add(a, b, k=1.0): return (a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k)
def mul(a, k): return (a[0] * k, a[1] * k, a[2] * k)
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def norm(a):
    l = math.sqrt(dot(a, a)) or 1e-9
    return (a[0] / l, a[1] / l, a[2] / l)
def ang(a, b): return math.degrees(math.acos(max(-1.0, min(1.0, dot(norm(a), norm(b))))))


def frames(d):
    names = d["names"]
    for f in d["frames"]:
        yield {n: (f[3 * k], f[3 * k + 1], f[3 * k + 2]) for k, n in enumerate(names)}


def knee(P, s):  # flexão do joelho (0 = esticado)
    return ang(sub(P["kn" + s], P["hp" + s]), sub(P["an" + s], P["kn" + s]))


def elbow(P, s):
    return ang(sub(P["el" + s], P["sh" + s]), sub(P["ha" + s], P["el" + s]))


def hip(P, s):  # flexão do quadril (0 = coxa alinhada ao tronco)
    up = sub(P["sh"], P["hip"]) if "lo" not in P else sub(P["lo"], P["hip"])
    return 180 - ang(up, sub(P["kn" + s], P["hp" + s]))


def foot_fwd(P, s):
    """Direção do pé, recuperada de calcanhar, bola do pé e tornozelo (ver engine._foot_from)."""
    he, ba, an = P["he" + s], P["ba" + s], P["an" + s]
    return norm(sub(mul(sub(ba, he), 7.5), mul(sub(an, he), 2.295)))


def ankle(P, s):  # + flexão plantar, − dorsiflexão
    return ang(sub(P["kn" + s], P["an" + s]), foot_fwd(P, s)) - 90


def measures(d):
    out = {k: [] for k in ("knee", "hip", "ankle", "elbow")}
    for P in frames(d):
        out["knee"].append(max(knee(P, "R"), knee(P, "L")) if False else knee(P, "R"))
        out["hip"].append(hip(P, "R"))
        out["ankle"].append(ankle(P, "R"))
        out["elbow"].append(elbow(P, "R"))
    return out


# ---------- regras ----------
SQUAT_LIKE = ["leg-press", "leg-press-unilateral", "leg-press-horizontal", "leg-press-pes-altos", "leg-press-vertical",
              "hack", "agachamento-pendulo", "agachamento-v-squat", "hack-invertido", "agachamento-livre",
              "agachamento-smith", "agachamento-frontal", "agachamento-goblet"]
# pés altos e leg press vertical: o quadril chega ao limite antes (é a ênfase em glúteo/posterior)
KNEE_BOTTOM = {"leg-press-pes-altos": 80, "leg-press-vertical": 80}
HINGE = ["stiff", "stiff-halter", "stiff-smith", "stiff-kettlebell", "terra-romeno", "terra-romeno-halter", "bom-dia"]
BAR_OVER_FOOT = ["stiff", "stiff-halter", "stiff-smith", "stiff-kettlebell", "terra-romeno", "terra-romeno-halter",
                 "remada-curvada", "remada-curvada-supinada", "levantamento-terra"]
PUSH_PULL = ["supino-maquina", "supino-articulado", "supino-sentado-maquina", "supino-inclinado-maquina",
             "supino-inclinado-articulado", "supino-declinado-articulado", "remada-articulada", "remada-maquina",
             "remada-maquina-unilateral", "supino-reto-barra", "rosca-direta", "puxada-pegada-aberta", "remada-baixa"]
# tornozelo fora do limite de propósito (ajoelhado, deitado de bruços com o pé solto, pés em ponta no ar…)
ANKLE_OK = {"_corpo", "panturrilha-pe", "panturrilha-leg", "panturrilha-hack", "panturrilha-smith", "panturrilha-degrau",
            "panturrilha-halter", "panturrilha-burrinho", "panturrilha-sentado", "corrida", "hiit-esteira", "sled-push",
            "natacao", "agachamento-salto", "burpee", "pular-corda", "polichinelo", "box-jump"}
# ajoelhado, deitado de bruços ou pés presos com o peito do pé no chão/rolo: a medida não vale
KNEELING = {"abdominal-polia", "roda-abdominal", "flexao-nordica", "frog-pump", "mesa-flexora", "mesa-flexora-unilateral"}
# dorsiflexão maior de propósito: sissy (joelho bem à frente), passada funda, inclinados no TRX, trap bar
DORSI = {"agachamento-sissy": 45, "passada-andando": 40, "remada-trx": 42, "triceps-trx": 46, "rosca-spider": 42,
         "levantamento-terra-trap": 42}
LEG_PRESS = ["leg-press", "leg-press-unilateral", "leg-press-horizontal", "leg-press-pes-altos", "leg-press-vertical"]
DORSI_MAX, PLANTAR_MAX = 35, 60
# variações de posição dos pés (feet.VARIANTS): pés baixos/embaixo pedem mais tornozelo (é a ênfase em quadríceps);
# pés altos param o joelho antes (o quadril chega ao limite)
VARIANT_LIMITS = {"baixos": {"dorsi": 42}, "embaixo": {"dorsi": 42}, "altos": {"knee": 65}}


def check(i, d, kneeling, variant=None):
    errs = []
    vl = VARIANT_LIMITS.get(variant, {})
    M = measures(d)
    if i not in ANKLE_OK and i not in kneeling and i not in KNEELING:
        lo, hi = min(M["ankle"]), max(M["ankle"])
        dmax = vl.get("dorsi", DORSI.get(i, DORSI_MAX))
        if lo < -dmax:
            errs.append(f"dorsiflexão {-lo:.0f}° > {dmax}°")
        if hi > PLANTAR_MAX:
            errs.append(f"flexão plantar {hi:.0f}° > {PLANTAR_MAX}°")
    if i in SQUAT_LIKE:
        if min(M["knee"]) > 25:
            errs.append(f"joelho não estica no topo ({min(M['knee']):.0f}° > 25°)")
        need = vl.get("knee", KNEE_BOTTOM.get(i, 90))
        if max(M["knee"]) < need:
            errs.append(f"joelho não chega a {need}° no fundo ({max(M['knee']):.0f}°)")
    if i in HINGE and max(M["hip"]) - min(M["hip"]) < 60:
        errs.append(f"quadril varia só {max(M['hip']) - min(M['hip']):.0f}° (< 60°)")
    if i in PUSH_PULL and max(M["elbow"]) - min(M["elbow"]) < 70:
        errs.append(f"cotovelo varia só {max(M['elbow']) - min(M['elbow']):.0f}° (< 70°)")
    if i in BAR_OVER_FOOT:
        worst = 0.0
        low = min(frames(d), key=lambda P: (P["haR"][1] + P["haL"][1]))
        hx = (low["haR"][0] + low["haL"][0]) / 2
        ax = (low["anR"][0] + low["anL"][0]) / 2
        worst = hx - ax
        if abs(worst) > 10:
            errs.append(f"barra a {worst:.0f} cm do tornozelo no ponto mais baixo (> 10)")
    for P in frames(d):
        bad = [f"{k}{s} {P[k + s][1]:.1f}" for k in ("he", "ba", "to") for s in "RL" if P[k + s][1] < -1.5]
        if bad:
            errs.append("pé entra no chão: " + ", ".join(bad))
            break
    if i in LEG_PRESS:
        for p in d["props"]:
            if p.get("k") == "slab" and p.get("a") == "pf1":
                f0 = next(frames(d))
                a, b = f0["pf1"], f0["pf2"]
                h = math.dist(a, b)
                if h < 60 or p.get("w", 0) < 60:
                    errs.append(f"plataforma pequena ({h:.0f} × {p.get('w')} cm, mínimo 60)")
    return errs


def fingerprint(d):
    # mesmos quadros E mesmo aparelho (barra × Smith com o mesmo movimento não é repetição)
    return hashlib.md5(json.dumps([d["frames"], d["props"], d.get("fixed")]).encode()).hexdigest()


def run(motions, kneeling=(), strict=True, quiet=False):
    """motions: {id: json}. Devolve a lista de erros (strings)."""
    errors = []
    seen = {}
    for i, d in sorted(motions.items()):
        for e in check(i, d, set(kneeling)):
            errors.append(f"{i}: {e}")
        if not i.startswith("_"):
            seen.setdefault(fingerprint(d), []).append(i)
        for v in d.get("variants") or []:
            if "frames" not in v:
                continue
            vd = dict(d, **{f: v[f] for f in ("frames", "names", "fixed", "props") if f in v})
            for e in check(i, vd, set(kneeling), v["key"]):
                errors.append(f"{i} [{v['key']}]: {e}")
    dups = [ids for ids in seen.values() if len(ids) > 1]
    if not quiet:
        for ids in dups:
            print("aviso: animações iguais:", ", ".join(ids))
    return errors


def table(ids):
    for i in ids:
        d = json.load(open(os.path.join(MDIR, f"motion-{i}.json")))
        M = measures(d)
        print(f"{i:32s}" + "  ".join(f"{k} {min(v):5.0f}..{max(v):4.0f}" for k, v in M.items()))


if __name__ == "__main__":
    args = sys.argv[1:]
    if args and args[0] == "--table":
        table(args[1:])
        sys.exit(0)
    files = sorted(glob.glob(os.path.join(MDIR, "motion-*.json")))
    motions = {os.path.basename(f)[7:-5]: json.load(open(f)) for f in files}
    if args:
        motions = {k: v for k, v in motions.items() if k in args}
    errs = run(motions)
    for e in errs:
        print("ERRO", e)
    print(f"{len(errs)} erros em {len(motions)} animações")
    sys.exit(1 if errs else 0)
