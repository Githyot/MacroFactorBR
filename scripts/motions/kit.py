"""Peças comuns: poses de base, aparelhos e cadências."""
from engine import (Motion, L, STAND_ANKLE_Y, STAND_HIP_Y, add, sub, mul, dot, cross, norm, perp, mid, v3,
                    dir2, merge, torso_frame, hold, solve, length)
import math

M = {}  # id → Motion
V = {}  # id → função(m, **opções): refaz a animação com outra posição dos pés (variações de feet.VARIANTS)


def ex(i, cam=0):
    def deco(fn):
        m = Motion(cam)
        fn(m)
        assert i not in M, i
        M[i] = m
        return fn
    return deco


def exv(i, cam=0):
    """Como ex(), mas guarda a função para gerar as variações de posição dos pés (feet.VARIANTS)."""
    def deco(fn):
        ex(i, cam)(fn)
        V[i] = fn
        return fn
    return deco


def same(*ids, cam=None):
    """Registra o mesmo movimento para outros ids (variações que só mudam detalhes invisíveis)."""
    def deco(fn):
        for i in ids:
            ex(i, cam if cam is not None else 0)(fn)
        return fn
    return deco


def lift(m, start, end, up=1.0, down=2.0, top=0.4, bottom=0.3, concentric_first=True):
    """Cadência do guia: concêntrica ~1 s, excêntrica 2 s."""
    if concentric_first:
        m.timeline(start, (end, up, "io"), hold(end, top), (start, down, "io"), hold(start, bottom))
    else:
        m.timeline(start, (end, down, "io"), hold(end, bottom), (start, up, "io"), hold(start, top))
    return m


def sh_of(p):
    T, A, R = torso_frame(p)
    hip = add(p["shAt"], T, -L["torso"]) if "shAt" in p else v3(p["hip"])
    return add(hip, T, L["torso"]), T, A, R


def legs(spec_r, spec_l=None):
    return {"legR": spec_r, "legL": spec_l if spec_l is not None else spec_r}


def arms(spec_r, spec_l=None):
    return {"armR": spec_r, "armL": spec_l if spec_l is not None else spec_r}


def standing(**kw):
    p = {"hip": (-2, STAND_HIP_Y + 0.5), "lean": 0, "head": 0,   # joelho em ~5° (antes ficava dobrado ~18°)
         **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 11}),
         **arms({"sh": 4, "abd": 8, "el": 10})}
    return merge(p, **kw)


def anterior(P):
    return norm(sub(P["aT"], P["hip"]))


# ---------- aparelhos ----------

def tube(m, pts, r=2.0, c="frame", z=None, name=None):
    names = []
    for k, p in enumerate(pts):
        if isinstance(p, str):
            names.append(p)
        else:
            names.append(m.fix(f"{name or 'f'}{len(m.fixed)}_{k}", p))
    m.prop("tube", z=z, p=names, r=r, c=c)
    return names


def slab(m, a, b, t=7.0, w=30.0, c="pad", z=None):
    """Placa (banco, encosto, assento, plataforma): eixo a→b no plano de perfil, espessura t, largura w."""
    na = a if isinstance(a, str) else m.fix(f"s{len(m.fixed)}", a)
    nb = b if isinstance(b, str) else m.fix(f"s{len(m.fixed)}", b)
    m.prop("slab", z=z, a=na, b=nb, t=t, w=w, c=c)


def bench(m, x0, x1, top, w=28, legs_at=None, z="back"):
    slab(m, (x0, top - 3.5, 0), (x1, top - 3.5, 0), t=7, w=w, z=z)
    for x in (legs_at or (x0 + 12, x1 - 12)):
        tube(m, [(x, top - 7, 0), (x, 1.5, 0)], r=2.2, z=z)
        tube(m, [(x, 1.5, -12), (x, 1.5, 12)], r=2.0, z=z)


def barbell(m, center=None, axis=None, plate=22.0, half=48.0, end=70.0, ghost=True):
    """Barra com anilhas. Padrão: centro entre as mãos, eixo de uma mão à outra."""
    def c(P):
        return center(P) if center else mid(P["haL"], P["haR"])
    def ax(P):
        return norm(axis(P)) if axis else norm(sub(P["haR"], P["haL"]))
    m.extra("bpR", lambda P: add(c(P), ax(P), half))
    m.extra("bpL", lambda P: add(c(P), ax(P), -half))
    m.extra("beR", lambda P: add(c(P), ax(P), end))
    m.extra("beL", lambda P: add(c(P), ax(P), -end))
    m.prop("tube", p=["beL", "beR"], r=1.4, c="steel")
    if plate:
        m.prop("disc", at="bpR", n=["bpL", "bpR"], r=plate, hub=3.0, c="plate", ghost=ghost)
        m.prop("disc", at="bpL", n=["bpL", "bpR"], r=plate, hub=3.0, c="plate", ghost=ghost)


