"""Braços: roscas, tríceps e antebraço."""
from kit import *

FT = legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13})


# ---------- roscas em pé ----------

def curl(m, equip="halter", grip="lat", mode="both", cross_=False, pro=None, zottman=False):
    base = standing(head=-6, **FT)
    pro = pro if pro is not None else (90 if grip == "fwd" else 0)
    lo = {"sh": 2, "abd": 8, "el": 8, "pro": pro}
    hi = {"sh": 12, "abd": 8, "el": 140, "pro": pro}
    thumbs(m)
    if zottman:
        # Zottman: sobe com a palma para cima, gira no alto, desce com a palma para baixo e gira embaixo
        dumbbell(m, "R", grip=grip); dumbbell(m, "L", grip=grip)
        a0, b0 = merge(base, **arms(lo)), merge(base, **arms(hi))
        b1, a1 = merge(base, **arms(dict(hi, pro=180))), merge(base, **arms(dict(lo, pro=180)))
        m.timeline(a0, (b0, 1.0, "io"), (b1, 0.5, "io"), (a1, 2.0, "io"), (a0, 0.5, "io"), hold(a0, 0.2))
        return
    if cross_:
        lo = {"sh": 4, "abd": 4, "el": 8, "pro": pro}
        hi = {"sh": 22, "abd": -12, "el": 128, "rot": -25, "pro": pro}
    if equip == "barra":
        barbell(m, plate=16)
        lo, hi = dict(lo, abd=6), dict(hi, abd=6)
    elif equip == "halter":
        dumbbell(m, "R", grip=grip); dumbbell(m, "L", grip=grip)
    elif equip == "kettlebell":
        kettlebell(m, "R"); kettlebell(m, "L")
    elif equip == "elastico":
        m.extra("cbR", lambda P: P["toR"]); m.extra("cbL", lambda P: P["toL"])
        band(m, "cbR", "haR"); band(m, "cbL", "haL")
    if mode == "alt":
        a = merge(base, **arms(lo))
        r, l = merge(a, armR=hi), merge(a, armL=hi)
        m.timeline(a, (r, 1.0, "io"), hold(r, 0.3), (a, 2.0, "io"), hold(a, 0.2),
                   (l, 1.0, "io"), hold(l, 0.3), (a, 2.0, "io"), hold(a, 0.2))
    else:
        lift(m, merge(base, **arms(lo)), merge(base, **arms(hi)))


ex("rosca-alternada", cam=35)(lambda m: curl(m, mode="alt"))
ex("rosca-simultanea", cam=35)(lambda m: curl(m))
ex("rosca-zottman", cam=35)(lambda m: curl(m, zottman=True))
ex("rosca-martelo", cam=35)(lambda m: curl(m, grip="fwd"))
ex("rosca-martelo-cruzada", cam=90)(lambda m: curl(m, grip="fwd", mode="alt", cross_=True))
ex("rosca-barra-w", cam=35)(lambda m: curl(m, "barra", pro=30))   # barra W: punho meio virado
ex("rosca-inversa", cam=35)(lambda m: curl(m, "barra", pro=180))  # pronada: palmas para baixo
ex("rosca-kettlebell", cam=35)(lambda m: curl(m, "kettlebell"))
ex("rosca-elastico", cam=35)(lambda m: curl(m, "elastico"))


@ex("rosca-21", cam=35)
def _(m):
    barbell(m, plate=16)
    base = standing(head=-6, **FT)
    a = merge(base, **arms({"sh": 2, "abd": 6, "el": 8}))
    mid_ = merge(base, **arms({"sh": 6, "abd": 6, "el": 80}))
    b = merge(base, **arms({"sh": 12, "abd": 6, "el": 140}))
    m.timeline(a, (mid_, 0.6, "io"), (a, 1.0, "io"), (mid_, 0.6, "io"), (a, 1.0, "io"),
               (mid_, 0.6, "io"), (b, 0.6, "io"), (mid_, 1.0, "io"), (b, 0.6, "io"), (mid_, 1.0, "io"),
               (b, 1.0, "io"), (a, 2.0, "io"), hold(a, 0.3))


