"""Abdômen, cardio e exercícios funcionais/olímpicos."""
from kit import *

A0 = STAND_ANKLE_Y


def loop(m, keys, d, kind="lin"):
    """Sequência aberta que recomeça do primeiro quadro (o último deve ser igual ao primeiro)."""
    m.timeline(keys[0], *[(k, d, kind) for k in keys[1:]])
    return m


def mirror(p):
    q = dict(p)
    q["legR"], q["legL"] = p["legL"], p["legR"]
    q["armR"], q["armL"] = p["armL"], p["armR"]
    if "twist" in p:
        q["twist"] = -p["twist"]
    return q


# ---------- abdômen deitado ----------

def supine(lean=-90, hip=(0, 11), knees=True, **kw):
    lg = legs({"ankle": (hip[0] + 40, A0), "foot": 0, "w": 13, "pole": (0, 1, 0.1)}) if knees else legs({"hip": 0, "knee": 0, "pf": 30})
    return merge({"hip": hip, "lean": lean, "head": 0, **lg}, **kw)


HEAD_HANDS = arms({"sh": 150, "abd": 55, "el": 140})


@ex("abdominal-supra", cam=35)
def _(m):
    # enrola a coluna (ombros sobem), com a lombar quase parada no chão
    a, b = supine(**HEAD_HANDS), supine(lean=-84, spine=44, head=12, **HEAD_HANDS)
    lift(m, a, b, top=0.5, up=0.8, down=1.4)


@ex("abdominal-anilha", cam=35)
def _(m):
    def pose(lean, spine):
        p = supine(lean=lean, spine=spine, head=12 if spine else 0)
        sh, T, A, R = sh_of(p)
        h = add(add(sh, A, 12), T, -10)
        return merge(p, **arms({"hand": (h[0], h[1]), "w": 8, "pole": (-0.3, 0.2, 1)}))
    plate_at(m, "abp", lambda P: add(mid(P["haR"], P["haL"]), anterior(P), 2), lambda P: anterior(P), r=14)
    lift(m, pose(-90, 0), pose(-84, 44), top=0.5, up=0.8, down=1.4)


@ex("abdominal-obliquo", cam=35)
def _(m):
    a = supine(**HEAD_HANDS)
    b = supine(lean=-84, spine=38, twist=-28, head=12, **HEAD_HANDS)
    m.timeline(a, (b, 0.9, "io"), hold(b, 0.4), (a, 1.3, "io"), hold(a, 0.2),
               (mirror(b), 0.9, "io"), hold(mirror(b), 0.4), (a, 1.3, "io"), hold(a, 0.2))


@ex("abdominal-declinado", cam=0)
def _(m):
    lean0 = -110
    hip = (10, 60)
    T, A, R = torso_frame({"lean": lean0})
    b0 = add(hip, A, -12.5)
    slab(m, add(b0, T, -30), add(b0, T, 56), t=8, w=30, z="back")
    tube(m, [add(b0, T, 30), (-30, 1.5, 0)], z="back")
    tube(m, [add(b0, T, -20), (60, 1.5, 0)], z="back")
    tube(m, [(56, 62, -18), (56, 62, 18)], r=5, c="pad", z="back")
    lg = legs({"ankle": (52, 70), "foot": 20, "w": 12, "pole": (0, 1, 0)})
    a = {"hip": hip, "lean": lean0, "head": 0, **lg, **arms({"sh": 160, "abd": 40, "el": 135})}
    b = merge(a, lean=-52, spine=42, head=12)   # sobe enrolando a coluna, não só dobrando o quadril
    lift(m, a, b, up=1.0, down=2.0)


@ex("abdominal-infra", cam=35)
def _(m):
    base = supine(knees=False, **arms({"hand": (10, 2), "w": 24, "pole": (0, -1, 0.3)}))
    base["armR"] = {"sh": 0, "abd": 20, "el": 0}; base["armL"] = {"sh": 0, "abd": 20, "el": 0}
    a = merge(base, **legs({"hip": 4, "knee": 2, "pf": 30}))
    b = merge(base, **legs({"hip": 88, "knee": 4, "pf": 30}))
    lift(m, a, b, top=0.4)


@ex("abdominal-remador", cam=0)
def _(m):
    a = supine(knees=False, **arms({"sh": 175, "abd": 10, "el": 4}), **legs({"hip": 4, "knee": 2, "pf": 30}))   # calcanhar encostado, sem entrar no chão
    b = merge(supine(knees=False, lean=-30, head=10), hip=(0, 11), **arms({"sh": 80, "abd": 12, "el": 4}),  # pés no ar no fim
              **legs({"hip": 118, "knee": 120, "pf": 20}))
    lift(m, a, b, top=0.3, up=0.9, down=1.3)


