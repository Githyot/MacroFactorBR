"""Puxar: puxadas, barra fixa, remadas, terra e variações de quadril/lombar."""
from kit import *


# ---------- puxadas sentado ----------

def pulldown(m, w_top=38, w_bot=36, pole_bot=(-1, -0.3, 0.6), behind=False, unilateral=False, lever_=False, close=False):
    slab(m, (-22, 46, 0), (20, 46, 0), t=8, w=34, z="back")
    tower(m, -34, h=206)
    tube(m, [(-34, 206, 0), (6, 206, 0)], r=2.6, z="back")
    tube(m, [(0, 42, 0), (0, 1.5, 0)], z="back")
    base = {"hip": (0, 58), "lean": -10, "head": 8 if not behind else -14, **legs({"ankle": (46, STAND_ANKLE_Y), "foot": 0, "w": 14})}
    kn = solve(merge(base, **arms({"sh": 0})))["knR"]
    tube(m, [(kn[0] - 6, kn[1] + 12, -22), (kn[0] - 6, kn[1] + 12, 22)], r=5, c="pad")
    sh, *_ = sh_of(base)
    if behind:
        base["lean"] = 6
        sh, *_ = sh_of(base)
        bot_h = (sh[0] - 8, sh[1] + 12)
    elif close:
        base["lean"] = -18   # pegada fechada: tronco um pouco mais para trás, cotovelos descem junto às costelas
        sh, *_ = sh_of(base)
        bot_h = (sh[0] + 12, sh[1] - 8)   # triângulo/neutra vão até o alto do peito
    else:
        bot_h = (sh[0] + 13, sh[1] + 4)
    # pegada fechada: o braço desce de frente (plano do corpo), então o cotovelo já começa apontando à frente
    top_pole = (-0.2, 1, 0.4) if close else (-0.3, -0.2, 1)
    top = merge(base, **arms({"hand": (sh[0] + 9, sh[1] + 54), "w": w_top, "pole": top_pole}))
    bot = merge(base, **arms({"hand": bot_h, "w": w_bot, "pole": pole_bot}))
    if unilateral:
        rest = {"sh": 25, "abd": 10, "el": 55}
        top, bot = merge(top, armL=rest), merge(bot, armL=rest)
    if lever_:
        for s, zz in (("R", 1), ("L", -1)):
            if unilateral and s == "L":
                continue
            lever(m, (sh[0] - 36, sh[1] + 70, zz * 42), "ha" + s, f"pv{s}", r=2.6)
    else:
        top_p = m.fix("pdtop", (6, 200, 0))
        if close:
            cable(m, top_p, to=v_handle(m, top_p))
        else:
            m.extra("bc", (lambda P: P["haR"]) if unilateral else (lambda P: mid(P["haL"], P["haR"])))
            cable(m, top_p, to="bc")
            if not unilateral:
                m.prop("tube", p=["haL", "haR"], r=1.4, c="steel")
    lift(m, top, bot)


ex("puxada-pegada-aberta", cam=-90)(lambda m: pulldown(m, 46, 44, (-1, -0.2, 0.9)))
ex("puxada-supinada", cam=-90)(lambda m: pulldown(m, 18, 18, (-1, -0.6, 0.15)))
ex("puxada-triangulo", cam=-35)(lambda m: pulldown(m, 6, 6, (-1, -0.6, 0.35), close=True))
ex("puxada-neutra", cam=-35)(lambda m: pulldown(m, 10, 10, (-1, -0.6, 0.3), close=True))
ex("puxada-nuca", cam=-90)(lambda m: pulldown(m, 42, 40, (-1, 0.2, 0.9), behind=True))
ex("puxada-unilateral-polia", cam=-35)(lambda m: pulldown(m, 22, 20, (-1, -0.5, 0.3), unilateral=True))
ex("puxada-articulada", cam=-35)(lambda m: pulldown(m, 40, 38, (-1, -0.3, 0.6), lever_=True))
ex("puxada-articulada-unilateral", cam=-35)(lambda m: pulldown(m, 30, 28, (-1, -0.3, 0.5), lever_=True, unilateral=True))