def cable_curl(m, kind="barra"):
    base = standing(head=-6, **FT)
    tower(m, 42)
    lo, hi = {"sh": 4, "abd": 8, "el": 10}, {"sh": 14, "abd": 8, "el": 140}
    if kind == "unilateral":
        rest = {"sh": 4, "abd": 12, "el": 10}
        cable(m, (38, 10, 8), to="haR")
        lift(m, merge(base, armR=lo, armL=rest), merge(base, armR=hi, armL=rest))
        return
    m.extra("ccm", lambda P: mid(P["haR"], P["haL"]))
    cable(m, (38, 10, 0), to="ccm")
    if kind == "corda":
        lo, hi = dict(lo, abd=4), dict(hi, abd=4)
        m.extra("ccr", lambda P: add(P["ccm"], (0, -6, 0)))
        m.prop("tube", p=["haR", "ccr", "haL"], r=1.2, c="steel")
    else:
        m.prop("tube", p=["haL", "haR"], r=1.4, c="steel")
    lift(m, merge(base, **arms(lo)), merge(base, **arms(hi)))


ex("rosca-polia", cam=35)(lambda m: cable_curl(m))
ex("rosca-martelo-corda", cam=35)(lambda m: cable_curl(m, "corda"))
ex("rosca-polia-unilateral", cam=35)(lambda m: cable_curl(m, "unilateral"))


@ex("rosca-polia-alta", cam=90)
def _(m):
    base = standing(**legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 16}))
    sh, *_ = sh_of(base)
    for s, zz in (("R", 1), ("L", -1)):
        tower(m, 0, z=zz * 120)
        cable(m, (0, sh[1] + 4, zz * 116), to="ha" + s, name=f"pa{s}")
    a = merge(base, **arms({"sh": 0, "abd": 88, "el": 12, "rot": 90}))
    b = merge(base, **arms({"sh": 0, "abd": 88, "el": 128, "rot": 90}))
    lift(m, a, b)


@ex("rosca-bayesian", cam=35)
def _(m):
    base = standing(head=-4, **legs({"ankle": (8, STAND_ANKLE_Y), "foot": 0, "w": 12}, {"ankle": (-22, STAND_ANKLE_Y), "foot": 0, "w": 12}))
    tower(m, -70)
    cable(m, (-66, 12, 8), to="haR")
    rest = {"sh": 4, "abd": 12, "el": 10}
    a = merge(base, armR={"sh": -32, "abd": 8, "el": 8}, armL=rest)
    b = merge(base, armR={"sh": -26, "abd": 8, "el": 130}, armL=rest)
    lift(m, a, b)


# ---------- roscas com apoio ----------

def preacher(m, equip="barra", one=False, machine=False, triceps=False):
    """Banco Scott: braço apoiado no encosto inclinado à frente do peito."""
    hip, lean = (0, 60), 12
    base = seated(hip=hip, lean=lean, ankle_x=26, head=-8)
    slab(m, (-14, 49, 0), (22, 49, 0), t=8, w=36, z="back")
    tube(m, [(4, 45, 0), (4, 1.5, 0)], z="back")
    shp = 42
    lo = {"sh": shp, "abd": 6, "el": 22}
    hi = {"sh": shp, "abd": 6, "el": 130}
    if triceps:
        lo, hi = dict(lo, el=120), dict(hi, el=14)
    P0 = solve(merge(base, **arms(lo)))
    sh, el = P0["shR"], P0["elR"]
    u = norm(sub(el, sh))
    dn = norm(cross(u, (0, 0, 1)))  # perpendicular ao braço, para baixo/frente
    if dot(dn, (0, 1, 0)) > 0:
        dn = mul(dn, -1)
    a0 = add(add((sh[0], sh[1], 0), u, 8), dn, 5.5)
    a1 = add(add((el[0], el[1], 0), u, 2), dn, 5.5)
    slab(m, a0, a1, t=7, w=46, z="back")
    tube(m, [add(a0, dn, 6), (a0[0] + 4, 1.5, 0)], z="back")
    rest = {"sh": 30, "abd": 10, "el": 40}
    if one:
        a, b = merge(base, armR=lo, armL=rest), merge(base, armR=hi, armL=rest)
        dumbbell(m, "R")
    else:
        a, b = merge(base, **arms(lo)), merge(base, **arms(hi))
        if machine:
            for s, zz in (("R", 1), ("L", -1)):
                lever(m, add(el, (0, 0, zz * 30)), "ha" + s, f"pv{s}")
            m.prop("tube", p=["haL", "haR"], r=1.4, c="steel")
        else:
            barbell(m, plate=16)
    if triceps:
        lift(m, a, b)
    else:
        lift(m, a, b)