@ex("abdominal-bicicleta", cam=35)
def _(m):
    base = supine(lean=-64, head=10, **HEAD_HANDS)
    r = merge(base, twist=-30, legR={"hip": 100, "knee": 100, "pf": 20}, legL={"hip": 40, "knee": 8, "pf": 20})
    loop(m, [r, mirror(r), r], 1.0, "io")


@ex("dead-bug", cam=35)
def _(m):
    base = supine(knees=False, **arms({"sh": 90, "abd": 6, "el": 4}), **legs({"hip": 90, "knee": 90, "pf": 20}))
    r = merge(base, armR={"sh": 170, "abd": 6, "el": 4}, legL={"hip": 20, "knee": 4, "pf": 20})
    m.timeline(base, (r, 1.2, "io"), hold(r, 0.4), (base, 1.2, "io"), hold(base, 0.2),
               (mirror(r), 1.2, "io"), hold(mirror(r), 0.4), (base, 1.2, "io"), hold(base, 0.2))


# ---------- pranchas e apoios ----------

def plank_body(sh_y, hand_x=None, ank=(0, 18), foot=-95):
    Ll = L["thigh"] + L["shin"] - 0.6
    s = (sh_y - ank[1]) / (Ll + L["torso"])
    phi = math.degrees(math.asin(max(-0.95, min(0.95, s))))
    hip = add(ank, dir2(phi), Ll)
    return {"hip": (hip[0], hip[1]), "lean": 90 - phi, "head": 15, **legs({"ankle": ank, "foot": foot, "w": 9})}


@ex("prancha", cam=35)
def _(m):
    p = plank_body(34)
    sh, *_ = sh_of(p)
    p = merge(p, **arms({"hand": (sh[0] + 26, 3), "w": 12, "pole": (0, 1, 0.1)}))
    q = merge(p, hip=(p["hip"][0], p["hip"][1] + 1.5))
    m.timeline(p, (q, 1.5, "io"), (p, 1.5, "io"))


@ex("prancha-lateral", cam=90)
def _(m):
    def pose(roll, hy):
        return {"hip": (0, hy, 0), "lean": 0, "roll": roll, "head": 0,
                "legR": {"hip": 0, "abd": 2, "knee": 0, "pf": 10}, "legL": {"hip": 0, "abd": 0, "knee": 0, "pf": 10},
                "armR": {"sh": 0, "abd": 10, "el": 60}, "armL": {"sh": 0, "abd": 92, "el": 90, "rot": 90}}
    a, b = pose(76, 32), pose(80, 27)
    m.timeline(a, (b, 1.6, "io"), (a, 1.6, "io"))


@ex("mountain-climber", cam=35)
def _(m):
    m.fps = 30   # ciclo rápido: a 10 quadros/s a perna nunca chegava a esticar
    p = plank_body(61, ank=(0, 18), foot=-85)   # na ponta dos pés, tornozelo perto do neutro
    sh, *_ = sh_of(p)
    p = merge(p, **arms({"hand": (sh[0], 4), "w": 22, "pole": (-1, 0, 0.3)}))
    up = {"ankle": (p["hip"][0] - 18, 24), "foot": -105, "w": 9, "pole": (0, 1, 0)}
    r = dict(p, legR=up)
    loop(m, [r, dict(p, legL=up), r], 0.35, "io")


@ex("abdominal-trx", cam=0)
def _(m):
    """Canivete no TRX: prancha alta com os pés nas alças; os joelhos vêm até o peito e voltam."""
    hand = (0, 3)
    shp = (0, 60)
    def pose(lean, ank, knee_pole):
        return {"shAt": shp, "lean": lean, "head": 10, **arms({"hand": hand, "w": 20, "pole": (-1, 0, 0.3)}),
                **legs({"ankle": ank, "foot": -100, "w": 9, "pole": knee_pole})}
    T = norm((135, 16, 0))
    lean0 = math.degrees(math.atan2(T[0], T[1]))
    ank0 = add(shp, T, -(L["torso"] + L["thigh"] + L["shin"] - 2))
    a = pose(lean0, (ank0[0], ank0[1]), (0, 1, 0))
    b = pose(122, (-50, 50), (0.85, -0.53, 0))
    m.fix("trxA", (ank0[0] + 20, 215, 0))
    m.prop("tube", p=["trxA", "anR"], r=0.8, c="cable"); m.prop("tube", p=["trxA", "anL"], r=0.8, c="cable")
    lift(m, a, b, top=0.4)