def straight_arm(m, rope=False):
    base = standing(hip=(-8, 90), lean=28, head=-8, **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
    tower(m, 70)
    a = merge(base, **arms({"sh": 150, "abd": 8 if rope else 18, "el": 12}))
    b = merge(base, **arms({"sh": 22, "abd": 8 if rope else 18, "el": 6}))
    m.extra("sac", lambda P: mid(P["haR"], P["haL"]))
    cable(m, (66, 196, 0), to="sac")
    m.prop("tube", p=["haR", "haL"], r=1.3 if not rope else 1.1, c="steel")
    lift(m, a, b, top=0.5)


ex("pulldown", cam=35)(lambda m: straight_arm(m))
ex("pulldown-corda", cam=35)(lambda m: straight_arm(m, True))


# ---------- barra fixa ----------

def pullup(m, w=30, pole=(-1, -0.2, 0.9), assisted=False, weighted=False):
    by = 228
    tube(m, [(0, by, -62), (0, by, 62)], r=1.8, c="steel", z="back")
    for zz in (-62, 62):
        tube(m, [(0, by, zz), (-10, 1.5, zz)], r=2.6, z="back")
    hand = (2, by - 3)
    lg = legs({"hip": 14, "knee": 55 if not assisted else 95, "pf": 30})
    bot = {"shAt": (-1, hand[1] - 57), "lean": -6, "head": 6, **lg, **arms({"hand": hand, "w": w, "pole": pole})}
    top = {"shAt": (-8, hand[1] - 16), "lean": -14, "head": 10, **lg, **arms({"hand": hand, "w": w, "pole": pole})}
    if assisted:
        def pad(P):
            return add(mid(P["knR"], P["knL"]), (0, -6, 0))
        m.extra("apad", pad)
        m.extra("apad1", lambda P: add(P["apad"], (-12, 0, 0)))
        m.extra("apad2", lambda P: add(P["apad"], (12, 0, 0)))
        m.prop("slab", a="apad1", b="apad2", t=5, w=40, c="pad")
        m.extra("apb", lambda P: (P["apad"][0], 1.5, 0))
        m.prop("tube", p=["apad", "apb"], r=2.2, c="frame")
    if weighted:
        m.extra("wpl", lambda P: add(P["hip"], (2, -34, 0)))
        m.extra("wpn", lambda P: add(P["wpl"], (0, 0, 1)))
        m.prop("disc", at="wpl", n=["wpl", "wpn"], r=14, hub=2.4, c="plate")
        m.prop("tube", p=["hip", "wpl"], r=0.7, c="cable")
    lift(m, bot, top, up=1.0, down=2.0)


ex("barra-fixa", cam=-90)(lambda m: pullup(m))
ex("barra-fixa-supinada", cam=-35)(lambda m: pullup(m, 16, (-0.4, 0.8, 0.45)))
ex("barra-fixa-neutra", cam=-35)(lambda m: pullup(m, 12, (-0.4, 0.8, 0.35)))
ex("barra-fixa-assistida", cam=-35)(lambda m: pullup(m, assisted=True))
ex("barra-fixa-lastro", cam=-35)(lambda m: pullup(m, weighted=True))


@ex("suspensao-barra", cam=-35)
def _(m):
    by = 228
    tube(m, [(0, by, -62), (0, by, 62)], r=1.8, c="steel", z="back")
    for zz in (-62, 62):
        tube(m, [(0, by, zz), (-10, 1.5, zz)], r=2.6, z="back")
    hand = (2, by - 3)
    lg = legs({"hip": 6, "knee": 20, "pf": 30})
    a = {"shAt": (-1, hand[1] - 58), "lean": -3, "head": 4, **lg, **arms({"hand": hand, "w": 30})}
    b = merge(a, shAt=(-1, hand[1] - 55), shrug=-2, lean=-1)
    m.timeline(a, (b, 1.5, "io"), (a, 1.5, "io"))


# ---------- remadas ----------

def bent_row(m, equip="barra", lean=58, w=None, supinated=False, pendlay=False):
    # fundo: ombros sobre o meio do pé, barra pendurada embaixo deles (roçando as pernas)
    base = hinge_bottom(lean, 25, bar_x=6, head=-30, w=24, ft=legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
    if pendlay:
        base = standing(hip=(-18, 80), lean=lean, head=-30, **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
        base = merge(base, hip=(-30, 76), lean=84, head=-40)
        lean = 84
    if equip in ("barra", "smith"):
        barbell(m)
        if equip == "smith":
            sh, *_ = sh_of(base)
            rails(m, sh[0] + 2)
    else:
        dumbbell(m, "R"); dumbbell(m, "L")
    abd0, abd1 = (6, 12) if supinated else (10, 26)
    bot = base if not pendlay else merge(base, **arms({"sh": lean, "abd": abd0, "el": 0}))
    top = dict(base, **arms({"sh": -16, "abd": abd1, "el": 100 if not supinated else 110}))
    if pendlay:
        top = merge(base, **arms({"sh": -8, "abd": 30, "el": 105}))
        m.timeline(bot, (top, 0.7, "out"), hold(top, 0.2), (bot, 1.0, "in"), hold(bot, 0.6))
    else:
        lift(m, bot, top)


ex("remada-curvada", cam=35)(lambda m: bent_row(m))
ex("remada-curvada-supinada", cam=35)(lambda m: bent_row(m, supinated=True))
ex("remada-pendlay", cam=35)(lambda m: bent_row(m, pendlay=True))
ex("remada-smith", cam=35)(lambda m: bent_row(m, "smith"))


def tbar(m, machine=False, landmine=False):
    lean = 48 if machine else 50
    base = standing(hip=(-14, 84), lean=lean, head=-22, **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 17}))
    piv = m.fix("tbp", (-110, 4, 0))
    bot = merge(base, **arms({"sh": lean, "abd": 4 if not landmine else 2, "el": 0}))
    top = merge(base, **arms({"sh": -6, "abd": 18 if not landmine else 8, "el": 100}))
    if machine:
        T, A, R = torso_frame({"lean": lean})
        sh, *_ = sh_of(base)
        p0 = add(add(sh, A, 13), T, -36)
        slab(m, p0, add(p0, T, 34), t=8, w=30, z="back")
        tube(m, [add(p0, T, 10), (sh[0] + 10, 1.5, 0)], z="back")
        slab(m, (-30, 4, 0), (30, 4, 0), t=6, w=60, c="frame", z="back")
    m.extra("tbh", lambda P: mid(P["haR"], P["haL"]))
    m.extra("tbe", lambda P: add(P["tbh"], norm(sub(P["tbh"], P["tbp"])), 6))
    m.prop("tube", p=["tbp", "tbe"], r=1.6, c="steel")
    m.extra("tbd", lambda P: add(P["tbh"], norm(sub(P["tbh"], P["tbp"])), -14))
    m.extra("tbdn", lambda P: add(P["tbd"], norm(sub(P["tbh"], P["tbp"]))))
    m.prop("disc", at="tbd", n=["tbd", "tbdn"], r=20, hub=2.6, c="plate", ghost=True)
    m.prop("tube", p=["haR", "haL"], r=1.3, c="steel")
    lift(m, bot, top)


ex("remada-cavalinho", cam=35)(lambda m: tbar(m))
ex("remada-landmine", cam=35)(lambda m: tbar(m, landmine=True))
ex("remada-cavalinho-maquina", cam=35)(lambda m: tbar(m, machine=True))


@ex("remada-unilateral", cam=35)
def _(m):
    slab(m, (-46, 42.5, -14), (40, 42.5, -14), t=7, w=30, z="back")
    for x in (-34, 28):
        tube(m, [(x, 39, -14), (x, 1.5, -14)], r=2.2, z="back")
    lean = 80
    base = {"hip": (-12, 80), "lean": lean, "head": -25,
            "legR": {"ankle": (-6, STAND_ANKLE_Y), "foot": 0, "w": 22},
            "legL": {"ankle": (-50, 52, -14), "foot": 180, "pole": (0, 1, 0)},
            "armL": {"hand": (36, 50, -16), "pole": (-0.5, -0.5, 0.5)}}
    bot = merge(base, armR={"sh": lean, "abd": 6, "el": 0})
    top = merge(base, armR={"sh": -18, "abd": 10, "el": 100})
    dumbbell(m, "R", grip="fwd")
    lift(m, bot, top)


@ex("remada-halter-banco", cam=35)
def _(m):
    lean, hip = 52, (-4, 70)
    T, A, R = torso_frame({"lean": lean})
    b0 = add(add(hip, A, 12.5), T, -10)
    slab(m, b0, add(b0, T, 70), t=8, w=30, z="back")
    tube(m, [add(b0, T, 20), (20, 1.5, 0)], z="back")
    tube(m, [add(b0, T, 50), (60, 1.5, 0)], z="back")
    # pés atrás, na ponta (bola do pé no chão), pernas quase esticadas
    base = {"hip": hip, "lean": lean, "head": -10, **legs({"toe": (-52, 1.0), "foot": -60, "w": 14, "pole": (0, 1, 0.1)})}
    bot = merge(base, **arms({"sh": lean, "abd": 8, "el": 0}))
    top = merge(base, **arms({"sh": -12, "abd": 22, "el": 100}))
    dumbbell(m, "R"); dumbbell(m, "L")
    lift(m, bot, top)


def cable_row(m, w=6, wide=False, unilateral=False, elastic=False):
    hip = (0, 44)
    slab(m, (-30, 34, 0), (50, 34, 0), t=8, w=30, z="back")
    tube(m, [(0, 30, 0), (0, 1.5, 0)], z="back")
    plat = 104
    slab(m, (plat, 6, 0), (plat - 4, 34, 0), t=5, w=44, c="frame", z="back")
    # joelho guiado no mundo (para cima): no referencial do tronco ele mudava quando o tronco inclinava
    lg = legs({"ankle": (plat - 12, 22), "foot": 80, "w": 13, "wpole": (0.2, 1, 0.12)})
    a = {"hip": hip, "lean": 18, "head": -6, **lg}
    b = {"hip": hip, "lean": -6, "head": 0, **lg}
    sh_a, *_ = sh_of(a)
    sh_b, *_ = sh_of(b)
    if wide:
        ha, hb, pole = (sh_a[0] + 54, sh_a[1] - 8), (sh_b[0] + 10, sh_b[1] - 12), (0.3, -0.4, 1)
    else:
        ha, hb, pole = (sh_a[0] + 54, sh_a[1] - 10), (sh_b[0] + 8, sh_b[1] - 30), (-1, -0.5, 0.3)
    a = merge(a, **arms({"hand": ha, "w": w, "pole": pole}))
    b = merge(b, **arms({"hand": hb, "w": w, "pole": pole}))
    if unilateral:
        rest = {"sh": 15, "abd": 12, "el": 20}
        a, b = merge(a, armL=rest), merge(b, armL=rest)
    if elastic:
        m.extra("bfR", lambda P: P["toR"]); m.extra("bfL", lambda P: P["toL"])
        band(m, "bfR", "haR"); band(m, "bfL", "haL")
    else:
        low_p = m.fix("crp", (plat + 4, 30, 0))
        if not unilateral and not wide:
            cable(m, low_p, to=v_handle(m, low_p, name="crv"))
        else:
            m.extra("crh", (lambda P: P["haR"]) if unilateral else (lambda P: mid(P["haR"], P["haL"])))
            cable(m, low_p, to="crh")
            if not unilateral:
                m.prop("tube", p=["haR", "haL"], r=1.3, c="steel")
    lift(m, a, b)


ex("remada-baixa", cam=35)(lambda m: cable_row(m))
ex("remada-baixa-aberta", cam=35)(lambda m: cable_row(m, 26, wide=True))
ex("remada-baixa-unilateral", cam=35)(lambda m: cable_row(m, 12, unilateral=True))
ex("remada-elastico", cam=35)(lambda m: cable_row(m, 14, elastic=True))


def machine_row(m, unilateral=False):
    hip, lean = (0, 58), 6
    seat(m, hip, lean, back=False)
    base = {"hip": hip, "lean": lean, "head": 0, **legs({"ankle": (40, STAND_ANKLE_Y), "foot": 0, "w": 20})}
    sh, T, A, R = sh_of(base)
    p0 = add(sh, (18, -42, 0))
    slab(m, p0, add(p0, (0, 40, 0)), t=8, w=34, z="back")
    tube(m, [p0, (p0[0], 1.5, 0)], z="back")
    a = merge(base, **arms({"hand": (sh[0] + 57, sh[1] - 4), "w": 22, "pole": (0, -1, 0.4)}))   # braço esticado, costas alongadas
    b = merge(base, **arms({"hand": (sh[0] + 8, sh[1] - 12), "w": 24, "pole": (0, -1, 0.4)}))
    if unilateral:
        rest = {"sh": 15, "abd": 12, "el": 40}
        a, b = merge(a, armL=rest), merge(b, armL=rest)
    for s, zz in (("R", 1), ("L", -1)):
        if unilateral and s == "L":
            continue
        lever(m, (sh[0] + 46, sh[1] + 66, zz * 28), "ha" + s, f"pv{s}", r=2.6)
    lift(m, a, b)


ex("remada-maquina", cam=35)(lambda m: machine_row(m))
ex("remada-articulada", cam=35)(lambda m: machine_row(m))
ex("remada-articulada-unilateral", cam=35)(lambda m: machine_row(m, True))


def inverted_row(m, trx=False):
    ank = (0, 9)
    Lb = L["thigh"] + L["shin"] - 0.6 + L["torso"]
    def body(sh_y):
        phi = math.degrees(math.asin(max(-0.95, min(0.95, (sh_y - ank[1]) / Lb))))
        d = (-math.cos(math.radians(phi)), math.sin(math.radians(phi)))
        hip = (ank[0] + d[0] * (Lb - L["torso"]), ank[1] + d[1] * (Lb - L["torso"]))
        return {"hip": hip, "lean": phi - 90, "head": 0, **legs({"ankle": ank, "foot": 75, "w": 9})}
    by = 95 if not trx else 120
    top = body(by - 14)
    sh_t, *_ = sh_of(top)
    bx = sh_t[0]
    bot = body(by - 56)
    for p in (top, bot):
        p.update(arms({"hand": (bx, by), "w": 26 if not trx else 18, "pole": (-0.6, -1, 0.6)}))
    if trx:
        m.fix("trxA", (bx - 30, 215, 0))
        m.prop("tube", p=["trxA", "haR"], r=0.8, c="cable"); m.prop("tube", p=["trxA", "haL"], r=0.8, c="cable")
    else:
        tube(m, [(bx, by + 2, -60), (bx, by + 2, 60)], r=1.8, c="steel", z="back")
        for zz in (-60, 60):
            tube(m, [(bx, by + 2, zz), (bx, 1.5, zz)], r=2.6, z="back")
    lift(m, bot, top)


ex("remada-invertida", cam=35)(lambda m: inverted_row(m))
ex("remada-trx", cam=35)(lambda m: inverted_row(m, True))


# ---------- levantamento terra e quadril ----------

def deadlift(m, kind="convencional"):
    if kind == "sumo":
        ft = legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 34, "toeout": 35, "pole": (0, 1, 0.8)})
        bot = standing(hip=(-16, 58), lean=40, head=-18, **ft, **arms({"hand": (5, 23), "w": 16}))
        midp = standing(hip=(-12, 72), lean=24, head=-8, **ft, **arms({"hand": (5, 54), "w": 16}))
        top = standing(hip=(-3, STAND_HIP_Y - 2), lean=-2, **ft, **arms({"hand": (2, 86), "w": 16}))
        barbell(m)
    elif kind == "trap":
        ft = legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13})
        bot = standing(hip=(-14, 55), lean=40, head=-16, **ft, **arms({"hand": (0, 26), "w": 28}))
        midp = standing(hip=(-10, 72), lean=24, head=-8, **ft, **arms({"hand": (0, 54), "w": 28}))
        top = standing(hip=(-3, STAND_HIP_Y - 0.6), lean=-2, **ft, **arms({"hand": (0, 84), "w": 28}))
        m.extra("hx1", lambda P: add(P["haR"], (-30, 0, 2))); m.extra("hx2", lambda P: add(P["haR"], (30, 0, 2)))
        m.extra("hx3", lambda P: add(P["haL"], (30, 0, -2))); m.extra("hx4", lambda P: add(P["haL"], (-30, 0, -2)))
        m.prop("tube", p=["hx1", "hx2", "hx3", "hx4", "hx1"], r=1.4, c="steel")
        barbell(m, plate=22, half=58, end=66)
    elif kind == "rack":
        ft = legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13})
        bot = standing(hip=(-19, 71), lean=36, head=-12, **ft, **arms({"hand": (5, 54), "w": 22}))
        top = standing(hip=(-3, STAND_HIP_Y - 0.6), lean=-2, **ft, **arms({"hand": (2, 86), "w": 22}))
        for zz in (-55, 55):
            tube(m, [(-6, 1.5, zz), (-6, 150, zz)], r=2.6, z="back")
            tube(m, [(-10, 48, zz), (16, 48, zz)], r=1.8, c="steel", z="back")
        barbell(m)
        lift(m, bot, top, up=1.0, down=1.6, top=0.5, bottom=0.5)
        return
    m.timeline(bot, (midp, 0.55, "in"), (top, 0.55, "out"), hold(top, 0.5), (midp, 1.0, "io"), (bot, 1.0, "io"), hold(bot, 0.5))


