"""Motor das animações próprias dos exercícios (HeavyFactor), em 3D.

Cada exercício é descrito por poses-chave do corpo (quadril, inclinação do tronco, alvo de mãos/pés ou
ângulos das articulações) e pelos aparelhos. O motor interpola as poses no tempo (com a cadência do guia:
descer em 2 s, subir em 1 s), resolve a cinemática em 3D (IK de 2 ossos com direção do cotovelo/joelho) e
"assa" as posições a 10 quadros/s. Os desenhistas (app e prévia) projetam para qualquer ângulo de câmera,
então a mesma animação serve de lado, de frente, de costas ou na diagonal.

Unidades: centímetros. X para a frente da pessoa, Y para cima, Z para a direita dela. Chão em Y = 0.
"""
from __future__ import annotations
import math

FPS = 10

L = {
    "torso": 50.0,   # quadril → linha dos ombros
    "neck": 7.0,
    "head": 10.5,
    "uarm": 29.0,
    "farm": 30.0,    # cotovelo → centro da mão
    "thigh": 44.0,
    "shin": 42.0,
    "sole": 7.5,
    "heel": 5.0,
    "toe": 17.0,
    "shw": 18.5,     # meia largura dos ombros
    "hipw": 9.5,     # meia largura do quadril
}

STAND_ANKLE_Y = L["sole"] + 0.5
STAND_HIP_Y = STAND_ANKLE_Y + L["thigh"] + L["shin"] - 0.6

# ---------- vetores 3D ----------

def v3(p):
    return p if len(p) == 3 else (p[0], p[1], 0.0)

def add(a, b, k=1.0):
    a, b = v3(a), v3(b)
    return (a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k)

def sub(a, b):
    a, b = v3(a), v3(b)
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])

def mul(a, k):
    return (a[0] * k, a[1] * k, a[2] * k)

def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]

def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])

def norm(a):
    l = math.sqrt(dot(a, a))
    return (a[0] / l, a[1] / l, a[2] / l) if l > 1e-9 else (0.0, 0.0, 0.0)

def length(a):
    return math.sqrt(dot(a, a))

def mid(a, b, t=0.5):
    a, b = v3(a), v3(b)
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)

def dist(a, b):
    return length(sub(a, b))

def rot(v, axis, deg):
    """Gira v em torno do eixo unitário (Rodrigues)."""
    r = math.radians(deg)
    c, s = math.cos(r), math.sin(r)
    k = axis
    kv = cross(k, v)
    kd = dot(k, v)
    return (v[0] * c + kv[0] * s + k[0] * kd * (1 - c),
            v[1] * c + kv[1] * s + k[1] * kd * (1 - c),
            v[2] * c + kv[2] * s + k[2] * kd * (1 - c))

def perp(v, d):
    """Parte de v perpendicular a d (unitário), normalizada."""
    p = sub(v, mul(d, dot(v, d)))
    if length(p) < 1e-6:
        p = cross(d, (0.0, 0.0, 1.0)) if abs(d[2]) < 0.9 else cross(d, (1.0, 0.0, 0.0))
    return norm(p)

def dir2(a):
    """Direção no plano de perfil (graus; 0 = frente, 90 = para cima)."""
    r = math.radians(a)
    return (math.cos(r), math.sin(r), 0.0)


# ---------- interpolação ----------

def ease(t, kind="io"):
    if kind == "lin":
        return t
    if kind == "in":
        return t * t
    if kind == "out":
        return 1 - (1 - t) ** 2
    return t * t * (3 - 2 * t)

def lerp(a, b, t):
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return a + (b - a) * t
    if isinstance(a, tuple) and isinstance(b, tuple):
        if len(a) != len(b):
            a, b = v3(a), v3(b)
        return tuple(lerp(x, y, t) for x, y in zip(a, b))
    if isinstance(a, dict) and isinstance(b, dict):
        out = {}
        for k in set(a) | set(b):
            x, y = a.get(k), b.get(k)
            if x is None:
                x = 0.0 if isinstance(y, (int, float)) else y
            if y is None:
                y = 0.0 if isinstance(x, (int, float)) else x
            out[k] = lerp(x, y, t)
        return out
    return a if t < 0.5 else b

def merge(base, **over):
    out = dict(base)
    for k, val in over.items():
        if isinstance(val, dict) and isinstance(out.get(k), dict):
            d = dict(out[k]); d.update(val); out[k] = d
        else:
            out[k] = val
    return out


# ---------- corpo ----------