@ex("roda-abdominal", cam=0)
def _(m):
    kn = (0, 5)
    an = (-40, 7)
    def pose(hip, lean, hand_x):
        return {"hip": hip, "lean": lean, "head": 10, **legs({"ankle": an, "foot": 175, "w": 11, "pole": (0, 1, 0)}),
                **arms({"hand": (hand_x, 9), "w": 14, "pole": (-1, -0.5, 0.2)})}
    a = pose((4, 49), 62, 44)
    b = pose((26, 38), 80, 96)
    m.extra("rd", lambda P: mid(P["haR"], P["haL"]))
    m.prop("ball", at="rd", r=9, c="steel")
    lift(m, a, b, concentric_first=False, up=1.2, down=1.8)


@ex("abdominal-polia", cam=0)
def _(m):
    an = (-40, 7)
    tower(m, 40)
    def pose(hip, lean, spine=0):
        return {"hip": hip, "lean": lean, "spine": spine, "head": -10,
                **legs({"ankle": an, "foot": 175, "w": 13, "pole": (0, 1, 0)}), **arms({"sh": 160, "abd": 25, "el": 140})}
    # quadril quase parado: quem desce é a coluna enrolando (abdominal), não o tronco inteiro
    a, b = pose((-2, 50), 16), pose((-4, 49), 26, 58)
    m.extra("apc", lambda P: mid(P["haR"], P["haL"]))
    cable(m, (36, 200, 0), to="apc")
    lift(m, a, b, top=0.5)


@ex("abdominal-maquina", cam=35)
def _(m):
    hip = (0, 58)
    seat(m, hip, -4, back_len=50)
    base = seated(hip=hip, lean=-4, **arms({"sh": 160, "abd": 25, "el": 135}))
    a, b = base, merge(base, lean=4, spine=42, head=-6)
    m.extra("amp", lambda P: add(P["sh"], anterior(P), 10))
    m.extra("ampR", lambda P: add(P["amp"], (0, 0, 20))); m.extra("ampL", lambda P: add(P["amp"], (0, 0, -20)))
    m.prop("tube", p=["ampL", "ampR"], r=4.5, c="pad")
    lever(m, (hip[0] - 10, hip[1] + 6, 26), "ampR", "amv", r=2.4)
    lift(m, a, b, top=0.5)


def hang(m, bar_y=225):
    tube(m, [(0, bar_y, -60), (0, bar_y, 60)], r=1.6, c="steel")
    for zz in (-60, 60):
        tube(m, [(0, bar_y, zz), (0, 1.5, zz)], r=2.4, z="back")
    return {"shAt": (-2, bar_y - 57), "lean": 0, "head": 0, **arms({"hand": (0, bar_y), "w": 26, "pole": (-1, 0, 0.5)})}


@ex("elevacao-pernas-barra", cam=0)
def _(m):
    base = hang(m)
    a = merge(base, **legs({"hip": 2, "knee": 4, "pf": 30}))
    b = merge(base, lean=-12, **legs({"hip": 100, "knee": 6, "pf": 30}))
    lift(m, a, b, top=0.4, up=1.2, down=2.0)


@ex("elevacao-joelhos-paralela", cam=35)
def _(m):
    shp = (0, 150)
    for zz in (-26, 26):
        tube(m, [(-8, shp[1] - 22, zz), (30, shp[1] - 22, zz)], r=4, c="pad", z="back")
    slab(m, (-16, shp[1] - 70, 0), (-16, shp[1] + 6, 0), t=8, w=36, z="back")
    tube(m, [(-20, 1.5, 0), (-20, shp[1] - 30, 0)], r=2.6, z="back")
    base = {"shAt": shp, "lean": 0, "head": 0, **arms({"hand": (30, shp[1] - 18), "w": 24, "pole": (-1, -0.3, 0.2)})}
    a = merge(base, **legs({"hip": 4, "knee": 6, "pf": 30}))
    b = merge(base, **legs({"hip": 105, "knee": 110, "pf": 20}))
    lift(m, a, b, top=0.4)


@ex("elevacao-pernas-paralela", cam=35)
def _(m):
    shp = (0, 150)
    for zz in (-26, 26):
        tube(m, [(-8, shp[1] - 22, zz), (30, shp[1] - 22, zz)], r=4, c="pad", z="back")
    slab(m, (-16, shp[1] - 70, 0), (-16, shp[1] + 6, 0), t=8, w=36, z="back")
    tube(m, [(-20, 1.5, 0), (-20, shp[1] - 30, 0)], r=2.6, z="back")
    base = {"shAt": shp, "lean": 0, "head": 0, **arms({"hand": (30, shp[1] - 18), "w": 24, "pole": (-1, -0.3, 0.2)})}
    a = merge(base, **legs({"hip": 4, "knee": 4, "pf": 30}))
    b = merge(base, lean=-6, **legs({"hip": 92, "knee": 8, "pf": 25}))
    lift(m, a, b, top=0.4)