ex("levantamento-terra-sumo", cam=35)(lambda m: deadlift(m, "sumo"))
ex("levantamento-terra-trap", cam=35)(lambda m: deadlift(m, "trap"))
ex("rack-pull", cam=35)(lambda m: deadlift(m, "rack"))


def hinge(m, equip="barra", knee=False, single=False):
    ft = legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 12})
    lean_b = 74 if not knee else 66
    if single:
        top = {"hip": (-3, STAND_HIP_Y + 0.4), "lean": 0, "head": 0, "legR": {"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 10},
               "legL": {"hip": -2, "knee": 6, "pf": 20}, **arms({"sh": 4, "abd": 8, "el": 4})}
        bot = {"hip": (-14, 88), "lean": 80, "head": -12, "legR": {"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 10},
               "legL": {"hip": -2, "knee": 4, "pf": 60}, **arms({"sh": 80, "abd": 8, "el": 4})}
        dumbbell(m, "R", grip="fwd"); dumbbell(m, "L", grip="fwd")
        lift(m, top, bot, concentric_first=False, down=2.2, up=1.2)
        return
    top = standing(hip=(-3, STAND_HIP_Y + 0.4), lean=0, **ft, **arms({"sh": 4, "abd": 4, "el": 2}))
    # stiff: pernas quase retas (joelho ~12°); terra romeno: joelho ~28°. Barra sobre o meio do pé.
    bot = hinge_bottom(lean_b, 28 if knee else 12, bar_x=6, head=-22, w=22, ft=ft)
    if equip in ("barra", "smith"):
        barbell(m)
        if equip == "smith":
            sh, *_ = sh_of(top)
            rails(m, sh[0] + 8)
    elif equip == "halter":
        dumbbell(m, "R"); dumbbell(m, "L")
    elif equip == "kettlebell":
        top = merge(top, **arms({"sh": 6, "abd": -2, "el": 2}))
        bot = hinge_bottom(lean_b, 28, bar_x=6, head=-22, w=10, ft=ft)
        kettlebell(m, "R", center=lambda P: add(mid(P["haR"], P["haL"]), (0, -9, 0)))
    # braços do topo também por alvo de mão (o meio do caminho é interpolado entre poses do mesmo tipo)
    Pt = solve(top)
    wt = abs(Pt["haR"][2])
    top = dict(top, **arms({"hand": (Pt["haR"][0], Pt["haR"][1]), "w": wt, "pole": (-1, 0, 0.3)}))
    mid_p = mid_knee(top, bot, (6 + (28 if knee else 12)) / 2)
    lift_via(m, top, mid_p, bot, down=2.2, up=1.2)


ex("stiff", cam=35)(lambda m: hinge(m, "barra"))
ex("stiff-halter", cam=35)(lambda m: hinge(m, "halter"))
ex("stiff-smith", cam=35)(lambda m: hinge(m, "smith"))
ex("stiff-unilateral", cam=35)(lambda m: hinge(m, single=True))
ex("terra-romeno", cam=35)(lambda m: hinge(m, "barra", knee=True))
ex("terra-romeno-halter", cam=35)(lambda m: hinge(m, "halter", knee=True))
ex("stiff-kettlebell", cam=35)(lambda m: hinge(m, "kettlebell", knee=True))


@ex("good-morning", cam=35)
def _(m):
    barbell(m, center=lambda P: add(P["sh"], anterior(P), -9), axis=lambda P: sub(P["shR"], P["shL"]))
    def pose(hip, lean, head):
        p = standing(hip=hip, lean=lean, head=head, **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
        sh, T, A, R = sh_of(p)
        h = add(sh, A, -7)
        return merge(p, **arms({"hand": (h[0], h[1]), "w": 32, "pole": (-1, -0.6, 0.2)}))
    lift(m, pose((-3, STAND_HIP_Y + 0.4), 0, 0), pose((-22, 86), 72, -18), concentric_first=False)


@ex("kettlebell-swing", cam=35)
def _(m):
    ft = legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 18, "toeout": 15})
    bot = standing(hip=(-24, 74), lean=62, head=-20, **ft, **arms({"sh": 20, "abd": -4, "el": 0}))
    top = standing(hip=(-3, STAND_HIP_Y + 0.4), lean=-4, head=0, **ft, **arms({"sh": 92, "abd": -4, "el": 0}))
    kettlebell(m, "R", center=lambda P: add(mid(P["haR"], P["haL"]), norm(sub(mid(P["haR"], P["haL"]), P["sh"])), 8))
    m.timeline(bot, (top, 0.5, "out"), hold(top, 0.1), (bot, 0.6, "in"), hold(bot, 0.1))


@ex("pull-through", cam=35)
def _(m):
    tower(m, -110)
    ft = legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 20, "toeout": 15})
    bot = standing(hip=(-22, 80), lean=70, head=-18, **ft, **arms({"hand": (-28, 40), "w": 4, "pole": (-1, -1, 0)}))
    top = standing(hip=(-3, STAND_HIP_Y + 0.4), lean=-2, head=0, **ft, **arms({"hand": (4, 76), "w": 5, "pole": (-1, -1, 0)}))
    m.extra("ptc", lambda P: mid(P["haR"], P["haL"]))
    cable(m, (-106, 12, 0), to="ptc")
    lift(m, bot, top, top=0.6)


