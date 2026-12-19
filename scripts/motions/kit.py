"""Peças comuns: poses de base, aparelhos e cadências."""
from engine import (Motion, L, STAND_ANKLE_Y, STAND_HIP_Y, add, sub, mul, dot, cross, norm, perp, mid, v3,
                    dir2, merge, torso_frame, hold, solve, length)
import math

M = {}  # id → Motion


def ex(i, cam=0):
    def deco(fn):
        m = Motion(cam)
        fn(m)
        assert i not in M, i
        M[i] = m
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
    p = {"hip": (-2, STAND_HIP_Y - 0.5), "lean": 0, "head": 0,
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


def dumbbell(m, side="R", grip="lat", r=6.5, half=10.0):
    """Halter na mão. grip: lat (pegada pronada/supinada, eixo para o lado) ou fwd (neutra)."""
    h, e, a = "ha" + side, "el" + side, "af" + side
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
    m.prop("disc", at=a, n=None, r=4.0, hub=1.4, c="steel")
    return a


def ball(m, at, r=6.0, c="pad"):
    m.prop("ball", at=at, r=r, c=c)


def db_at(m, name, center, axis, r=6.5, half=10.0):
    """Halter solto: centro e eixo calculados a cada quadro."""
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


def gait(base, run=False, arms_on=True, stride=1.0):
    """Quatro poses de uma passada no lugar (como na esteira). Devolve a lista de poses."""
    A = STAND_ANKLE_Y
    if run:
        s, lift_, hy, sw = 34 * stride, 46, STAND_HIP_Y - 6, 50
    else:
        s, lift_, hy, sw = 24 * stride, 16, STAND_HIP_Y - 2.5, 22
    bx = base.get("hip", (-2, 0))[0]
    def leg_(x, y, foot, pole=(0, 1, 0.1)):
        return {"ankle": (bx + x, y), "foot": foot, "w": 10, "pole": pole}
    def arm_(f):
        return {"sh": f, "abd": 8, "el": 85 if run else 25 + max(0, f) * 0.6}
    keys = []
    for k in range(4):
        R_front = k in (0, 1)
        if k % 2 == 0:  # contato: um pé à frente (calcanhar), outro atrás (ponta)
            fr, bk = leg_(s * 0.8, A + 1, 12 if not run else 6), leg_(-s * 0.9, A + 6 + (14 if run else 0), -30 if not run else -50)
            h = hy - (1.5 if not run else 0)
            af = sw
        else:          # apoio médio: um pé embaixo, outro passando dobrado
            fr, bk = leg_(-2, A, 0), leg_(4, A + lift_, -20 if not run else -35, pole=(0, 1, 0.1))
            h = hy + (0.5 if not run else 4)
            af = 0
        if R_front:
            lr, ll = (fr, bk) if k == 0 else (fr, bk)
        else:
            lr, ll = (bk, fr)
        p = merge(base, hip=(bx, h), legR=lr, legL=ll)
        if arms_on:
            p = merge(p, armR=arm_(-af if (k == 0) else (af if k == 2 else 0)), armL=arm_(af if k == 0 else (-af if k == 2 else 0)))
        keys.append(p)
    return keys