@ex("pallof-press", cam=90)
def _(m):
    base = standing(hip=(-6, STAND_HIP_Y - 3), lean=4, **legs({"ankle": (0, A0), "foot": 0, "w": 20, "toeout": 10}))
    sh, *_ = sh_of(base)
    tower(m, 0, z=-110)
    m.extra("plc", lambda P: mid(P["haR"], P["haL"]))
    cable(m, (0, sh[1] - 16, -106), to="plc")
    a = merge(base, **arms({"hand": (sh[0] + 14, sh[1] - 18, 0), "pole": (-1, -0.5, 0.5)}))
    b = merge(base, **arms({"hand": (sh[0] + 52, sh[1] - 12, 0), "pole": (-1, -0.3, 0.5)}))
    lift(m, a, b, top=1.0, bottom=0.5)


@ex("rotacao-polia", cam=90)
def _(m):
    base = standing(hip=(-4, STAND_HIP_Y - 5), lean=4, **legs({"ankle": (0, A0), "foot": 0, "w": 22, "toeout": 15, "pole": (0, 1, 0.2)}))
    tower(m, 10, z=100)
    m.extra("rpc", lambda P: mid(P["haR"], P["haL"]))
    cable(m, (10, 190, 96), to="rpc")
    a = merge(base, twist=40, **arms({"hand": (24, 168, 46), "pole": (-0.5, -0.5, 0.5)}))
    b = merge(base, twist=-40, **arms({"hand": (30, 78, -40), "pole": (-0.5, -0.5, 0.5)}))
    lift(m, a, b, top=0.3)


@ex("russian-twist", cam=35)
def _(m):
    base = {"hip": (0, 11), "lean": -40, "head": 0, **legs({"ankle": (40, 18), "foot": 0, "w": 9, "pole": (0, 1, 0.1)}),
            **arms({"sh": 55, "abd": -16, "el": 50})}
    r = merge(base, twist=-42)
    plate_at(m, "rtp", lambda P: mid(P["haR"], P["haL"]), lambda P: sub(P["sh"], P["hip"]), r=12)
    loop(m, [r, mirror(r), r], 0.9, "io")


@ex("vacuo", cam=35)
def _(m):
    a = standing(**arms({"hand": (-2, 98), "w": 26, "pole": (-1, 0, 0.6)}))
    b = merge(a, shrug=1.5, lean=-2)
    m.timeline(a, (b, 1.0, "io"), hold(b, 2.0), (a, 1.0, "io"), hold(a, 0.6))


# ---------- cardio ----------

def treadmill(m):
    slab(m, (-60, 8, 0), (70, 8, 0), t=12, w=60, c="frame", z="back")
    for zz in (-34, 34):
        tube(m, [(64, 8, zz), (74, 115, zz), (30, 115, zz)], r=2.4, z="back")


def walk(m, run=False, mill=False, period=None, lean=0):
    base = standing(lean=lean)
    if mill:
        treadmill(m)
        base = dict(base, floor=14)
    keys = gait(base, run=run)
    if run:
        keys = [merge(k, head=-4) for k in keys]
    gait_loop(m, keys, period or (0.72 if run else 1.1))


ex("caminhada", cam=0)(lambda m: walk(m))
ex("esteira", cam=35)(lambda m: walk(m, mill=True))
ex("corrida", cam=0)(lambda m: walk(m, run=True))
ex("hiit-esteira", cam=35)(lambda m: walk(m, run=True, mill=True, period=0.65))


def pedal_keys(base, crank, r=17, w=12):
    keys = []
    for k in range(5):
        ang = math.radians(90 * k)
        pr = (crank[0] + r * math.cos(ang), crank[1] + r * math.sin(ang))
        pl = (crank[0] - r * math.cos(ang), crank[1] - r * math.sin(ang))
        keys.append(merge(base, legR={"ankle": pr, "foot": -8, "w": w, "pole": (0, 1, 0.1)},
                          legL={"ankle": pl, "foot": -8, "w": w, "pole": (0, 1, 0.1)}))
    return keys