def back_ext(m, plate=False):
    hip = (0, 80)
    ank = (-59, 18)
    T0 = norm(sub(hip, ank))
    lean_line = math.degrees(math.atan2(T0[0], T0[1]))
    slab(m, add(hip, (-6, -16, 0)), add(hip, (6, -4, 0)), t=8, w=40, z="back")
    tube(m, [(ank[0] - 4, ank[1] - 6, -16), (ank[0] - 4, ank[1] - 6, 16)], r=4.5, c="pad", z="back")
    tube(m, [(hip[0] - 2, hip[1] - 18, 0), (ank[0] - 4, 1.5, 0), (ank[0] - 4, ank[1] - 8, 0)], r=2.4, z="back")
    lg = legs({"ankle": ank, "foot": lean_line + 70, "w": 11})
    ar = {"sh": 40, "abd": 4, "el": 140} if plate else {"sh": 30, "abd": 30, "el": 150}
    bot = {"hip": hip, "lean": 128, "head": 0, **lg, **arms(ar)}
    top = {"hip": hip, "lean": lean_line - 4, "head": 0, **lg, **arms(ar)}
    if plate:
        plate_at(m, "bep", lambda P: add(mid(P["haR"], P["haL"]), anterior(P), 4), lambda P: anterior(P), r=14)
    lift(m, bot, top, top=0.6)


ex("hiperextensao", cam=35)(lambda m: back_ext(m))
ex("banco-lombar-anilha", cam=35)(lambda m: back_ext(m, True))


@ex("lombar-maquina", cam=35)
def _(m):
    hip = (0, 58)
    seat(m, hip, 0, back=False)
    base = {"hip": hip, "head": 0, **legs({"ankle": (40, STAND_ANKLE_Y), "foot": 0, "w": 20}), **arms({"sh": 20, "abd": 30, "el": 120})}
    a, b = merge(base, lean=42), merge(base, lean=-14)
    m.extra("lpad", lambda P: add(add(P["sh"], anterior(P), -14), sub(P["hip"], P["sh"]), 0.25))
    m.extra("lpadR", lambda P: add(P["lpad"], (0, 0, 20))); m.extra("lpadL", lambda P: add(P["lpad"], (0, 0, -20)))
    m.prop("tube", p=["lpadL", "lpadR"], r=5, c="pad")
    lever(m, (hip[0] - 4, hip[1] + 4, 24), "lpadR", "lpv", r=2.4)
    lift(m, a, b)