ex("rosca-scott", cam=35)(lambda m: preacher(m))
ex("rosca-scott-barra-w", cam=35)(lambda m: preacher(m))
ex("rosca-scott-halter", cam=35)(lambda m: preacher(m, one=True))
ex("rosca-scott-maquina", cam=35)(lambda m: preacher(m, machine=True))
ex("rosca-maquina", cam=35)(lambda m: preacher(m, machine=True))
ex("triceps-maquina", cam=35)(lambda m: preacher(m, machine=True, triceps=True))


@ex("rosca-concentrada", cam=55)
def _(m):
    bench(m, -40, 30, 44, w=30)
    lean = 38
    base = {"hip": (-6, 56), "lean": lean, "head": -14,
            "legR": {"ankle": (36, STAND_ANKLE_Y), "foot": 0, "w": 30, "toeout": 20},
            "legL": {"ankle": (36, STAND_ANKLE_Y), "foot": 0, "w": 30, "toeout": 20}}
    P0 = solve(merge(base, **arms({"sh": 0})))
    rest = {"hand": add(P0["knL"], (2, 6, 0)), "pole": (-0.2, -1, 0.5)}
    a = merge(base, armR={"sh": lean - 4, "abd": 8, "el": 10}, armL=rest)
    b = merge(base, armR={"sh": lean, "abd": 6, "el": 135}, armL=rest)
    dumbbell(m, "R")
    lift(m, a, b, top=0.6)


def incline_back(m, ang):
    """Sentado num banco inclinado de costas (ang = graus acima da horizontal)."""
    lean = -(90 - ang)
    hip = (14, 54)
    T, A, R = torso_frame({"lean": lean})
    back0 = add(hip, A, -12.5)
    slab(m, add(back0, T, -6), add(back0, T, 70), t=8, w=30, z="back")
    slab(m, (-6, 42, 0), (34, 42, 0), t=8, w=30, z="back")
    tube(m, [(10, 38, 0), (10, 1.5, 0)], z="back")
    tube(m, [add(back0, T, 40), (-30, 1.5, 0)], z="back")
    return {"hip": hip, "lean": lean, "head": -10, **legs({"ankle": (58, STAND_ANKLE_Y), "foot": 0, "w": 24})}


@ex("rosca-inclinada", cam=35)
def _(m):
    base = incline_back(m, 52)
    ln = base["lean"]
    a = merge(base, **arms({"sh": ln + 10, "abd": 10, "el": 8}))
    b = merge(base, **arms({"sh": ln + 18, "abd": 10, "el": 138}))
    dumbbell(m, "R"); dumbbell(m, "L")
    lift(m, a, b)


@ex("rosca-spider", cam=35)
def _(m):
    lean = 48
    hip = (-10, 84)
    T, A, R = torso_frame({"lean": lean})
    pad0 = add(hip, A, 13)
    slab(m, add(pad0, T, -4), add(pad0, T, 46), t=8, w=30, z="back")
    tube(m, [add(pad0, T, 10), (30, 1.5, 0)], z="back")
    base = {"hip": hip, "lean": lean, "head": 10, **legs({"ankle": (-34, STAND_ANKLE_Y), "foot": 0, "w": 14})}
    a = merge(base, **arms({"sh": lean, "abd": 8, "el": 6}))
    b = merge(base, **arms({"sh": lean + 6, "abd": 8, "el": 135}))
    dumbbell(m, "R"); dumbbell(m, "L")
    lift(m, a, b, top=0.5)


# ---------- tríceps ----------

def pushdown(m, kind="barra", pro=180):
    tube(m, [(42, 1.5, 0), (42, 205, 0)], r=3, z="back")
    base = standing(lean=14, hip=(-6, STAND_HIP_Y - 1.5), head=-6, **FT)
    if kind == "unilateral":
        rest = {"sh": 4, "abd": 14, "el": 10}
        a = merge(base, armR={"sh": 18, "abd": 4, "el": 112}, armL=rest)
        b = merge(base, armR={"sh": 14, "abd": 8, "el": 4}, armL=rest)
        cable(m, (36, 198, 6), to="haR")
        lift(m, a, b, top=0.5)
        return
    abd = -4 if kind == "v" else 2   # barra V: mãos mais juntas
    top = merge(base, **arms({"sh": 18, "abd": abd, "el": 112, "pro": pro}))
    bot = merge(base, **arms({"sh": 14, "abd": abd + 2, "el": 4, "pro": pro}))
    thumbs(m)
    m.extra("pdc", lambda P: mid(P["haR"], P["haL"]))
    if kind == "elastico":
        m.fix("pdA", (36, 198, 0))
        band(m, "pdA", "haR"); band(m, "pdA", "haL")
    elif kind == "v":
        top_p = m.fix("pdA", (36, 198, 0))
        cable(m, top_p, to=v_handle(m, top_p, name="pdv", depth=7))
    else:
        cable(m, (36, 198, 0), to="pdc")
        m.prop("tube", p=["haL", "haR"], r=1.4, c="steel")
    lift(m, top, bot, top=0.5)