def bike(m, kind="bike"):
    hip = (-10, 96)
    crank = (22, 34)
    lean = {"bike": 22, "spin": 48, "air": 18}[kind]
    tube(m, [(hip[0] - 4, hip[1] - 10, 0), (crank[0], crank[1], 0), (crank[0] + 30, 2, 0)], r=3, z="back")
    tube(m, [(-30, 1.5, 0), (70, 1.5, 0)], r=3, z="back")
    tube(m, [(crank[0], crank[1], 0), (62, 112 if kind != "spin" else 100, 0)], r=3, z="back")
    slab(m, (hip[0] - 14, hip[1] - 9, 0), (hip[0] + 10, hip[1] - 9, 0), t=5, w=20, c="pad", z="back")
    m.prop("disc", at=m.fix("crk", (crank[0], crank[1], 0)), n=None, r=9, hub=2, c="steel")
    base = {"hip": hip, "lean": lean, "head": -lean * 0.4}
    sh, *_ = sh_of(base)
    hx, hy = (62, 112) if kind != "spin" else (64, 100)
    base = merge(base, **arms({"hand": (hx, hy), "w": 20, "pole": (-1, -0.5, 0.4)}))
    keys = pedal_keys(base, crank)
    if kind == "air":
        for i, k in enumerate(keys):
            d = 14 * math.cos(math.radians(90 * i))
            k["armR"] = {"hand": (hx + d, hy + 4), "w": 22, "pole": (-1, -0.5, 0.4)}
            k["armL"] = {"hand": (hx - d, hy + 4), "w": 22, "pole": (-1, -0.5, 0.4)}
            tube(m, [(crank[0] + 10, crank[1] + 10, 0), (hx, hy + 30, 0)], r=1, z="back") if i == 0 else None
        m.extra("ahR", lambda P: P["haR"]); m.extra("ahL", lambda P: P["haL"])
        m.fix("apv", (crank[0] + 14, crank[1] + 20, 0))
        m.prop("tube", p=["apv", "ahR"], r=1.8, c="steel"); m.prop("tube", p=["apv", "ahL"], r=1.8, c="steel")
        m.prop("disc", at=m.fix("fan", (crank[0] + 46, 40, 0)), n=None, r=26, hub=4, c="frame")
    loop(m, keys, 0.22 if kind != "bike" else 0.25)


ex("bicicleta", cam=0)(lambda m: bike(m, "bike"))
ex("spinning", cam=0)(lambda m: bike(m, "spin"))
ex("bike-air", cam=0)(lambda m: bike(m, "air"))


def elliptical(m, kind="eliptico"):
    lift_ = 20
    tube(m, [(-50, 1.5, 0), (70, 1.5, 0)], r=3, z="back")
    tube(m, [(60, 1.5, 0), (60, 130, 0)], r=3, z="back")
    base = standing(hip=(-4, STAND_HIP_Y + lift_ + 2), lean=6)
    keys = []
    for k in range(5):
        ang = math.radians(90 * k)
        ax, ay = (24 if kind == "eliptico" else 30), (8 if kind == "eliptico" else 12)
        pr = (ax * math.cos(ang), lift_ + A0 + ay * math.sin(ang))
        pl = (-ax * math.cos(ang), lift_ + A0 - ay * math.sin(ang))
        d = 12 * math.cos(ang)
        keys.append(merge(base, legR={"ankle": pr, "foot": 0, "w": 13}, legL={"ankle": pl, "foot": 0, "w": 13},
                          armR={"hand": (30 - d, 130), "w": 24, "pole": (-1, -0.4, 0.4)},
                          armL={"hand": (30 + d, 130), "w": 24, "pole": (-1, -0.4, 0.4)}))
    for s in ("R", "L"):
        m.fix("ep" + s, (60, 40, 30 if s == "R" else -30))
        m.prop("tube", p=["ep" + s, "ha" + s], r=1.8, c="steel")
        m.extra("ef" + s, (lambda s: lambda P: add(mid(P["he" + s], P["to" + s]), (0, -4, 0)))(s))
        m.prop("tube", p=["ep" + s, "ef" + s], r=1.8, c="steel")
    loop(m, keys, 0.3)


ex("eliptico", cam=35)(lambda m: elliptical(m))
ex("transport", cam=35)(lambda m: elliptical(m, "transport"))


@ex("escada", cam=35)
def _(m):
    tube(m, [(50, 1.5, 0), (50, 130, 0)], r=3, z="back")
    for zz in (-30, 30):
        tube(m, [(50, 120, zz), (10, 120, zz)], r=2.4, z="back")
    base = standing(lean=10, hip=(-2, STAND_HIP_Y + 18), **arms({"hand": (16, 120), "w": 30, "pole": (-1, -0.5, 0.4)}))
    up, dn = {"ankle": (8, 40), "foot": 0, "w": 12, "pole": (0, 1, 0.1)}, {"ankle": (0, 18), "foot": 0, "w": 12}
    a = merge(base, legR=up, legL=dn)
    b = merge(base, legR=dn, legL=up)
    m.extra("stpR", lambda P: add(P["toR"], (2, -2, 0))); m.extra("sthR", lambda P: add(P["heR"], (-2, -2, 0)))
    m.extra("stpL", lambda P: add(P["toL"], (2, -2, 0))); m.extra("sthL", lambda P: add(P["heL"], (-2, -2, 0)))
    m.prop("slab", a="sthR", b="stpR", t=3, w=14, c="steel"); m.prop("slab", a="sthL", b="stpL", t=3, w=14, c="steel")
    loop(m, [a, b, a], 0.55, "io")


