"""Primeiros 16 exercícios, cobrindo os padrões principais."""
from kit import *


@ex("_corpo", cam=90)
def _(m):
    """Boneco parado para o mapa muscular (de frente e de costas)."""
    p = standing(**arms({"sh": 0, "abd": 14, "el": 6}), **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13}))
    m.timeline(p, hold(p, 1.0))


@ex("supino-reto-barra", cam=35)
def _(m):
    bench(m, -78, 42, 44)
    base = {"hip": (22, 56), "lean": -90, "head": 0, **legs({"ankle": (60, STAND_ANKLE_Y), "foot": 0, "w": 24})}
    top = merge(base, **arms({"hand": (-25, 113), "w": 28}))
    bot = merge(base, **arms({"hand": (-13, 77), "w": 28}))
    barbell(m)
    lift(m, top, bot, concentric_first=False)


@ex("supino-inclinado-halter")
def _(m):
    lean, hip = -60, (14, 54)
    T, A, R = torso_frame({"lean": lean})
    back0 = add(hip, A, -12.5)
    slab(m, add(back0, T, -6), add(back0, T, 70), t=8, z="back")
    slab(m, (-6, 42, 0), (34, 42, 0), t=8, z="back")
    tube(m, [(10, 38, 0), (10, 1.5, 0)], z="back")
    tube(m, [add(back0, T, 40), (-30, 1.5, 0)], z="back")
    sh, *_ = sh_of({"hip": hip, "lean": lean})
    base = {"hip": hip, "lean": lean, "head": -10, **legs({"ankle": (58, STAND_ANKLE_Y), "foot": 0, "w": 24})}
    top = merge(base, **arms({"hand": (sh[0] + 6, sh[1] + 56), "w": 12}))
    bot = merge(base, **arms({"hand": (sh[0] + 10, sh[1] + 8), "w": 30}))
    dumbbell(m, "R"); dumbbell(m, "L")
    lift(m, top, bot, concentric_first=False)


@ex("agachamento-livre", cam=35)
def _(m):
    def bar(P):
        return add(P["sh"], anterior(P), -9)
    barbell(m, center=bar, axis=lambda P: sub(P["shR"], P["shL"]))
    def pose(hip, lean, head):
        p = standing(hip=hip, lean=lean, head=head, **legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 15, "toeout": 18, "pole": (0, 1, 0.2)}))
        sh, T, A, R = sh_of(p)
        h = add(sh, A, -7)
        return merge(p, **arms({"hand": (h[0], h[1]), "w": 32, "pole": (-1, -0.6, 0.2)}))
    top = pose((-3, STAND_HIP_Y - 0.8), 8, 0)
    bot = pose((-30, 46), 42, -12)
    lift(m, top, bot, concentric_first=False)


@ex("levantamento-terra", cam=35)
def _(m):
    barbell(m)
    ft = legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 13})
    bot = standing(hip=(-22, 54), lean=60, head=-25, **ft, **arms({"hand": (5, 23), "w": 22}))
    midp = standing(hip=(-19, 71), lean=36, head=-12, **ft, **arms({"hand": (5, 54), "w": 22}))
    top = standing(hip=(-3, STAND_HIP_Y - 0.6), lean=-2, **ft, **arms({"hand": (2, 86), "w": 22}))
    m.timeline(bot, (midp, 0.55, "in"), (top, 0.55, "out"), hold(top, 0.5), (midp, 1.0, "io"), (bot, 1.0, "io"), hold(bot, 0.5))


@ex("rosca-direta", cam=35)
def _(m):
    barbell(m, plate=16)
    bot = standing(head=-6, **arms({"sh": 4, "abd": 6, "el": 8}))
    top = standing(head=-6, **arms({"sh": 14, "abd": 6, "el": 142}))
    lift(m, bot, top)


@ex("remada-curvada", cam=35)
def _(m):
    barbell(m)
    lean = 58
    base = standing(hip=(-18, 80), lean=lean, head=-30)
    bot = merge(base, **arms({"sh": lean, "abd": 10, "el": 0}))
    top = merge(base, **arms({"sh": -18, "abd": 22, "el": 100}))
    lift(m, bot, top)


@ex("puxada-frente", cam=-90)
def _(m):
    slab(m, (-22, 46, 0), (20, 46, 0), t=8, w=34, z="back")
    tube(m, [(-34, 1.5, 0), (-34, 206, 0), (6, 206, 0)], r=2.6, z="back")
    tube(m, [(0, 42, 0), (0, 1.5, 0)], z="back")
    base = {"hip": (0, 58), "lean": -10, "head": 8, **legs({"ankle": (46, STAND_ANKLE_Y), "foot": 0, "w": 14})}
    kn = solve(merge(base, **arms({"sh": 0})))["knR"]
    tube(m, [(kn[0] - 6, kn[1] + 12, -22), (kn[0] - 6, kn[1] + 12, 22)], r=5, c="pad")
    sh, *_ = sh_of(base)
    top = merge(base, **arms({"hand": (sh[0] + 9, sh[1] + 54), "w": 38, "pole": (-0.3, -0.2, 1)}))
    bot = merge(base, **arms({"hand": (sh[0] + 13, sh[1] + 4), "w": 36, "pole": (-1, -0.3, 0.6)}))
    m.extra("bc", lambda P: mid(P["haL"], P["haR"]))
    cable(m, (6, 200, 0), to="bc")
    m.prop("tube", p=["haL", "haR"], r=1.4, c="steel")
    lift(m, top, bot)