ex("triceps-polia", cam=35)(lambda m: pushdown(m))
ex("triceps-polia-v", cam=35)(lambda m: pushdown(m, "v", pro=130))
ex("triceps-polia-inverso", cam=35)(lambda m: pushdown(m, pro=0))   # supinada: palmas para cima
ex("triceps-unilateral-polia", cam=35)(lambda m: pushdown(m, "unilateral"))
ex("triceps-elastico", cam=35)(lambda m: pushdown(m, "elastico"))


def skull(m, equip="barra"):
    bench(m, -78, 42, 44)
    base = {"hip": (22, 56), "lean": -90, "head": 0, **legs({"ankle": (60, STAND_ANKLE_Y), "foot": 0, "w": 24})}
    top = merge(base, **arms({"sh": 98, "abd": 4, "el": 6}))
    bot = merge(base, **arms({"sh": 112, "abd": 4, "el": 100}))
    if equip == "halter":
        top, bot = merge(base, **arms({"sh": 98, "abd": 6, "el": 6})), merge(base, **arms({"sh": 112, "abd": 6, "el": 100}))
        dumbbell(m, "R", grip="fwd"); dumbbell(m, "L", grip="fwd")
    else:
        barbell(m, plate=16)
    lift(m, top, bot, concentric_first=False)


ex("triceps-testa", cam=35)(lambda m: skull(m))
ex("triceps-testa-barra-w", cam=35)(lambda m: skull(m))
ex("triceps-testa-halter", cam=35)(lambda m: skull(m, "halter"))


def overhead_ext(m, equip="halter"):
    if equip == "polia":
        base = standing(hip=(-4, STAND_HIP_Y - 2), lean=24, head=-4,
                        **legs({"ankle": (14, STAND_ANKLE_Y), "foot": 0, "w": 12}, {"ankle": (-26, STAND_ANKLE_Y), "foot": 0, "w": 12}))
        tower(m, -70)
        m.extra("ohc", lambda P: mid(P["haR"], P["haL"]))
        cable(m, (-66, 20, 0), to="ohc")
        m.prop("tube", p=["haR", "ohc", "haL"], r=1.2, c="steel")
        a = merge(base, **arms({"sh": 150, "abd": 6, "el": 140}))
        b = merge(base, **arms({"sh": 150, "abd": 6, "el": 10}))
        lift(m, a, b, top=0.5)
        return
    hip = (0, 58)
    seat(m, hip, -2, back_len=44)
    base = seated(hip=hip, lean=-2)
    a = merge(base, **arms({"sh": 168, "abd": 6, "el": 145}))
    b = merge(base, **arms({"sh": 172, "abd": 6, "el": 8}))
    if equip == "halter":
        db_at(m, "ohd", lambda P: add(mid(P["haR"], P["haL"]), norm(sub(mid(P["haR"], P["haL"]), mid(P["elR"], P["elL"]))), 4),
              lambda P: sub(mid(P["haR"], P["haL"]), mid(P["elR"], P["elL"])), r=8, half=8)
    else:
        barbell(m, plate=16)
    lift(m, a, b)


ex("triceps-frances", cam=35)(lambda m: overhead_ext(m))
ex("triceps-frances-barra-w", cam=35)(lambda m: overhead_ext(m, "barra"))
ex("triceps-frances-polia", cam=35)(lambda m: overhead_ext(m, "polia"))


@ex("triceps-coice", cam=35)
def _(m):
    slab(m, (-46, 42.5, -14), (40, 42.5, -14), t=7, w=30, z="back")
    for x in (-34, 28):
        tube(m, [(x, 39, -14), (x, 1.5, -14)], r=2.2, z="back")
    lean = 78
    base = {"hip": (-12, 80), "lean": lean, "head": -25,
            "legR": {"ankle": (-6, STAND_ANKLE_Y), "foot": 0, "w": 22},
            "legL": {"ankle": (-50, 52, -14), "foot": 180, "pole": (0, 1, 0)},
            "armL": {"hand": (36, 50, -16), "pole": (-0.5, -0.5, 0.5)}}
    a = merge(base, armR={"sh": -8, "abd": 8, "el": 95})
    b = merge(base, armR={"sh": -14, "abd": 8, "el": 4})
    dumbbell(m, "R", grip="fwd")
    lift(m, a, b, top=0.5)