@ex("corda", cam=35)
def _(m):
    base = standing(**arms({"sh": 6, "abd": 28, "el": 50}))
    keys = []
    for i, k in enumerate((0, 90, 180, 270, 360)):
        air = i in (2,)
        p = merge(base, k=k)
        if air:
            p = merge(p, hip=(p["hip"][0], p["hip"][1] + 7), **legs({"ankle": (0, A0 + 7), "foot": -25, "w": 11}))
        keys.append(p)
    def rope(P):
        c = mid(P["haR"], P["haL"])
        a = math.radians(P["_k"][0])
        r = 95
        return (c[0] + r * 0.5 * math.sin(a), c[1] - r * math.cos(a) * 0.95 + 4, c[2])
    m.extra("rope", rope)
    m.prop("tube", p=["haR", "rope", "haL"], r=0.7, c="band")
    loop(m, keys, 0.12)


@ex("battle-rope", cam=35)
def _(m):
    base = standing(hip=(-18, 80), lean=24, head=-8, **legs({"ankle": (0, A0), "foot": 0, "w": 22, "toeout": 15, "pole": (0, 1, 0.2)}))
    r = merge(base, armR={"sh": 70, "abd": 10, "el": 30}, armL={"sh": 25, "abd": 10, "el": 30})
    m.fix("brA", (180, 8, 0))
    for s in ("R", "L"):
        m.extra("bm" + s, (lambda s: lambda P: add(mid(P["ha" + s], P["brA"], 0.35), (0, 16 * (1 if P["ha" + s][1] < P["ha" + ("L" if s == "R" else "R")][1] else -1), 0)))(s))
        m.prop("tube", p=["ha" + s, "bm" + s, "brA"], r=1.6, c="band")
    loop(m, [r, mirror(r), r], 0.25, "io")


@ex("remo-ergometro", cam=0)
def _(m):
    tube(m, [(-90, 14, 0), (70, 14, 0)], r=3, z="back")
    slab(m, (50, 18, 0), (58, 36, 0), t=3, w=30, c="steel", z="back")
    m.prop("disc", at=m.fix("fly", (72, 40, 0)), n=None, r=18, hub=3, c="frame")
    ft = legs({"ankle": (46, 28), "foot": 70, "w": 12, "pole": (1, 0.4, 0.1)})
    catch = {"hip": (-8, 26), "lean": 28, "head": -6, **ft, **arms({"hand": (48, 50), "w": 16, "pole": (-1, -0.5, 0.4)})}
    drive = {"hip": (-58, 26), "lean": 6, "head": 0, **ft, **arms({"hand": (10, 52), "w": 16, "pole": (-1, -0.5, 0.4)})}
    finish = {"hip": (-62, 26), "lean": -22, "head": 6, **ft, **arms({"hand": (-36, 62), "w": 18, "pole": (-1, 0, 1)})}
    m.extra("rh", lambda P: mid(P["haR"], P["haL"]))
    m.prop("tube", p=["fly", "rh"], r=0.6, c="cable")
    m.prop("tube", p=["haL", "haR"], r=1.6, c="steel")
    m.extra("rs", lambda P: add(P["hip"], (0, -9, 0)))
    m.extra("rsR", lambda P: add(P["rs"], (-10, 0, 0))); m.extra("rsL", lambda P: add(P["rs"], (12, 0, 0)))
    m.prop("slab", a="rsR", b="rsL", t=4, w=26, c="pad")
    m.timeline(catch, (drive, 0.45, "in"), (finish, 0.3, "out"), hold(finish, 0.1), (drive, 0.4, "io"), (catch, 0.6, "io"))


@ex("natacao", cam=35)
def _(m):
    base = {"hip": (0, 60), "lean": 90, "head": 20}
    arm_keys = [{"sh": 178, "abd": 4, "el": 6}, {"sh": 95, "abd": 6, "el": 40}, {"sh": 10, "abd": 10, "el": 20},
                {"sh": 70, "abd": 85, "el": 95}]
    kick = [{"hip": 12, "knee": 10, "pf": 60}, {"hip": -10, "knee": 4, "pf": 60}]
    keys = []
    for i in range(5):
        j = i % 4
        p = merge(base, armR=arm_keys[j], armL=arm_keys[(j + 2) % 4],
                  legR=kick[i % 2], legL=kick[(i + 1) % 2], roll=18 if j in (0, 1) else -18)
        keys.append(p)
    loop(m, keys, 0.45)


