"""Empurrar: supinos, crucifixos, flexões, paralelas, desenvolvimentos e elevações de ombro."""
from kit import *


# ---------- supino deitado / inclinado / declinado ----------

def lying(m, inc):
    """Corpo no banco (inc 0 reto, >0 inclinado, <0 declinado) e o banco desenhado. Devolve a pose base."""
    lean = -90 + inc
    T, A, R = torso_frame({"lean": lean})
    if inc == 0:
        hip = (22, 56)
        bench(m, -78, 42, 44)
        lg = legs({"ankle": (60, STAND_ANKLE_Y), "foot": 0, "w": 24})
    elif inc > 0:
        hip = (14, 54)
        back0 = add(hip, A, -12.5)
        slab(m, add(back0, T, -6), add(back0, T, 70), t=8, w=30, z="back")
        slab(m, (-6, 42, 0), (34, 42, 0), t=8, w=30, z="back")
        tube(m, [(10, 38, 0), (10, 1.5, 0)], z="back")
        tube(m, [add(back0, T, 40), (-30, 1.5, 0)], z="back")
        lg = legs({"ankle": (58, STAND_ANKLE_Y), "foot": 0, "w": 24})
    else:
        hip = (26, 66)
        back0 = add(hip, A, -12.5)
        slab(m, add(back0, T, -18), add(back0, T, 72), t=8, w=30, z="back")
        tube(m, [add(back0, T, 10), (18, 1.5, 0)], z="back")
        tube(m, [add(back0, T, 55), (-40, 1.5, 0)], z="back")
        tube(m, [(56, 44, -18), (56, 44, 18)], r=5, c="pad", z="back")
        tube(m, [(56, 40, 0), (40, 1.5, 0)], z="back")
        lg = legs({"ankle": (60, 52), "foot": -40, "w": 12})
    return {"hip": hip, "lean": lean, "head": -8 if inc > 0 else 0, **lg}


def bench_press(m, inc=0, equip="barra", close=False, neutral=False):
    base = lying(m, inc)
    sh, T, A, R = sh_of(base)
    down_t = mul(T, -1)
    up = (0, 1, 0)
    top = add(add(sh, up, 56.5), down_t, 4 if not close else 6)
    if equip == "halter":
        bot = add(add(sh, A, 11), down_t, 6)
        w0, w1 = (24, 12) if not neutral else (22, 16)
        pole = (-0.2, -1, 0.9) if not neutral else (-0.8, -1, 0.3)
    else:
        bot = add(add(sh, A, 21), down_t, 20 if close else 15)
        w0 = w1 = 15 if close else 28
        pole = (-0.6, -1, 0.25) if close else (-0.2, -1, 0.5)
    t = merge(base, **arms({"hand": (top[0], top[1]), "w": w1, "pole": pole}))
    b = merge(base, **arms({"hand": (bot[0], bot[1]), "w": w0, "pole": pole}))
    if equip == "halter":
        dumbbell(m, "R", grip="fwd" if neutral else "lat"); dumbbell(m, "L", grip="fwd" if neutral else "lat")
    else:
        barbell(m)
        if equip == "smith":
            rails(m, top[0] - 2)
    lift(m, t, b, concentric_first=False)


for i, inc, eq, kw in [
    ("supino-reto-halter", 0, "halter", {}),
    ("supino-inclinado-barra", 30, "barra", {}),
    ("supino-inclinado-smith", 30, "smith", {}),
    ("supino-declinado", -18, "barra", {}),
    ("supino-declinado-halter", -18, "halter", {}),
    ("supino-smith", 0, "smith", {}),
    ("supino-pegada-neutra-halter", 0, "halter", {"neutral": True}),
    ("supino-fechado", 0, "barra", {"close": True}),
    ("supino-fechado-smith", 0, "smith", {"close": True}),
]:
    ex(i, cam=35)(lambda m, inc=inc, eq=eq, kw=kw: bench_press(m, inc, eq, **kw))


# ---------- máquinas de empurrar sentado ----------