@ex("elevacao-lateral", cam=90)
def _(m):
    bot = standing(**arms({"sh": 6, "abd": 10, "el": 10}))
    top = standing(**arms({"sh": 10, "abd": 86, "el": 14}))
    dumbbell(m, "R", grip="fwd"); dumbbell(m, "L", grip="fwd")
    lift(m, bot, top)


@ex("leg-press")
def _(m):
    hip, lean = (0, 40), -62
    T, A, R = torso_frame({"lean": lean})
    back0 = add(hip, A, -12)
    slab(m, add(back0, T, -4), add(back0, T, 64), t=9, w=40, z="back")
    slab(m, back0, add(add(back0, A, 4), (1, 0, 0), 30), t=9, w=40, z="back")
    tube(m, [(-46, 1.5, 0), (130, 1.5, 0)], r=2.6, z="back")
    tube(m, [add(back0, T, 20), (-30, 1.5, 0)], z="back")
    rail = dir2(45)
    a_bot = (32, 58)
    a_top = add(a_bot, rail, 42)
    r0 = add(add(a_bot, rail, L["sole"] + 14), dir2(135), -10)
    c = r0[1] - r0[0]
    for zz in (-24, 24):
        tube(m, [(18 - c, 18, zz), (125 - c, 125, zz)], r=3, z="back")
        tube(m, [(18 - c, 18, zz), (18 - c, 1.5, zz)], z="back")
    base = {"hip": hip, "lean": lean, "head": -14, **arms({"sh": 28, "abd": 12, "el": 40})}
    lg = lambda a: legs({"ankle": a, "foot": 135, "w": 14, "toeout": 10})
    bot = merge(base, **lg(a_bot)); top = merge(base, **lg((a_top[0], a_top[1])))
    m.extra("pf1", lambda P: add(add(mid(P["anR"], P["anL"]), rail, L["sole"] + 3), dir2(135), 8))
    m.extra("pf2", lambda P: add(add(mid(P["anR"], P["anL"]), rail, L["sole"] + 3), dir2(135), -30))
    m.prop("slab", a="pf1", b="pf2", t=4, w=56, c="steel")
    lift(m, top, bot, concentric_first=False)


@ex("cadeira-extensora")
def _(m):
    hip, lean = (0, 62), -12
    T, A, R = torso_frame({"lean": lean})
    slab(m, (-12, 50, 0), (40, 50, 0), t=8, w=38, z="back")
    slab(m, (-14, 56, 0), add((-14, 56), T, 52), t=8, w=38, z="back")
    tube(m, [(10, 45, 0), (10, 1.5, 0)], z="back")
    base = {"hip": hip, "lean": lean, "head": 4, **arms({"sh": 22, "abd": 18, "el": 30})}
    bot = merge(base, **legs({"hip": 78, "knee": 92, "pf": 10}))
    top = merge(base, **legs({"hip": 78, "knee": 8, "pf": 10}))
    piv = solve(bot)["knR"]
    m.fix("pivR", add(piv, (0, 0, 8)))
    def roll(P):
        kn, an = mid(P["knR"], P["knL"]), mid(P["anR"], P["anL"])
        a = norm(sub(mid(P["asR"], P["asL"]), kn))
        return add(mid(kn, an, 0.86), a, 9.5)
    m.extra("roll", roll)
    m.extra("rollR", lambda P: add(P["roll"], (0, 0, 22)))
    m.extra("rollL", lambda P: add(P["roll"], (0, 0, -22)))
    m.prop("tube", p=["pivR", "rollR"], r=2, c="steel")
    m.prop("tube", p=["rollL", "rollR"], r=5, c="pad")
    lift(m, bot, top, top=0.6)


@ex("triceps-corda")
def _(m):
    tube(m, [(42, 1.5, 0), (42, 205, 0)], r=3, z="back")
    base = standing(lean=14, hip=(-6, STAND_HIP_Y - 1.5), head=-6)
    top = merge(base, **arms({"sh": 18, "abd": 4, "el": 112}))
    bot = merge(base, **arms({"sh": 14, "abd": 10, "el": 4}))
    m.extra("rope", lambda P: add(mid(P["haR"], P["haL"]), (0, 14, 0)))
    cable(m, (36, 198, 0), to="rope")
    m.prop("tube", p=["haR", "rope", "haL"], r=1.2, c="steel")
    lift(m, top, bot, top=0.5)