# ---------- funcionais e olímpicos ----------

def front_rack(p, w=22):
    sh, T, A, R = sh_of(p)
    h = add(add(sh, A, 12), T, 2)
    return merge(p, **arms({"hand": (h[0], h[1]), "w": w, "pole": (-0.3, 1, 0.35)}))


def overhead(p, w=30):
    sh, T, A, R = sh_of(p)
    return merge(p, **arms({"hand": (sh[0] - 2, sh[1] + 57), "w": w, "pole": (-0.1, 1, 0.6)}))


SQ = legs({"ankle": (0, A0), "foot": 0, "w": 15, "toeout": 18, "pole": (0, 1, 0.2)})


@ex("thruster", cam=35)
def _(m):
    barbell(m)
    bot = front_rack(standing(hip=(-24, 48), lean=24, head=-8, **SQ))
    rack = front_rack(standing(hip=(-3, STAND_HIP_Y + 0.4), lean=4, **SQ))
    top = overhead(standing(hip=(-3, STAND_HIP_Y + 0.4), lean=0, **SQ))
    m.timeline(rack, (bot, 1.2, "io"), hold(bot, 0.1), (rack, 0.6, "in"), (top, 0.4, "out"), hold(top, 0.4), (rack, 0.8, "io"), hold(rack, 0.3))


@ex("wall-ball", cam=35)
def _(m):
    def chest(p):
        sh, T, A, R = sh_of(p)
        h = add(add(sh, A, 22), T, -12)
        return merge(p, **arms({"hand": (h[0], h[1]), "w": 13, "pole": (-1, -0.2, 1)}))
    bot = chest(standing(hip=(-24, 48), lean=24, head=-8, **SQ))
    st = chest(standing(hip=(-3, STAND_HIP_Y + 0.4), lean=4, **SQ))
    up = merge(standing(hip=(-3, STAND_HIP_Y + 0.4), lean=0, head=10, **SQ), **legs({"ankle": (0, A0 + 3), "foot": -20, "w": 15, "toeout": 18}),
               **arms({"sh": 160, "abd": 14, "el": 10}))
    m.extra("wb", lambda P: add(mid(P["haR"], P["haL"]), norm(sub(mid(P["haR"], P["haL"]), mid(P["elR"], P["elL"]))), 9))
    m.prop("ball", at="wb", r=11, c="plate")
    m.timeline(st, (bot, 1.0, "io"), hold(bot, 0.1), (st, 0.5, "in"), (up, 0.3, "out"), hold(up, 0.5), (st, 0.6, "io"), hold(st, 0.2))


@ex("clean", cam=35)
def _(m):
    barbell(m)
    ft = legs({"ankle": (0, A0), "foot": 0, "w": 13, "pole": (0, 1, 0.15)})
    floor = standing(hip=(-22, 54), lean=55, head=-20, **ft, **arms({"hand": (4, 23), "w": 22, "pole": (-0.3, -0.5, 0.8)}))
    knee = standing(hip=(-16, 72), lean=36, head=-10, **ft, **arms({"hand": (6, 56), "w": 22, "pole": (-0.3, -0.5, 0.8)}))
    ext = standing(hip=(-2, STAND_HIP_Y + 3), lean=-8, head=0, shrug=5,
                   **legs({"ankle": (0, A0 + 6), "foot": -30, "w": 13}), **arms({"hand": (6, 100), "w": 22, "pole": (0.3, 0.1, 1)}))
    catch = front_rack(standing(hip=(-20, 66), lean=16, head=-4, **legs({"ankle": (0, A0), "foot": 0, "w": 17, "toeout": 18, "pole": (0, 1, 0.2)})))
    stand = front_rack(standing(hip=(-3, STAND_HIP_Y + 0.4), lean=4, **ft))
    m.timeline(floor, (knee, 0.5, "in"), (ext, 0.3, "out"), (catch, 0.25, "io"), hold(catch, 0.2), (stand, 0.7, "io"), hold(stand, 0.6),
               (knee, 1.1, "io"), (floor, 0.7, "io"), hold(floor, 0.4))