@ex("triceps-coice-polia", cam=35)
def _(m):
    base = standing(hip=(-14, 84), lean=55, head=-20, **legs({"ankle": (4, STAND_ANKLE_Y), "foot": 0, "w": 12}, {"ankle": (-26, STAND_ANKLE_Y), "foot": 0, "w": 12}))
    tower(m, 70)
    cable(m, (66, 12, 8), to="haR")
    rest = {"hand": (24, 76, -20), "pole": (-0.5, -0.5, 0.5)}
    a = merge(base, armR={"sh": -6, "abd": 8, "el": 95}, armL=rest)
    b = merge(base, armR={"sh": -12, "abd": 8, "el": 4}, armL=rest)
    lift(m, a, b, top=0.5)


@ex("triceps-trx", cam=35)
def _(m):
    ank = (0, STAND_ANKLE_Y)
    L_ = L["thigh"] + L["shin"] - 0.6
    def body(phi, arm):
        hip = add(ank, dir2(phi), L_)
        return {"hip": (hip[0], hip[1]), "lean": 90 - phi, "head": 10,
                **legs({"ankle": ank, "foot": 0, "w": 10}), **arms(arm)}
    a = body(52, {"sh": 150, "abd": 6, "el": 125})
    b = body(64, {"sh": 140, "abd": 6, "el": 8})
    sh, *_ = sh_of(b)
    m.fix("trxA", (sh[0] + 70, 215, 0))
    m.prop("tube", p=["trxA", "haR"], r=0.8, c="cable"); m.prop("tube", p=["trxA", "haL"], r=0.8, c="cable")
    lift(m, a, b, concentric_first=False)


# ---------- antebraço ----------

def wrist_curl(m, equip="barra", inverse=False):
    bench(m, -40, 30, 44, w=30)
    base = seated(hip=(-8, 56), lean=30, ankle_x=42, head=-18, w=14)
    P0 = solve(merge(base, **arms({"sh": 0})))
    kn = P0["knR"]
    arm = {"hand": (kn[0] + 12, kn[1] + 4), "w": 12, "pole": (-0.3, -1, 0.3)}
    a, b = merge(base, k=-1, **arms(arm)), merge(base, k=1, **arms(arm))
    sgn = -1 if inverse else 1
    def ctr(P, s):
        f = norm(sub(P["ha" + s], P["el" + s]))
        up = (0.0, 1.0, 0.0)
        ang = math.radians(55 * P["_k"][0] * sgn)
        d = norm(add(mul(f, math.cos(ang)), mul(up, math.sin(ang))))
        return add(P["ha" + s], d, 9)   # mão comprida o bastante para o punho dobrar à vista
    # mão (do punho até a pegada): é ela que mostra o movimento do punho
    for s in ("R", "L"):
        m.extra("gp" + s, (lambda s: lambda P: ctr(P, s))(s))
        m.prop("tube", p=["ha" + s, "gp" + s], r=2.6, c="hand", z="front")
    if equip == "barra":
        barbell(m, center=lambda P: mid(ctr(P, "R"), ctr(P, "L")), axis=lambda P: (0, 0, 1), plate=9)
    else:
        for s in ("R", "L"):
            db_at(m, "wd" + s, (lambda s: lambda P: ctr(P, s))(s), lambda P: (0, 0, 1))
    lift(m, a, b, up=0.8, down=1.4)


ex("rosca-punho", cam=60)(lambda m: wrist_curl(m))
ex("rosca-punho-inversa", cam=60)(lambda m: wrist_curl(m, inverse=True))
ex("rosca-punho-halter", cam=60)(lambda m: wrist_curl(m, "halter"))


@ex("farmer-walk", cam=35)
def _(m):
    base = standing(head=0, **arms({"sh": 0, "abd": 10, "el": 4}))
    keys = gait(base, arms_on=False, stride=0.85, arm_fn=lambda p: merge(p, **arms({"sh": 0, "abd": 10, "el": 4})))
    dumbbell(m, "R", grip="fwd"); dumbbell(m, "L", grip="fwd")
    gait_loop(m, keys, 1.2)