def _steady(fn):
    """Eixo de barra/halter sem sentido próprio: mantém o mesmo sentido do quadro anterior. Sem isso o eixo
    trocava de ponta (vira 180° de um quadro para o outro) e, no app, a interpolação fazia o halter girar."""
    memo = {"P": None, "v": None, "last": None}
    def g(P):
        if memo["P"] is P:
            return memo["v"]
        v = norm(fn(P))
        if memo["last"] is not None and dot(v, memo["last"]) < 0:
            v = mul(v, -1)
        memo.update(P=P, v=v, last=v)
        return v
    return g


def dumbbell(m, side="R", grip="lat", r=6.5, half=10.0):
    """Halter na mão. grip: lat (pegada pronada/supinada, eixo para o lado) ou fwd (neutra)."""
    h, e, a = "ha" + side, "el" + side, "af" + side
    @_steady
    def axis(P):
        f = norm(sub(P[h], P[e]))
        w = perp(sub(P[a], P[e]), f)
        return w if grip == "fwd" else norm(cross(f, w))
    m.extra(f"d1{side}", lambda P: add(P[h], axis(P), half))
    m.extra(f"d2{side}", lambda P: add(P[h], axis(P), -half))
    m.prop("tube", p=[f"d1{side}", f"d2{side}"], r=1.3, c="steel")
    m.prop("disc", at=f"d1{side}", n=[f"d2{side}", f"d1{side}"], r=r, hub=1.6, c="plate")
    m.prop("disc", at=f"d2{side}", n=[f"d2{side}", f"d1{side}"], r=r, hub=1.6, c="plate")


def cable(m, anchor, to="haR", name=None):
    a = anchor if isinstance(anchor, str) else m.fix(name or f"pul{len(m.fixed)}", anchor)
    m.prop("tube", p=[a, to], r=0.5, c="cable")
    # polia: roda + eixo (a bola aparece de qualquer ângulo; a roda some de frente, quando fica de perfil)
    m.prop("disc", at=a, n=None, r=6.0, hub=2.0, c="steel")
    m.prop("ball", at=a, r=2.6, c="frame")
    return a


def v_handle(m, toward, name="vh", depth=9.0):
    """Puxador triângulo (pegada neutra fechada): as duas mãos e o vértice onde o cabo prende.
    toward: ponto (nome) para onde o vértice aponta (a polia)."""
    def apex(P):
        c = mid(P["haR"], P["haL"])
        return add(c, norm(sub(P[toward], c)), depth)
    m.extra(name, apex)
    m.prop("tube", p=["haR", name, "haL", "haR"], r=1.2, c="steel")
    return name


def ball(m, at, r=6.0, c="pad"):
    m.prop("ball", at=at, r=r, c=c)


def db_at(m, name, center, axis, r=6.5, half=10.0):
    """Halter solto: centro e eixo calculados a cada quadro."""
    axis = _steady(axis)
    m.extra(f"{name}1", lambda P: add(center(P), norm(axis(P)), half))
    m.extra(f"{name}2", lambda P: add(center(P), norm(axis(P)), -half))
    m.prop("tube", p=[f"{name}1", f"{name}2"], r=1.3, c="steel")
    m.prop("disc", at=f"{name}1", n=[f"{name}2", f"{name}1"], r=r, hub=1.6, c="plate")
    m.prop("disc", at=f"{name}2", n=[f"{name}2", f"{name}1"], r=r, hub=1.6, c="plate")


def kettlebell(m, side="R", center=None):
    """Kettlebell pendurado na mão (ou num ponto calculado)."""
    nm = f"kb{side}"
    m.extra(nm, center or (lambda P: add(P["ha" + side], (0, -9, 0))))
    m.prop("ball", at=nm, r=8.5, c="steel")


def plate_at(m, name, center, normal, r=16.0):
    m.extra(name, center)
    m.extra(name + "n", lambda P: add(center(P), norm(normal(P))))
    m.prop("disc", at=name, n=[name, name + "n"], r=r, hub=2.6, c="plate")


def band(m, a, b):
    """Elástico entre dois pontos (nomes)."""
    m.prop("tube", p=[a, b], r=0.9, c="band")


def seat(m, hip, lean, seat_len=44, back_len=60, w=36, post=True, back=True):
    """Banco com encosto (assento horizontal sob o quadril e encosto atrás do tronco)."""
    T, A, R = torso_frame({"lean": lean})
    y = hip[1] - 11
    slab(m, (hip[0] - 14, y - 4, 0), (hip[0] - 14 + seat_len, y - 4, 0), t=8, w=w, z="back")
    if back:
        b0 = add(add(hip, A, -12.5), T, -4)
        slab(m, b0, add(b0, T, back_len), t=8, w=w, z="back")
    if post:
        tube(m, [(hip[0] + 6, y - 8, 0), (hip[0] + 6, 1.5, 0)], r=2.6, z="back")
        tube(m, [(hip[0] - 14, 1.5, 0), (hip[0] + 26, 1.5, 0)], r=2.2, z="back")