def seated_press(m, direction=0, equip="maquina", lean=-10, unilateral=False):
    """Sentado empurrando na direção dada (0 = para a frente, 35 = inclinado, −20 = declinado, 90 = para cima)."""
    hip = (0, 58)
    seat(m, hip, lean, back_len=66)
    base = {"hip": hip, "lean": lean, "head": 0, **legs({"ankle": (44, STAND_ANKLE_Y), "foot": 0, "w": 20})}
    sh, T, A, R = sh_of(base)
    D = dir2(direction)
    if direction >= 80:
        s0, s1 = add(sh, (5, 10, 0)), add(sh, (3, 56.5, 0))
        w0, w1, pole = 36, 24, (-1, 0, 0.7)
    else:
        s0 = add(add(sh, D, 25), dir2(direction - 90), 6)   # pegada na altura do peito: cotovelo em ~120°
        s1 = add(sh, D, 58.5)
        w0, w1, pole = 30, 20, (-0.4, -1, 0.6)
    st = merge(base, **arms({"hand": (s0[0], s0[1]), "w": w0, "pole": pole}))
    en = merge(base, **arms({"hand": (s1[0], s1[1]), "w": w1, "pole": pole}))
    if unilateral:
        rest = {"sh": 20, "abd": 15, "el": 60}
        st, en = merge(st, armL=rest), merge(en, armL=rest)
    if equip in ("maquina", "articulada"):
        piv = add(add(sh, D, 24), dir2(direction + 90), 62 if direction < 80 else 0)
        if direction >= 80:
            piv = add(sh, (-30, 30, 0))
        for side, zz in (("R", 36), ("L", -36)):
            lever(m, (piv[0], piv[1], zz), "ha" + side, f"pv{side}")
        tube(m, [(piv[0], piv[1], -36), (piv[0], piv[1], 36)], r=2.4, c="steel", z="back")
    elif equip == "smith":
        barbell(m, plate=18)
        rails(m, s1[0])
    elif equip == "barra":
        barbell(m)
    lift(m, st, en)


ex("supino-maquina", cam=35)(lambda m: seated_press(m, 0, "maquina"))
ex("supino-articulado", cam=35)(lambda m: seated_press(m, 0, "articulada"))
ex("supino-sentado-maquina", cam=35)(lambda m: seated_press(m, 0, "maquina"))
ex("supino-inclinado-maquina", cam=35)(lambda m: seated_press(m, 32, "maquina", lean=-18))
ex("supino-inclinado-articulado", cam=35)(lambda m: seated_press(m, 32, "articulada", lean=-18))
ex("supino-declinado-articulado", cam=35)(lambda m: seated_press(m, -22, "articulada", lean=-6))
ex("desenvolvimento-maquina", cam=35)(lambda m: seated_press(m, 90, "maquina", lean=-6))
ex("desenvolvimento-articulado", cam=35)(lambda m: seated_press(m, 90, "articulada", lean=-6))
ex("desenvolvimento-smith", cam=35)(lambda m: seated_press(m, 90, "smith", lean=-4))


@ex("desenvolvimento-sentado-barra", cam=35)
def _(m):
    seated_press(m, 90, "barra", lean=-4)