def torso_frame(pose):
    """(T ao longo do tronco para cima, A para a frente do peito, R para a direita da pessoa)."""
    lean = math.radians(pose.get("lean", 0))
    T = (math.sin(lean), math.cos(lean), 0.0)
    A = (math.cos(lean), -math.sin(lean), 0.0)
    R = (0.0, 0.0, 1.0)
    roll = pose.get("roll", 0)       # inclinar de lado: positivo tomba para a esquerda
    if roll:
        T = rot(T, A, -roll); R = rot(R, A, -roll)
    yaw = pose.get("yaw", 0)         # girar o corpo todo (positivo = vira para a esquerda)
    if yaw:
        T = rot(T, (0, 1, 0), yaw); A = rot(A, (0, 1, 0), yaw); R = rot(R, (0, 1, 0), yaw)
    return T, A, R

def ik(root, target, a, b, pole):
    d = sub(target, root)
    l = max(abs(a - b) + 1e-3, min(a + b - 1e-3, length(d)))
    dn = norm(d)
    c = (a * a + l * l - b * b) / (2 * a * l)
    ang = math.acos(max(-1.0, min(1.0, c)))
    p = perp(pole, dn)
    m = add(root, add(mul(dn, math.cos(ang)), mul(p, math.sin(ang))), a)
    end = add(m, norm(sub(add(root, dn, l), m)), b)
    return m, end, p

def _frame_vec(t, T, A, out):
    """(t, a, o) no referencial do tronco → vetor do mundo."""
    return norm(add(add(mul(T, t[0]), mul(A, t[1])), mul(out, t[2])))

def _angles(T, A, out, flex, abd):
    """Direção do segmento e sua 'frente' a partir de flexão (para a frente) e abdução (para fora)."""
    f, b = math.radians(flex), math.radians(abd)
    down = mul(T, -1)
    u = norm(add(add(mul(down, math.cos(b) * math.cos(f)), mul(A, math.sin(f) * math.cos(b))), mul(out, math.sin(b))))
    a_flexed = add(mul(A, math.cos(f)), mul(T, math.sin(f)))
    w = perp(a_flexed, u)
    return u, w

def arm(sh, T, A, R, side, spec):
    out = mul(R, side)
    if "hand" in spec:
        h = spec["hand"]
        tgt = (h[0], h[1], h[2]) if len(h) == 3 else (h[0], h[1], side * spec.get("w", L["shw"] + 2))
        pole = _frame_vec(spec.get("pole", (-0.2, -1.0, 0.5)), T, A, out)
        el, hand, p = ik(sh, tgt, L["uarm"], L["farm"], pole)
        u = norm(sub(el, sh)); f = norm(sub(hand, el))
        wa = mul(p, -1)
        e = math.acos(max(-1.0, min(1.0, dot(u, f))))
        wf = norm(add(mul(wa, math.cos(e)), mul(u, -math.sin(e))))
        return el, hand, wa, wf
    u, w = _angles(T, A, out, spec.get("sh", 0), spec.get("abd", 0))
    r = spec.get("rot", 0)
    if r:
        w = norm(rot(w, u, side * r))
    e = math.radians(spec.get("el", 0))
    f = norm(add(mul(u, math.cos(e)), mul(w, math.sin(e))))
    wf = norm(add(mul(w, math.cos(e)), mul(u, -math.sin(e))))
    el = add(sh, u, L["uarm"])
    return el, add(el, f, L["farm"]), w, wf

def _foot_from(an, fwd, shin):
    down = perp(shin, fwd)
    heel = add(add(an, down, L["sole"]), fwd, -L["heel"])
    toe = add(add(an, down, L["sole"] * 0.55), fwd, L["toe"])
    return heel, toe

def leg(hp, T, A, R, side, spec):
    out = mul(R, side)
    spec = dict(spec)
    if "toe" in spec:
        fa = spec["foot"]
        t = spec["toe"]
        t = (t[0], t[1], t[2]) if len(t) == 3 else (t[0], t[1], side * spec.get("w", L["hipw"]))
        # "toe" é o ponto de apoio da bola do pé (metatarso); os dedos deitam na superfície
        spec["ankle"] = add(add(t, dir2(fa - 90), -L["sole"] * 0.694), dir2(fa), -9.96)
    if "ankle" in spec:
        a = spec["ankle"]
        tgt = (a[0], a[1], a[2]) if len(a) == 3 else (a[0], a[1], side * spec.get("w", L["hipw"]))
        if "wpole" in spec:   # direção do joelho no mundo (x frente, y cima, z para fora do lado)
            w_ = spec["wpole"]
            pole = norm((w_[0], w_[1], w_[2] * side))
        elif "pole" in spec:
            pole = _frame_vec(spec["pole"], T, A, out)
        else:
            # padrão: joelho para a frente do peito; com o tronco muito inclinado (peito para baixo),
            # para a frente no chão, senão o joelho dobraria para baixo/trás
            fwd = A if A[1] > -0.5 else norm((T[0], 0.0, T[2]))
            pole = norm(add(fwd, out, 0.15))
        kn, an, p = ik(hp, tgt, L["thigh"], L["shin"], pole)
        u = norm(sub(kn, hp)); s = norm(sub(an, kn))
        wt = p
        k = math.acos(max(-1.0, min(1.0, dot(u, s))))
        ws = norm(add(mul(wt, math.cos(k)), mul(u, math.sin(k))))
        fwd = norm(rot(dir2(spec.get("foot", 0)), (0, 1, 0), -side * spec.get("toeout", 8)))
        heel, toe = _foot_from(an, fwd, s)
        return kn, an, heel, toe, wt, ws
    u, w = _angles(T, A, out, spec.get("hip", 0), spec.get("abd", 0))
    r = spec.get("rot", 0)
    if r:
        w = norm(rot(w, u, side * r))
    k = math.radians(spec.get("knee", 0))
    s = norm(add(mul(u, math.cos(k)), mul(w, -math.sin(k))))
    ws = norm(add(mul(w, math.cos(k)), mul(u, math.sin(k))))
    kn = add(hp, u, L["thigh"])
    an = add(kn, s, L["shin"])
    pf = math.radians(spec.get("pf", 0))
    fwd = norm(add(mul(ws, math.cos(pf)), mul(s, math.sin(pf))))
    to = spec.get("toeout", 8)
    if to:
        fwd = norm(rot(fwd, s, side * to))
    heel, toe = _foot_from(an, fwd, s)
    return kn, an, heel, toe, w, ws