def tower(m, x, h=205, z=0.0):
    """Torre de polia/estação (coluna até o chão)."""
    tube(m, [(x, 1.5, z), (x, h, z)], r=3.2, z="back")


def rails(m, x, z=62.0, h=205):
    """Trilhos do Smith."""
    for zz in (-z, z):
        tube(m, [(x, 1.5, zz), (x, h, zz)], r=2.4, z="back")
    tube(m, [(x, h, -z), (x, h, z)], r=2.4, z="back")


def lever(m, pivot, to, name, r=2.2):
    p = m.fix(name, pivot)
    m.prop("tube", p=[p, to], r=r, c="steel")
    m.prop("disc", at=p, n=None, r=3.5, c="steel")


def seated(hip=(0, 58), lean=0, ankle_x=44, w=20, **kw):
    """Pose base sentada (pés no chão à frente)."""
    return merge({"hip": hip, "lean": lean, "head": 0, **legs({"ankle": (hip[0] + ankle_x, STAND_ANKLE_Y), "foot": 0, "w": w})}, **kw)


def cycle(m, keys, period, ease_kind="lin"):
    """Ciclo contínuo (marcha, corrida, pedalada): poses-chave igualmente espaçadas, voltando à primeira."""
    d = period / len(keys)
    m.timeline(keys[0], *[(k, d, ease_kind) for k in keys[1:]], (keys[0], d, ease_kind))
    return m


def gait_loop(m, keys, period):
    """Toca as poses de gait() (a última repete a primeira) em velocidade constante, a 30 quadros/s."""
    d = period / (len(keys) - 1)
    m.fps = 30
    m.timeline(keys[0], *[(k, d, "lin") for k in keys[1:]])
    return m


# Curvas de marcha (% do ciclo → graus), a partir de dados clássicos de biomecânica.
# 0 % = contato do calcanhar do pé direito. Quadril: + flexão; joelho: + flexão; tornozelo: + flexão plantar.
GAIT = {
    "walk": {"hip": [(0, 28), (10, 24), (30, 6), (50, -10), (62, -4), (75, 18), (87, 30), (100, 28)],
             "knee": [(0, 3), (15, 16), (40, 5), (55, 22), (68, 58), (80, 45), (92, 10), (100, 3)],
             "ank": [(0, -2), (8, 6), (40, -10), (58, 14), (65, 6), (80, -4), (100, -2)],
             "arm": 18, "el": (18, 30), "lean": 2, "twist": 5, "bob": 2.0},
    "run": {"hip": [(0, 28), (18, 10), (38, -16), (48, -8), (62, 22), (78, 44), (90, 38), (100, 28)],
            "knee": [(0, 18), (14, 38), (38, 14), (52, 70), (66, 112), (80, 70), (92, 25), (100, 18)],
            "ank": [(0, -4), (14, -14), (38, 24), (55, 26), (68, 18), (84, -4), (100, -4)],
            "arm": 34, "el": (80, 95), "lean": 7, "twist": 9, "bob": 5.0},
}


def _curve(pts, x):
    x %= 100
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x0 <= x <= x1:
            t = (x - x0) / (x1 - x0)
            t = t * t * (3 - 2 * t)
            return y0 + (y1 - y0) * t
    return pts[-1][1]


def gait(base, run=False, arms_on=True, stride=1.0, n=24, lean=None, arm_fn=None):
    """Poses de um ciclo de passada no lugar (como na esteira): o pé de apoio desliza para trás e o quadril
    sobe e desce para o pé de apoio sempre tocar o chão. Devolve n poses igualmente espaçadas (+ a primeira)."""
    g = GAIT["run" if run else "walk"]
    ln = g["lean"] if lean is None else lean
    floor = base.get("floor", 0.0)
    keys = []
    for k in range(n + 1):
        pc = 100.0 * k / n
        legs_ = {}
        for side, off in (("R", 0), ("L", 50)):
            x = pc + off
            hip = _curve(g["hip"], x) * stride + ln
            legs_["leg" + side] = {"hip": hip, "abd": 2, "knee": _curve(g["knee"], x) * (stride if run else 1),
                                   "pf": _curve(g["ank"], x), "toeout": 6}
        p = merge(base, lean=ln, twist=-g["twist"] * math.cos(math.radians(pc * 3.6)), **legs_)
        p = dict(p, legR=legs_["legR"], legL=legs_["legL"])
        if arms_on:
            for side, off in (("R", 50), ("L", 0)):   # braço acompanha a perna do lado oposto
                sw = _curve(g["hip"], pc + off)
                e0, e1 = g["el"]
                p["arm" + side] = {"sh": (sw - 8) * g["arm"] / 30.0 + ln * 0.3, "abd": 9, "el": e0 + (e1 - e0) * max(0, sw) / 40.0}
        if arm_fn:
            p = arm_fn(p)
        # altura do quadril: o pé mais baixo encosta no chão (na corrida, fase de voo entre os apoios)
        p["hip"] = (base.get("hip", (-2, 0))[0], 100.0)
        P = solve(p)
        low = min(P[q + sd][1] for q in ("he", "to", "an") for sd in "RL")
        hy = 100.0 - low + 0.8 + floor
        if run:
            fl = max(0.0, math.sin(math.radians((pc % 50) / 50 * 360 - 100)))
            hy += 3.5 * fl
        p["hip"] = (p["hip"][0], hy)
        keys.append(p)
    return keys