@ex("snatch-halter", cam=35)
def _(m):
    ft = legs({"ankle": (0, A0), "foot": 0, "w": 15, "toeout": 15, "pole": (0, 1, 0.2)})
    rest = {"sh": 20, "abd": 20, "el": 30}
    bot = standing(hip=(-24, 56), lean=46, head=-14, **ft, armR={"hand": (8, 22, 2), "pole": (-1, -0.2, 0.3)}, armL=rest)
    ext = standing(hip=(-2, STAND_HIP_Y + 3), lean=-6, shrug=4, **legs({"ankle": (0, A0 + 6), "foot": -30, "w": 15}),
                   armR={"hand": (14, 140, 8), "pole": (-0.2, -0.5, 1)}, armL=rest)
    catch = standing(hip=(-14, 76), lean=10, **ft, armR={"sh": 175, "abd": 10, "el": 2}, armL=rest)
    top = standing(hip=(-3, STAND_HIP_Y + 0.4), lean=0, **ft, armR={"sh": 178, "abd": 8, "el": 2}, armL=rest)
    dumbbell(m, "R")
    m.timeline(bot, (ext, 0.45, "in"), (catch, 0.3, "out"), hold(catch, 0.2), (top, 0.6, "io"), hold(top, 0.6),
               (bot, 1.6, "io"), hold(bot, 0.4))


@ex("turkish-getup", cam=35)
def _(m):
    kb_up = {"sh": 90, "abd": 4, "el": 2}
    lying = {"hip": (0, 11), "lean": -90, "head": 0, "armR": kb_up, "armL": {"sh": 0, "abd": 40, "el": 2},
             "legR": {"ankle": (40, A0, 16), "foot": 0, "pole": (0, 1, 0.1)}, "legL": {"ankle": (78, A0, -26), "foot": 60, "pole": (0, 1, 0)}}
    elbow = merge(lying, lean=-40, twist=-20, head=10, armR={"sh": 140, "abd": 4, "el": 2},
                  armL={"hand": (-20, 2, -46), "pole": (0, -1, 0)})
    hand = merge(elbow, lean=-8, armR={"sh": 176, "abd": 4, "el": 2}, armL={"hand": (-28, 2, -44), "pole": (0.5, -1, 0)})
    bridge = merge(hand, hip=(6, 40), lean=-20)
    kettlebell(m, "R", center=lambda P: add(P["haR"], norm(sub(P["haR"], P["elR"])), 8))
    m.timeline(lying, (elbow, 1.2, "io"), hold(elbow, 0.3), (hand, 0.9, "io"), hold(hand, 0.3), (bridge, 0.9, "io"), hold(bridge, 0.6),
               (hand, 0.9, "io"), (elbow, 0.9, "io"), (lying, 1.2, "io"), hold(lying, 0.5))


@ex("burpee", cam=0)
def _(m):
    hx = 40
    st = standing(**legs({"ankle": (0, A0), "foot": 0, "w": 13}))
    sq = standing(hip=(-20, 46), lean=52, head=0, **legs({"ankle": (0, A0), "foot": 0, "w": 15, "pole": (0, 1, 0.2)}),
                  **arms({"hand": (hx, 4), "w": 22, "pole": (-1, 0, 0.3)}))
    pl = plank_body(58, ank=(-56, 18))
    sh, *_ = sh_of(pl)
    dx = hx - sh[0]
    pl = merge(pl, hip=(pl["hip"][0] + dx, pl["hip"][1]), legR=dict(pl["legR"], ankle=(-56 + dx, 18)), legL=dict(pl["legL"], ankle=(-56 + dx, 18)),
               **arms({"hand": (hx, 4), "w": 24, "pole": (-1, 0, 0.6)}))
    air = merge(st, hip=(st["hip"][0], st["hip"][1] + 18), **legs({"ankle": (0, A0 + 18), "foot": -35, "w": 13}), **arms({"sh": 170, "abd": 14, "el": 8}))
    m.timeline(st, (sq, 0.5, "io"), (pl, 0.35, "io"), hold(pl, 0.3), (sq, 0.35, "io"), (st, 0.35, "out"), (air, 0.3, "out"), (st, 0.3, "in"), hold(st, 0.5))


@ex("sled-push", cam=0)
def _(m):
    base = standing(lean=48, head=20)
    sled_arms = lambda p: merge(p, head=20, **arms({"hand": (58, 100), "w": 26, "pole": (-1, -0.4, 0.4)}))
    keys = gait(base, run=True, arms_on=False, stride=0.8, lean=48, arm_fn=sled_arms)
    slab(m, (60, 10, 0), (150, 10, 0), t=12, w=70, c="frame", z="back")
    for zz in (-26, 26):
        tube(m, [(70, 16, zz), (58, 100, zz)], r=2.4, z="back")
    m.prop("disc", at=m.fix("slp", (110, 30, 0)), n=None, r=18, hub=3, c="plate")
    gait_loop(m, keys, 0.9)