@ex("stiff", cam=35)
def _(m):
    barbell(m)
    ft = legs({"ankle": (0, STAND_ANKLE_Y), "foot": 0, "w": 12})
    top = standing(hip=(-3, STAND_HIP_Y - 1.5), lean=0, **ft, **arms({"sh": 4, "abd": 4, "el": 2}))
    bot = standing(hip=(-20, 86), lean=74, head=-22, **ft, **arms({"sh": 74, "abd": 4, "el": 2}))
    lift(m, top, bot, concentric_first=False, down=2.2, up=1.2)


@ex("desenvolvimento-halter", cam=90)
def _(m):
    lean, hip = -6, (0, 58)
    T, A, R = torso_frame({"lean": lean})
    slab(m, (-18, 46, 0), (22, 46, 0), t=8, w=34, z="back")
    slab(m, (-15, 52, 0), add((-15, 52), T, 62), t=8, w=34, z="back")
    tube(m, [(0, 42, 0), (0, 1.5, 0)], z="back")
    sh, *_ = sh_of({"hip": hip, "lean": lean})
    base = {"hip": hip, "lean": lean, "head": 0, **legs({"ankle": (44, STAND_ANKLE_Y), "foot": 0, "w": 22})}
    bot = merge(base, **arms({"hand": (sh[0] + 6, sh[1] + 10), "w": 38, "pole": (-1, 0, 0.6)}))
    top = merge(base, **arms({"hand": (sh[0] + 3, sh[1] + 56), "w": 22, "pole": (-1, 0, 1)}))
    dumbbell(m, "R"); dumbbell(m, "L")
    lift(m, bot, top)


@ex("elevacao-pelvica")
def _(m):
    bench(m, -70, 4, 46, w=60)
    shp = (-4, 54)
    base = {"shAt": shp, "head": 30, **legs({"ankle": (74, STAND_ANKLE_Y), "foot": 0, "w": 18})}
    def pose(lean):
        p = merge(base, lean=lean)
        T, A, R = torso_frame(p)
        hip = add(shp, T, -L["torso"])
        h = add(add(hip, A, 13), T, 4)
        return merge(p, **arms({"hand": (h[0], h[1]), "w": 30, "pole": (0.3, 1, 1)}))
    bot, top = pose(-52), pose(-92)
    barbell(m, center=lambda P: add(P["hip"], anterior(P), 15), axis=lambda P: sub(P["hpR"], P["hpL"]))
    lift(m, bot, top, top=0.7)


@ex("mesa-flexora")
def _(m):
    bench(m, -62, 70, 50, w=36)
    base = {"hip": (0, 61), "lean": 90, "head": 30, **arms({"sh": 150, "abd": 25, "el": 60})}
    bot = merge(base, **legs({"hip": 4, "knee": 4, "pf": 20}))
    top = merge(base, **legs({"hip": 4, "knee": 112, "pf": 20}))
    piv = solve(bot)["knR"]
    m.fix("pivR", add(piv, (0, 0, 10)))
    def roll(P):
        kn, an = mid(P["knR"], P["knL"]), mid(P["anR"], P["anL"])
        a = norm(sub(mid(P["asR"], P["asL"]), kn))
        return add(mid(kn, an, 0.88), a, -9)
    m.extra("roll", roll)
    m.extra("rollR", lambda P: add(P["roll"], (0, 0, 20)))
    m.extra("rollL", lambda P: add(P["roll"], (0, 0, -20)))
    m.prop("tube", p=["pivR", "rollR"], r=2, c="steel")
    m.prop("tube", p=["rollL", "rollR"], r=5, c="pad")
    lift(m, bot, top, top=0.5)


@ex("panturrilha-pe")
def _(m):
    step = 14
    slab(m, (-8, step / 2, 0), (30, step / 2, 0), t=step, w=60, c="frame", z="back")
    tube(m, [(-40, 1.5, 0), (-40, 190, 0)], r=3, z="back")
    toe = (24, step + 0.5)
    def pose_for(fa):
        ft = legs({"toe": toe, "foot": fa, "w": 11, "toeout": 4})
        an = add(add((toe[0], toe[1], 0), dir2(fa - 90), -L["sole"] * 0.55), dir2(fa), -L["toe"])
        hip = add(an, (-2.5, L["thigh"] + L["shin"] - 0.8, 0))
        p = {"hip": (hip[0], hip[1]), "lean": 2, "head": 0, **ft}
        sh, *_ = sh_of(p)
        return merge(p, **arms({"hand": (sh[0] + 5, sh[1] + 10), "w": 26, "pole": (-1, -0.4, 0.5)}))
    bot, top = pose_for(24), pose_for(-38)
    m.fix("twt", (-40, 176, 0))
    m.extra("pd", lambda P: add(P["sh"], (-1, 6, 0)))
    m.extra("pdR", lambda P: add(P["shR"], (-1, 6, 0)))
    m.extra("pdL", lambda P: add(P["shL"], (-1, 6, 0)))
    m.prop("tube", p=["twt", "pd"], r=2.4, c="steel")
    m.prop("tube", p=["pdL", "pdR"], r=5.5, c="pad")
    lift(m, bot, top, top=0.6, bottom=0.6, up=0.9, down=1.6)