def solve(pose):
    """Pose → pontos 3D nomeados (inclui marcadores da 'frente' de cada segmento: aT, aS, au*, af*, at*, as*)."""
    T, A, R = torso_frame(pose)
    hip = add(pose["shAt"], T, -L["torso"]) if "shAt" in pose else v3(pose["hip"])
    P = {"hip": hip, "_k": (float(pose.get("k", 0)), 0.0, 0.0)}  # "k": valor livre para aparelhos (ex.: punho)
    # coluna em dois segmentos: lombar (quadril → "lo") e torácica ("lo" → ombros). "spine" (graus) enrola a
    # parte de cima para a frente (abdominal), com a pelve parada; negativo estende.
    sp = pose.get("spine", 0)
    lo = add(hip, T, L["torso"] * 0.5)
    if sp:
        T2, A2 = norm(rot(T, R, -sp)), norm(rot(A, R, -sp))
        if dot(T2, A) < 0 < sp:   # sentido do giro: flexão leva o peito para a frente
            T2, A2 = norm(rot(T, R, sp)), norm(rot(A, R, sp))
    else:
        T2, A2 = T, A
    if "shAt" in pose and sp:
        lo = add(pose["shAt"], T2, -L["torso"] * 0.5)
        hip = add(lo, T, -L["torso"] * 0.5)
        P["hip"] = hip
    sh = add(lo, T2, L["torso"] * 0.5 + pose.get("shrug", 0))
    P["lo"] = lo
    Tp, Ap = T, A   # pelve: pernas e marcador do quadril
    T, A = T2, A2   # ombros, cabeça e braços seguem a parte de cima da coluna
    tw = pose.get("twist", 0)  # gira os ombros em torno do tronco (positivo = ombro direito vai para a frente)
    Rs = rot(R, T, tw) if tw else R
    As = rot(A, T, tw) if tw else A
    P["sh"] = sh
    P["aT"] = add(hip, Ap, 10)
    P["aS"] = add(sh, As, 10)
    hd = rot(T, Rs, -pose.get("head", 0))
    P["neck"] = add(sh, hd, L["neck"])
    P["head"] = add(P["neck"], hd, L["head"] * 0.9)
    for side, s in (("R", 1), ("L", -1)):
        shs = add(sh, Rs, s * L["shw"])
        hps = add(hip, R, s * L["hipw"])
        P["sh" + side], P["hp" + side] = shs, hps
        el, ha, wa, wf = arm(shs, T, As, Rs, s, pose["arm" + side])
        P["el" + side], P["ha" + side] = el, ha
        # polegar: mostra a pegada. "pro" (graus): 0 = supinada (polegar para fora), 90 = neutra, 180 = pronada.
        # Referência que não depende do plano do cotovelo: o lado de fora do corpo, girado em volta do antebraço.
        fa_ = norm(sub(ha, el))
        out_ = perp(mul(Rs, s), fa_)
        fwd_ = norm(cross(out_, fa_)) if s > 0 else norm(cross(fa_, out_))
        pro = math.radians(pose["arm" + side].get("pro", 90))
        th = norm(add(mul(out_, math.cos(pro)), mul(fwd_, math.sin(pro))))
        P["th" + side] = add(ha, th, 5.5)
        P["au" + side] = add(shs, wa, 10)
        P["af" + side] = add(el, wf, 10)
        kn, an, he, to, wt, ws = leg(hps, Tp, Ap, R, s, pose["leg" + side])
        # metatarso (bola do pé): com o calcanhar no ar e a bola no chão, os dedos ficam apoiados no chão
        ba = mid(he, to, 0.68)
        if (ba[1] < 4.5 or "toe" in pose["leg" + side]) and to[1] < ba[1] - 0.5:
            hz = norm((to[0] - he[0], 0.0, to[2] - he[2]))
            to = add(ba, hz, dist(ba, to))
        P["kn" + side], P["an" + side], P["he" + side], P["to" + side] = kn, an, he, to
        P["ba" + side] = ba
        P["at" + side] = add(hps, wt, 10)
        P["as" + side] = add(kn, ws, 10)
    return P