def hinge_bottom(lean, knee, bar_x=6.0, head=-22, w=22, ft=None, sh_ahead=5.0):
    """Fundo de um hinge (stiff, terra romeno, remada curvada): quadril para trás até os ombros ficarem sobre o
    meio do pé, com o joelho dobrado no ângulo pedido; mãos (IK) penduradas embaixo dos ombros, na barra que
    desce roçando as pernas. Devolve a pose."""
    ft = ft or legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 12})
    best = None
    for ix in range(0, 61):
        hx = -5 - ix * 0.7
        for iy in range(0, 61):
            hy = 60 + iy * 0.7
            p = {"hip": (hx, hy), "lean": lean, "head": head, **ft, **arms({"sh": lean, "el": 0})}
            try:
                P = solve(p)
            except Exception:
                continue
            u = norm(sub(P["knR"], P["hpR"])); v = norm(sub(P["anR"], P["knR"]))
            k = math.degrees(math.acos(max(-1, min(1, dot(u, v)))))
            # pernas alcançam o chão?
            if abs(math.dist(P["hpR"], P["anR"]) - 0) < 1e-6:
                continue
            reach = math.dist(P["hpR"], P["anR"]) <= L["thigh"] + L["shin"] - 0.2
            if not reach:
                continue
            err = abs(k - knee) + abs(P["sh"][0] - bar_x - sh_ahead) * 0.8
            if best is None or err < best[0]:
                best = (err, hx, hy)
    _, hx, hy = best
    p = {"hip": (hx, hy), "lean": lean, "head": head, **ft}
    sh = solve(dict(p, **arms({"sh": 0})))["sh"]
    reach = (L["uarm"] + L["farm"]) * 0.99
    hand_y = sh[1] - math.sqrt(max(1.0, reach ** 2 - sh_ahead ** 2))
    return merge(p, **arms({"hand": (bar_x, hand_y), "w": w, "pole": (-1, 0, 0.3)}))


def lift_via(m, start, mid, end, up=1.0, down=2.0, top=0.4, bottom=0.3):
    """Como lift(concentric_first=False), passando por uma pose do meio (para o joelho não dobrar no caminho)."""
    m.timeline(start, (mid, down / 2, "in"), (end, down / 2, "out"), hold(end, bottom),
               (mid, up / 2, "in"), (start, up / 2, "out"), hold(start, top))
    return m


def mid_knee(a, b, knee):
    """Pose no meio de a e b com a altura do quadril ajustada para o joelho ficar no ângulo pedido."""
    from engine import lerp
    p = lerp(a, b, 0.5)
    hx, hy0 = p["hip"][0], p["hip"][1]
    best = None
    for k in range(-150, 151):
        hy = hy0 + k * 0.1
        P = solve(dict(p, hip=(hx, hy)))
        u = norm(sub(P["knR"], P["hpR"])); v = norm(sub(P["anR"], P["knR"]))
        kk = math.degrees(math.acos(max(-1, min(1, dot(u, v)))))
        if best is None or abs(kk - knee) < best[0]:
            best = (abs(kk - knee), hy)
    return dict(p, hip=(hx, best[1]))


def thumbs(m, sides="RL"):
    """Polegar desenhado (mostra a pegada: supinada, neutra ou pronada; ver "pro" no braço)."""
    for s in sides:
        m.prop("tube", p=["ha" + s, "th" + s], r=1.7, c="hand")


HEEL = 3.0   # calço/anilha sob o calcanhar (cm), variação "calcanhar elevado"


def heel_wedge(m, x=0, w=15):
    """Anilha fina sob os calcanhares (variação "calcanhar elevado")."""
    for zz in (-w, w):
        slab(m, (x - 12, HEEL / 2, zz), (x + 2, HEEL / 2, zz), t=HEEL, w=12, c="plate", z="back")