@ex("desenvolvimento-barra", cam=35)
def _(m):
    barbell(m)
    base = standing(head=0, **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
    sh, *_ = sh_of(base)
    st = merge(base, **arms({"hand": (sh[0] + 9, sh[1] + 6), "w": 25, "pole": (-1, 0.3, 0.4)}))
    en = merge(base, **arms({"hand": (sh[0] + 2, sh[1] + 57), "w": 25, "pole": (-1, 0.3, 0.6)}))
    lift(m, st, en)


@ex("desenvolvimento-nuca", cam=-60)
def _(m):
    hip, lean = (0, 58), -4
    seat(m, hip, lean, back_len=40)
    base = {"hip": hip, "lean": lean, "head": 16, **legs({"ankle": (44, STAND_ANKLE_Y), "foot": 0, "w": 20})}
    sh, *_ = sh_of(base)
    barbell(m)
    st = merge(base, **arms({"hand": (sh[0] - 8, sh[1] + 16), "w": 32, "pole": (-1, -0.3, 0.8)}))
    en = merge(base, **arms({"hand": (sh[0] - 1, sh[1] + 56), "w": 28, "pole": (-1, -0.3, 0.8)}))
    lift(m, st, en)


@ex("desenvolvimento-arnold", cam=90)
def _(m):
    hip, lean = (0, 58), -6
    seat(m, hip, lean)
    base = {"hip": hip, "lean": lean, "head": 0, **legs({"ankle": (44, STAND_ANKLE_Y), "foot": 0, "w": 22})}
    # começa com os halteres na frente do rosto (palmas para você), abre os cotovelos girando o braço
    # e termina empurrando acima da cabeça
    st = merge(base, **arms({"sh": 88, "abd": 6, "el": 120, "rot": 0}))
    midp = merge(base, **arms({"sh": 45, "abd": 62, "el": 100, "rot": 55}))
    en = merge(base, **arms({"sh": 15, "abd": 162, "el": 12, "rot": 90}))
    dumbbell(m, "R", grip="fwd"); dumbbell(m, "L", grip="fwd")
    m.timeline(st, (midp, 0.5, "in"), (en, 0.5, "out"), hold(en, 0.4), (midp, 1.0, "io"), (st, 1.0, "io"), hold(st, 0.3))


@ex("desenvolvimento-landmine", cam=35)
def _(m):
    base = standing(lean=8, **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 12}, {"ankle": (-30, STAND_ANKLE_Y), "foot": 0, "w": 12}))
    sh, *_ = sh_of(base)
    anc = (110.0, 3.0)
    piv = m.fix("lmp", (anc[0], anc[1], 0))
    h0 = (sh[0] + 10, sh[1] - 4)
    R_ = math.hypot(h0[0] - anc[0], h0[1] - anc[1])
    a0 = math.degrees(math.atan2(h0[1] - anc[1], h0[0] - anc[0]))
    h1 = add(anc, dir2(a0 - 22), R_)
    rest = {"sh": 10, "abd": 12, "el": 20}
    st = merge(base, armR={"hand": h0, "w": 12, "pole": (-1, -0.5, 0.3)}, armL=rest)
    en = merge(base, armR={"hand": (h1[0], h1[1]), "w": 8, "pole": (-1, -0.5, 0.3)}, armL=rest)
    m.extra("lmE", lambda P: add(P["haR"], norm(sub(P["haR"], P["lmp"])), 6))
    m.prop("tube", p=["lmp", "lmE"], r=1.6, c="steel")
    m.extra("lmD", lambda P: add(P["lmp"], norm(sub(P["haR"], P["lmp"])), 30))
    m.extra("lmDn", lambda P: add(P["lmD"], norm(sub(P["haR"], P["lmp"]))))
    m.prop("disc", at="lmD", n=["lmD", "lmDn"], r=20, hub=2.6, c="plate", ghost=True)
    lift(m, st, en)