# ---------- mistura de modos ----------

def _mode(spec):
    if "toe" in spec:
        return "toe"
    if "hand" in spec or "ankle" in spec:
        return "ik"
    return "ang"

def to_ik(pose, key, P=None):
    """Troca a perna/braço de ângulos (ou ponta do pé) por alvo + polo equivalentes, para interpolar sem saltos."""
    P = P or solve(pose)
    s = key[-1]
    side = 1 if s == "R" else -1
    T, A, R = torso_frame(pose)
    spec = dict(pose[key])
    if key.startswith("arm"):
        tw = pose.get("twist", 0)
        Rs = rot(R, T, tw) if tw else R
        As = rot(A, T, tw) if tw else A
        root, mid_, end = P["sh" + s], P["el" + s], P["ha" + s]
        frame = (T, As, mul(Rs, side))
        tgt_key = "hand"
    else:
        root, mid_, end = P["hp" + s], P["kn" + s], P["an" + s]
        frame = (T, A, mul(R, side))
        tgt_key = "ankle"
        f = sub(P["to" + s], P["he" + s])
        spec["foot"] = math.degrees(math.atan2(f[1], f[0] if abs(f[0]) > 1e-6 else 1e-6))
        spec["toeout"] = 0
    w = perp(sub(mid_, root), norm(sub(end, root)))
    spec = {k: v for k, v in spec.items() if k in ("foot", "toeout")}
    spec.pop("wpole", None)
    spec[tgt_key] = tuple(end)
    spec["pole"] = tuple(dot(w, e) for e in frame)
    return dict(pose, **{key: spec})

def match_modes(a, b):
    """Duas poses-chave seguidas com o mesmo membro em modos diferentes: converte para alvo (IK)."""
    for key in ("armR", "armL", "legR", "legL"):
        ma, mb = _mode(a[key]), _mode(b[key])
        if ma != mb:
            if ma != "ik":
                a = to_ik(a, key)
            if mb != "ik":
                b = to_ik(b, key)
    return a, b


# ---------- exercícios ----------

class Motion:
    def __init__(self, cam=0):
        self.fps = FPS   # quadros por segundo da animação assada (ciclos rápidos usam mais)
        self.cam = cam   # ângulo inicial da câmera (0 = de lado, 90 = de frente, −90 = de costas, 35 = diagonal)
        self.extras = {}
        self.fixed = {}
        self.props = []

    def timeline(self, start, *phases):
        self.start = start
        self.phases = phases
        return self

    def extra(self, name, fn):
        self.extras[name] = fn
        return name

    def fix(self, name, p):
        self.fixed[name] = tuple(round(c, 1) for c in v3(p))
        return name

    def prop(self, kind, z=None, **kw):
        d = {"k": kind}
        if z:
            d["z"] = z
        d.update(kw)
        self.props.append(d)
        return self

    def bake(self):
        poses = [self.start] + [p for p, _, _ in self.phases]
        durs = [d for _, d, _ in self.phases]
        eases = [e for _, _, e in self.phases]
        fps = self.fps
        n = max(2, round(sum(durs) * fps))
        pairs = [match_modes(poses[k], poses[k + 1]) for k in range(len(durs))]
        frames, names = [], None
        for i in range(n):
            t = i / fps
            acc = 0.0
            for k, d in enumerate(durs):
                if t < acc + d or k == len(durs) - 1:
                    local = 0 if d == 0 else min(1.0, (t - acc) / d)
                    pa, pb = pairs[k]
                    pose = lerp(pa, pb, ease(local, eases[k]))
                    break
                acc += d
            P = solve(pose)
            env = dict(self.fixed)
            env.update(P)
            for name, fn in self.extras.items():
                P[name] = env[name] = v3(fn(env))
            if names is None:
                names = [k for k in P if not k.startswith("_")]
            frames.append([round(c, 1) for nm in names for c in P[nm]])
        return {"cam": self.cam, "dur": round(n / fps, 3), "names": names, "frames": frames,
                "fixed": {k: list(v) for k, v in self.fixed.items()}, "props": self.props}


def hold(p, d=0.4):
    return (p, d, "lin")