@ex("desenvolvimento-kettlebell", cam=90)
def _(m):
    base = standing(**legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
    sh, *_ = sh_of(base)
    st = merge(base, armR={"hand": (sh[0] + 8, sh[1] + 4), "w": 20, "pole": (-1, 0.2, 0.5)}, armL={"sh": 0, "abd": 30, "el": 10})
    en = merge(base, armR={"hand": (sh[0] + 2, sh[1] + 57), "w": 21, "pole": (-1, 0.2, 0.8)}, armL={"sh": 0, "abd": 30, "el": 10})
    kettlebell(m, "R", center=lambda P: add(P["haR"], norm(sub(P["haR"], P["elR"])), -2))
    lift(m, st, en)


# ---------- crucifixos ----------

def fly_lying(m, inc=0, cables=False):
    base = lying(m, inc)
    top = merge(base, **arms({"sh": 90, "abd": 6, "el": 18}))
    bot = merge(base, **arms({"sh": 90, "abd": 78, "el": 26}))
    if cables:
        for s, zz in (("R", 70), ("L", -70)):
            cable(m, (base["hip"][0] - 30, 10, zz), to="ha" + s, name=f"pl{s}")
    else:
        dumbbell(m, "R", grip="fwd"); dumbbell(m, "L", grip="fwd")
    lift(m, top, bot, concentric_first=False)


ex("crucifixo-halter", cam=90)(lambda m: fly_lying(m, 0))
ex("crucifixo-inclinado-halter", cam=90)(lambda m: fly_lying(m, 30))
ex("crucifixo-declinado-halter", cam=90)(lambda m: fly_lying(m, -18))
ex("crucifixo-polia-banco", cam=90)(lambda m: fly_lying(m, 0, cables=True))


@ex("crucifixo-maquina", cam=90)
def _(m):
    hip, lean = (0, 58), -4
    seat(m, hip, lean, back_len=70)
    base = {"hip": hip, "lean": lean, "head": 0, **legs({"ankle": (44, STAND_ANKLE_Y), "foot": 0, "w": 20})}
    op = merge(base, **arms({"sh": 85, "abd": 75, "el": 30}))
    cl = merge(base, **arms({"sh": 85, "abd": 8, "el": 30}))
    sh, *_ = sh_of(base)
    for s, zz in (("R", 1), ("L", -1)):
        lever(m, (sh[0] - 6, sh[1] + 2, zz * 20), "ha" + s, f"pv{s}")
    m.fix("pk1", (sh[0] - 10, sh[1] + 8, -20)); m.fix("pk2", (sh[0] - 10, sh[1] + 8, 20))
    lift(m, op, cl)


def crossover(m, pulley_y, op, cl, lean=12):
    base = standing(lean=lean, hip=(-2, STAND_HIP_Y - 1.5), **legs({"ankle": (4, STAND_ANKLE_Y), "foot": 0, "w": 12}, {"ankle": (-22, STAND_ANKLE_Y), "foot": 0, "w": 12}))
    for s, zz in (("R", 78), ("L", -78)):
        tower(m, 0, z=zz)
        cable(m, (0, pulley_y, zz * 0.94), to="ha" + s, name=f"pl{s}")
    lift(m, merge(base, **arms(op)), merge(base, **arms(cl)), top=0.5)


ex("crossover", cam=90)(lambda m: crossover(m, 195, {"sh": 40, "abd": 72, "el": 20}, {"sh": 55, "abd": 6, "el": 18}))
ex("crossover-alto", cam=90)(lambda m: crossover(m, 195, {"sh": 40, "abd": 72, "el": 20}, {"sh": 40, "abd": 6, "el": 15}))
ex("crossover-medio", cam=90)(lambda m: crossover(m, 140, {"sh": 75, "abd": 80, "el": 20}, {"sh": 88, "abd": 4, "el": 18}, lean=6))
ex("crossover-baixo", cam=90)(lambda m: crossover(m, 18, {"sh": 15, "abd": 45, "el": 20}, {"sh": 95, "abd": 8, "el": 25}, lean=2))


@ex("supino-polia-unilateral", cam=35)
def _(m):
    base = standing(lean=10, **legs({"ankle": (20, STAND_ANKLE_Y), "foot": 0, "w": 12}, {"ankle": (-26, STAND_ANKLE_Y), "foot": 0, "w": 12}))
    sh, *_ = sh_of(base)
    tower(m, -60, z=30)
    cable(m, (-58, sh[1] - 4, 28), to="haR")
    rest = {"sh": 10, "abd": 10, "el": 30}
    st = merge(base, armR={"hand": (sh[0] + 8, sh[1] - 4), "w": 26, "pole": (-0.3, -1, 0.6)}, armL=rest)
    en = merge(base, armR={"hand": (sh[0] + 56, sh[1] - 2), "w": 12, "pole": (-0.3, -1, 0.6)}, armL=rest)
    lift(m, st, en)


@ex("supino-elastico", cam=35)
def _(m):
    base = standing(lean=8, **legs({"ankle": (14, STAND_ANKLE_Y), "foot": 0, "w": 12}, {"ankle": (-22, STAND_ANKLE_Y), "foot": 0, "w": 12}))
    sh, *_ = sh_of(base)
    tower(m, -60)
    m.fix("anc", (-58, sh[1] - 4, 0))
    st = merge(base, **arms({"hand": (sh[0] + 8, sh[1] - 4), "w": 26, "pole": (-0.3, -1, 0.6)}))
    en = merge(base, **arms({"hand": (sh[0] + 56, sh[1] - 2), "w": 16, "pole": (-0.3, -1, 0.6)}))
    band(m, "anc", "haR"); band(m, "anc", "haL")
    lift(m, st, en)


# ---------- flexões e paralelas ----------

def pushup(m, hand_h=0.0, feet_h=0.0, w=26, narrow=False, trx=False):
    ank = (0, 17 + feet_h)
    L_ = L["thigh"] + L["shin"] - 0.6
    def body(sh_y):
        s = (sh_y - ank[1]) / (L_ + L["torso"])
        s = max(-0.95, min(0.95, s))
        phi = math.degrees(math.asin(s))
        hip = add(ank, dir2(phi), L_)
        return {"hip": (hip[0], hip[1]), "lean": 90 - phi, "head": 15, **legs({"ankle": ank, "foot": -95, "w": 9}), "phi": phi}
    hy = 4 + hand_h
    top = body(hy + 56.5)
    sh_top, *_ = sh_of(top)
    hx = sh_top[0]
    bot = body(hy + (20 if not trx else 26))
    pole = (-1, 0, 0.25) if narrow else (-1, 0, 0.8)
    hw = 10 if narrow else w
    for p in (top, bot):
        p.pop("phi")
        p.update(arms({"hand": (hx, hy), "w": hw, "pole": pole}))
    if hand_h and not trx:
        bench(m, hx - 20, hx + 30, hand_h, w=60)
    if feet_h:
        bench(m, -30, 20, feet_h, w=36)
    if trx:
        m.fix("trxA", (hx + 20, 210, 0))
        m.prop("tube", p=["trxA", "haR"], r=0.8, c="cable"); m.prop("tube", p=["trxA", "haL"], r=0.8, c="cable")
    lift(m, top, bot, concentric_first=False, down=1.6, up=0.9)


ex("flexao", cam=35)(lambda m: pushup(m))
ex("flexao-inclinada", cam=35)(lambda m: pushup(m, hand_h=45))
ex("flexao-declinada", cam=35)(lambda m: pushup(m, feet_h=45))
ex("flexao-diamante", cam=35)(lambda m: pushup(m, narrow=True))
ex("flexao-trx", cam=35)(lambda m: pushup(m, hand_h=70, trx=True))


def dips(m, lean=22, machine=False):
    hx, hy = 0.0, 120.0
    if not machine:
        for zz in (-24, 24):
            tube(m, [(-50, hy - 4, zz), (40, hy - 4, zz)], r=2.4, c="steel", z="back")
            tube(m, [(-40, hy - 4, zz), (-40, 1.5, zz)], z="back")
            tube(m, [(30, hy - 4, zz), (30, 1.5, zz)], z="back")
        lg = legs({"hip": -6, "knee": 75, "pf": 30})
        top = {"shAt": (hx - 4, hy + 54), "lean": lean * 0.6, "head": 4, **lg}
        bot = {"shAt": (hx - 12 + lean * 0.3, hy + 18), "lean": lean, "head": 8, **lg}
        for p in (top, bot):
            p.update(arms({"hand": (hx, hy), "w": 24, "pole": (-0.2, -1, 0.15 if lean < 10 else 0.4)}))
        lift(m, top, bot, concentric_first=False)
    else:
        hip, ln = (0, 58), -6
        seat(m, hip, ln, back_len=40)
        base = {"hip": hip, "lean": ln, "head": 0, **legs({"ankle": (44, STAND_ANKLE_Y), "foot": 0, "w": 20})}
        sh, *_ = sh_of(base)
        top = merge(base, **arms({"hand": (sh[0] + 4, sh[1] - 18), "w": 26, "pole": (-0.2, -1, 0.2)}))
        bot = merge(base, **arms({"hand": (sh[0] + 6, sh[1] - 57), "w": 24, "pole": (-0.2, -1, 0.2)}))
        for s, zz in (("R", 1), ("L", -1)):
            lever(m, (sh[0] - 30, sh[1] - 10, zz * 30), "ha" + s, f"pv{s}")
        lift(m, top, bot)


ex("paralelas-peito", cam=35)(lambda m: dips(m, 24))
ex("paralelas-triceps", cam=35)(lambda m: dips(m, 4))
ex("paralelas-maquina", cam=35)(lambda m: dips(m, machine=True))
ex("triceps-paralela-maquina", cam=35)(lambda m: dips(m, machine=True))


@ex("triceps-banco", cam=35)
def _(m):
    bench(m, -60, 0, 45, w=40)
    hand = (-10, 49)
    lg = legs({"ankle": (78, 7.2), "foot": 60, "w": 12})   # calcanhar no chão, ponta para cima
    top = {"shAt": (hand[0] + 4, hand[1] + 56), "lean": -4, "head": 0, **lg, **arms({"hand": hand, "w": 22, "pole": (0, -1, 0)})}
    bot = {"shAt": (hand[0] + 8, hand[1] + 26), "lean": 6, "head": 6, **lg, **arms({"hand": hand, "w": 22, "pole": (0, -1, 0)})}
    lift(m, top, bot, concentric_first=False)


# ---------- pullover ----------

@ex("pullover-halter", cam=35)
def _(m):
    base = lying(m, 0)
    # um halter só, seguro pelas duas mãos juntas (palmas no disco de cima), cotovelos levemente abertos
    def at_angle(sh_, el_):
        P = solve(merge(base, **arms({"sh": sh_, "abd": 0, "el": el_})))
        return merge(base, **arms({"hand": (P["haR"][0], P["haR"][1]), "w": 4, "pole": (0, 0.2, 1)}))
    st, en = at_angle(92, 18), at_angle(166, 26)
    arm_dir = lambda P: sub(mid(P["haR"], P["haL"]), mid(P["shR"], P["shL"]))
    db_at(m, "pdb", lambda P: add(mid(P["haR"], P["haL"]), norm(arm_dir(P)), 6), arm_dir, r=8, half=8)
    lift(m, st, en, concentric_first=False)


@ex("pullover-maquina", cam=35)
def _(m):
    hip, lean = (0, 58), -8
    seat(m, hip, lean, back_len=70)
    base = {"hip": hip, "lean": lean, "head": 0, **legs({"ankle": (44, STAND_ANKLE_Y), "foot": 0, "w": 20})}
    st = merge(base, **arms({"sh": 165, "abd": 14, "el": 70}))
    en = merge(base, **arms({"sh": 20, "abd": 14, "el": 70}))
    sh, *_ = sh_of(base)
    for s, zz in (("R", 1), ("L", -1)):
        lever(m, (sh[0], sh[1], zz * 32), "el" + s, f"pv{s}", r=2.6)
    lift(m, st, en)


# ---------- elevações de ombro ----------

def raise_(m, st, en, equip="halter", seated=False, lean=0, cam_cable=None, unilateral=False, side_lying=False, behind=False):
    if seated:
        hip = (0, 58)
        seat(m, hip, -2, back=False)
        base = {"hip": hip, "lean": lean, "head": 0, **legs({"ankle": (44, STAND_ANKLE_Y), "foot": 0, "w": 20})}
    else:
        base = standing(lean=lean, **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
    a, b = merge(base, **arms(st)), merge(base, **arms(en))
    if unilateral:
        rest = {"sh": 5, "abd": 25, "el": 20}
        a, b = merge(a, armL=rest), merge(b, armL=rest)
    if equip == "halter":
        dumbbell(m, "R", grip="fwd")
        if not unilateral:
            dumbbell(m, "L", grip="fwd")
    elif equip == "polia":
        # "por trás": a polia fica atrás do quadril e o cabo passa por trás do corpo; senão, pela frente
        px = -14 if behind else 8
        tower(m, px, z=-48)
        cable(m, (px, 14, -44), to="haR")
    elif equip == "elastico":
        m.extra("bfR", lambda P: P["toR"]); m.extra("bfL", lambda P: P["toL"])
        band(m, "bfR", "haR"); band(m, "bfL", "haL")
    elif equip == "maquina":
        hip = base["hip"]
        for s, zz in (("R", 1), ("L", -1)):
            lever(m, (hip[0] - 4, hip[1] + 52, zz * 20), "el" + s, f"pv{s}", r=2.6)
    lift(m, a, b)


ex("elevacao-lateral-sentado", cam=90)(lambda m: raise_(m, {"sh": 6, "abd": 12, "el": 10}, {"sh": 10, "abd": 86, "el": 14}, seated=True))
ex("elevacao-lateral-polia", cam=90)(lambda m: raise_(m, {"sh": 8, "abd": -8, "el": 10}, {"sh": 12, "abd": 85, "el": 14}, equip="polia", unilateral=True))
ex("elevacao-lateral-unilateral-polia", cam=90)(lambda m: raise_(m, {"sh": -6, "abd": -8, "el": 10}, {"sh": 2, "abd": 85, "el": 14}, equip="polia", unilateral=True, behind=True))
ex("elevacao-lateral-elastico", cam=90)(lambda m: raise_(m, {"sh": 6, "abd": 10, "el": 10}, {"sh": 10, "abd": 82, "el": 14}, equip="elastico"))
ex("elevacao-lateral-maquina", cam=90)(lambda m: raise_(m, {"sh": 6, "abd": 12, "el": 80}, {"sh": 6, "abd": 85, "el": 80}, equip="maquina", seated=True))


@ex("elevacao-lateral-inclinado", cam=90)
def _(m):
    base = standing(**legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
    base["roll"] = -18
    a = merge(base, armR={"sh": 6, "abd": 4, "el": 10}, armL={"sh": 0, "abd": 30, "el": 10, "rot": 0})
    b = merge(base, armR={"sh": 10, "abd": 90, "el": 14}, armL={"sh": 0, "abd": 30, "el": 10})
    tower(m, -6, z=-48, h=160)
    lift(m, a, b)
    dumbbell(m, "R", grip="fwd")


ex("elevacao-frontal", cam=0)(lambda m: raise_(m, {"sh": 4, "abd": 8, "el": 8}, {"sh": 92, "abd": 8, "el": 10}))


@ex("elevacao-frontal-barra", cam=0)
def _(m):
    barbell(m, plate=16)
    raise_(m, {"sh": 4, "abd": 6, "el": 6}, {"sh": 92, "abd": 6, "el": 8}, equip=None)


@ex("elevacao-frontal-anilha", cam=0)
def _(m):
    plate_at(m, "anl", lambda P: mid(P["haR"], P["haL"]), lambda P: sub(P["shR"], P["shL"]), r=17)
    raise_(m, {"sh": 6, "abd": -6, "el": 10}, {"sh": 95, "abd": -6, "el": 12}, equip=None)


@ex("elevacao-frontal-polia", cam=0)
def _(m):
    tower(m, -40)
    m.extra("fpc", lambda P: mid(P["haR"], P["haL"]))
    cable(m, (-36, 12, 0), to="fpc")
    raise_(m, {"sh": 4, "abd": 6, "el": 8}, {"sh": 92, "abd": 6, "el": 10}, equip=None)


def rear_fly(m, kind="halter"):
    if kind in ("halter", "banco"):
        if kind == "banco":
            hip, lean = (8, 70), 55
            T, A, R = torso_frame({"lean": lean})
            b0 = add(add(hip, A, 12.5), T, -4)
            slab(m, b0, add(b0, T, 56), t=8, w=30, z="back")
            tube(m, [add(b0, T, 20), (20, 1.5, 0)], z="back")
            base = {"hip": hip, "lean": lean, "head": -10, **legs({"toe": (-40, 1.0), "foot": -60, "w": 14, "pole": (0, 1, 0.1)})}
        else:
            base = standing(hip=(-16, 82), lean=72, head=-20, **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
        ln = base["lean"]
        a = merge(base, **arms({"sh": ln, "abd": 6, "el": 15}))
        b = merge(base, **arms({"sh": ln, "abd": 85, "el": 15}))
        dumbbell(m, "R", grip="fwd"); dumbbell(m, "L", grip="fwd")
        lift(m, a, b, top=0.5)
    elif kind == "maquina":
        hip, lean = (0, 58), 8
        seat(m, hip, -2, back=False)
        base = {"hip": hip, "lean": lean, "head": 0, **legs({"ankle": (44, STAND_ANKLE_Y), "foot": 0, "w": 20})}
        sh, *_ = sh_of(base)
        slab(m, add(sh, (14, -40, 0)), add(sh, (14, 0, 0)), t=8, w=30, z="back")
        a = merge(base, **arms({"sh": 88, "abd": 6, "el": 8}))
        b = merge(base, **arms({"sh": 88, "abd": 88, "el": 8}))
        lift(m, a, b, top=0.5)
    else:  # polia cruzada
        base = standing(lean=4, **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
        sh, *_ = sh_of(base)
        for s, zz in (("R", -70), ("L", 70)):
            tower(m, 30, z=zz)
            cable(m, (30, sh[1], zz * 0.94), to="ha" + s, name=f"pl{s}")
        a = merge(base, **arms({"sh": 90, "abd": -14, "el": 8}))
        b = merge(base, **arms({"sh": 90, "abd": 88, "el": 8}))
        lift(m, a, b, top=0.5)


ex("crucifixo-inverso", cam=-55)(lambda m: rear_fly(m, "halter"))
ex("crucifixo-inverso-banco", cam=-55)(lambda m: rear_fly(m, "banco"))
ex("crucifixo-inverso-maquina", cam=-90)(lambda m: rear_fly(m, "maquina"))
ex("crucifixo-inverso-polia", cam=-90)(lambda m: rear_fly(m, "polia"))


def face_pull(m, elastic=False):
    base = standing(lean=-4, **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 12}, {"ankle": (-24, STAND_ANKLE_Y), "foot": 0, "w": 12}))
    sh, *_ = sh_of(base)
    tower(m, 80)
    m.fix("fpa", (76, sh[1] + 12, 0))
    m.extra("fpm", lambda P: add(mid(P["haR"], P["haL"]), (4, 0, 0)))
    if elastic:
        band(m, "fpa", "haR"); band(m, "fpa", "haL")
    else:
        m.prop("tube", p=["fpa", "fpm"], r=0.6, c="cable")
        m.prop("tube", p=["haR", "fpm", "haL"], r=1.2, c="steel")
    a = merge(base, **arms({"hand": (sh[0] + 54, sh[1] + 8), "w": 10, "pole": (0, -0.3, 1)}))
    b = merge(base, **arms({"hand": (sh[0] + 6, sh[1] + 20), "w": 26, "pole": (0.2, -0.4, 1)}))
    lift(m, a, b, top=0.5)


ex("face-pull", cam=35)(lambda m: face_pull(m))
ex("face-pull-elastico", cam=35)(lambda m: face_pull(m, True))


def upright_row(m, equip="barra"):
    base = standing(**legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
    sh, *_ = sh_of(base)
    a = merge(base, **arms({"hand": (sh[0] + 9, sh[1] - 56), "w": 12, "pole": (0.2, -0.6, 1)}))
    b = merge(base, **arms({"hand": (sh[0] + 9, sh[1] - 2), "w": 12, "pole": (0.6, -0.4, 1)}))
    if equip == "barra":
        barbell(m, plate=16)
    elif equip == "halter":
        dumbbell(m, "R"); dumbbell(m, "L")
    else:
        m.extra("urc", lambda P: mid(P["haR"], P["haL"]))
        cable(m, (sh[0] + 14, 6, 0), to="urc")
        m.prop("tube", p=["haR", "haL"], r=1.3, c="steel")
    lift(m, a, b)


ex("remada-alta", cam=90)(lambda m: upright_row(m, "barra"))
ex("remada-alta-halter", cam=90)(lambda m: upright_row(m, "halter"))
ex("remada-alta-polia", cam=90)(lambda m: upright_row(m, "polia"))


def ext_rot(m, equip="polia"):
    base = standing(**legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
    a = merge(base, armR={"sh": 0, "abd": 6, "el": 90, "rot": -35}, armL={"sh": 4, "abd": 8, "el": 10})
    b = merge(base, armR={"sh": 0, "abd": 6, "el": 90, "rot": 70}, armL={"sh": 4, "abd": 8, "el": 10})
    if equip == "polia":
        tower(m, 10, z=-60)
        cable(m, (10, 100, -56), to="haR")
    else:
        dumbbell(m, "R")
    lift(m, a, b)


ex("rotacao-externa-polia", cam=90)(lambda m: ext_rot(m, "polia"))
ex("rotacao-externa-halter", cam=90)(lambda m: ext_rot(m, "halter"))


def shrug(m, equip="barra"):
    base = standing(**legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
    sh, *_ = sh_of(base)
    if equip in ("barra", "smith"):
        arm = {"hand": (sh[0] + 9, sh[1] - 57), "w": 24, "pole": (0, -1, 0.2)}
        a, b = merge(base, **arms(arm)), merge(base, shrug=7, **arms(dict(arm, hand=(sh[0] + 9, sh[1] - 50))))
        barbell(m)
        if equip == "smith":
            rails(m, sh[0] + 9)
    else:
        a = merge(base, **arms({"sh": 0, "abd": 10, "el": 0}))
        b = merge(base, shrug=7, **arms({"sh": 0, "abd": 10, "el": 0}))
        if equip == "halter":
            dumbbell(m, "R", grip="fwd"); dumbbell(m, "L", grip="fwd")
        elif equip == "polia":
            for s, zz in (("R", 40), ("L", -40)):
                cable(m, (0, 8, zz), to="ha" + s, name=f"pl{s}")
        else:
            for s, zz in (("R", 1), ("L", -1)):
                lever(m, (-40, 60, zz * 30), "ha" + s, f"pv{s}")
    lift(m, a, b, top=0.6, up=0.8, down=1.4)


ex("encolhimento-barra", cam=35)(lambda m: shrug(m, "barra"))
ex("encolhimento-halter", cam=90)(lambda m: shrug(m, "halter"))
ex("encolhimento-smith", cam=35)(lambda m: shrug(m, "smith"))
ex("encolhimento-maquina", cam=35)(lambda m: shrug(m, "maquina"))
ex("encolhimento-polia", cam=90)(lambda m: shrug(m, "polia"))
