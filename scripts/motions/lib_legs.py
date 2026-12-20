"""Pernas e glúteos: agachamentos, afundos, leg press, máquinas, flexoras, glúteos e panturrilhas."""
from kit import *

A0 = STAND_ANKLE_Y


def _ankle_angle(P, s="R"):
    """+ flexão plantar / − dorsiflexão do tornozelo (mesma medida do check.py)."""
    he, ba, an = P["he" + s], P["ba" + s], P["an" + s]
    fwd = norm(sub(mul(sub(ba, he), 7.5), mul(sub(an, he), 2.295)))
    sh = norm(sub(P["kn" + s], an))
    return math.degrees(math.acos(max(-1, min(1, dot(sh, fwd))))) - 90


def _knee_angle(P, s="R"):
    u, v = norm(sub(P["kn" + s], P["hp" + s])), norm(sub(P["an" + s], P["kn" + s]))
    return math.degrees(math.acos(max(-1, min(1, dot(u, v)))))


def _hip_angle(P, s="R"):
    return 180 - math.degrees(math.acos(max(-1, min(1, dot(norm(sub(P["sh"], P["hip"])), norm(sub(P["kn" + s], P["hp" + s])))))))




def feet(w=15, toeout=18, x=0, knees_out=0.2, heels=False):
    if heels:   # calcanhar elevado: tornozelo mais alto e pé inclinado para a frente
        return legs({"ankle": (x, A0 + HEEL), "foot": -14, "w": w, "toeout": toeout, "pole": (0, 1, knees_out)})
    return legs({"ankle": (x, A0), "foot": 0, "w": w, "toeout": toeout, "pole": (0, 1, knees_out)})




def hang_db(m):
    """Halteres pendurados ao lado do corpo."""
    dumbbell(m, "R", grip="fwd"); dumbbell(m, "L", grip="fwd")
    return arms({"sh": 0, "abd": 9, "el": 4})


def back_bar(m):
    barbell(m, center=lambda P: add(P["sh"], anterior(P), -9), axis=lambda P: sub(P["shR"], P["shL"]))


def back_arms(p):
    sh, T, A, R = sh_of(p)
    h = add(sh, A, -7)
    return merge(p, **arms({"hand": (h[0], h[1]), "w": 32, "pole": (-1, -0.6, 0.2)}))


# ---------- agachamentos ----------

def squat(m, load="barra", w=15, toeout=18, depth=1.0, pause=0.3, box=False, jump=False, smith=False, sumo=False, heels=False):
    if sumo:
        w, toeout = 27, 40
    ko = 0.6 if sumo else 0.2
    ft = feet(w, toeout, x=8 if smith else 0, knees_out=ko, heels=heels)
    if heels:
        heel_wedge(m, 8 if smith else 0, w)
    front = load in ("frontal", "goblet", "kettlebell")
    top_l, bot_l = (4, 22) if front else ((8, 42) if not sumo else (8, 30))
    if smith:
        top_l, bot_l = 4, 26
    bh = 46 + (1 - depth) * 30
    bx = -24 if front else (-30 if not sumo else -22)
    if smith:
        bx = -20
    if box:
        bh, bx = 56, -32
    hy = HEEL if heels else 0.0
    if heels:   # o joelho avança mais e o tronco fica mais em pé
        bx, bot_l, bh = bx + 6, bot_l - 8, bh + hy

    def pose(hip, lean, head):
        p = standing(hip=hip, lean=lean, head=head, **ft)
        sh, T, A, R = sh_of(p)
        if load in ("barra", "smith", "elastico"):
            return back_arms(p)
        if load == "frontal":
            h = add(add(sh, A, 12), T, 2)
            return merge(p, **arms({"hand": (h[0], h[1]), "w": 20, "pole": (0.6, 1, 0.3)}))
        if load in ("goblet", "kettlebell"):
            h = add(add(sh, A, 16), T, -14)
            return merge(p, **arms({"hand": (h[0], h[1]), "w": 6, "pole": (-1, 0.2, 0.6)}))
        if load == "halter_sumo":
            return merge(p, **arms({"hand": (sh[0] + 6, sh[1] - 56), "w": 4, "pole": (0, -1, 0.3)}))
        if load == "halter":
            return merge(p, **arms({"sh": 0, "abd": 9, "el": 4}))
        return p

    top = pose((-3, STAND_HIP_Y - 0.8 + hy), top_l, 0)
    bot = pose((bx, bh), bot_l, -10)
    if load == "nenhum":
        top = merge(top, **arms({"sh": 10, "abd": 10, "el": 20}))
        bot = merge(bot, **arms({"sh": 90, "abd": 8, "el": 10}))
    if load in ("barra", "smith"):
        back_bar(m)
    elif load == "frontal":
        barbell(m, center=lambda P: add(add(P["sh"], anterior(P), 10), (0, 4, 0)), axis=lambda P: sub(P["shR"], P["shL"]))
    elif load == "goblet":
        db_at(m, "gb", lambda P: add(mid(P["haR"], P["haL"]), (0, -3, 0)), lambda P: sub(P["sh"], P["hip"]), r=8, half=9)
    elif load == "kettlebell":
        kettlebell(m, "R", center=lambda P: add(mid(P["haR"], P["haL"]), (0, -6, 0)))
    elif load == "halter_sumo":
        db_at(m, "sd", lambda P: add(mid(P["haR"], P["haL"]), (0, -10, 0)), lambda P: (0, 1, 0), r=9, half=10)
    elif load == "halter":
        dumbbell(m, "R", grip="fwd"); dumbbell(m, "L", grip="fwd")
    elif load == "elastico":
        m.extra("sbR", lambda P: P["toR"]); m.extra("sbL", lambda P: P["toL"])
        band(m, "sbR", "shR"); band(m, "sbL", "shL")
    if smith:
        rails(m, 0)
    if box:
        slab(m, (-50, 20, 0), (-14, 20, 0), t=40, w=40, c="frame", z="back")
    if jump:
        air = merge(top, hip=(top["hip"][0], top["hip"][1] + 16), **legs({"ankle": (0, A0 + 16), "foot": -35, "w": w, "toeout": toeout}),
                    **arms({"sh": -30, "abd": 10, "el": 20}))
        m.timeline(top, (bot, 1.0, "io"), hold(bot, 0.1), (air, 0.35, "out"), (top, 0.35, "in"), hold(top, 0.5))
        return
    lift(m, top, bot, concentric_first=False, bottom=pause)


exv("agachamento-frontal", cam=35)(lambda m, **o: squat(m, "frontal", **o))
exv("agachamento-smith", cam=35)(lambda m, **o: squat(m, "smith", smith=True, **o))
exv("agachamento-goblet", cam=35)(lambda m, **o: squat(m, "goblet", **{"w": 17, **o}))
ex("agachamento-kettlebell", cam=35)(lambda m: squat(m, "kettlebell", w=17))
ex("agachamento-sumo", cam=90)(lambda m: squat(m, "halter_sumo", sumo=True))
ex("agachamento-sumo-barra", cam=90)(lambda m: squat(m, "barra", sumo=True))
ex("agachamento-pausado", cam=35)(lambda m: squat(m, "barra", pause=1.5))
ex("agachamento-box", cam=0)(lambda m: squat(m, "barra", box=True, pause=0.6))
ex("agachamento-livre-peso-corporal", cam=35)(lambda m: squat(m, "nenhum"))
ex("agachamento-elastico", cam=35)(lambda m: squat(m, "elastico"))
ex("agachamento-salto", cam=35)(lambda m: squat(m, "nenhum", jump=True))


@ex("agachamento-belt", cam=35)
def _(m):
    slab(m, (-40, 10, 0), (40, 10, 0), t=20, w=80, c="frame", z="back")
    ft = legs({"ankle": (0, A0 + 20), "foot": 0, "w": 17, "toeout": 18})
    top = standing(hip=(-3, STAND_HIP_Y + 19.2), lean=6, **ft, **arms({"hand": (40, 105), "w": 24, "pole": (-1, -0.4, 0.4)}))
    bot = standing(hip=(-18, 72), lean=14, head=-6, **ft, **arms({"hand": (40, 105), "w": 24, "pole": (-1, -0.4, 0.4)}))
    tube(m, [(46, 1.5, -26), (46, 110, -26), (46, 110, 26), (46, 1.5, 26)], r=2.4, z="back")
    m.extra("blt", lambda P: add(P["hip"], (0, -6, 0)))
    m.extra("blw", lambda P: (P["hip"][0], 6, 0.0))
    m.prop("tube", p=["blt", "blw"], r=0.7, c="cable")
    m.extra("blp", lambda P: (P["hip"][0], 4, 0.0))
    m.extra("blpn", lambda P: (P["hip"][0], 5, 0.0))
    m.prop("disc", at="blp", n=["blp", "blpn"], r=16, hub=3, c="plate")
    lift(m, top, bot, concentric_first=False)


# hack e companhia: (pé: x, inclinação da placa; encosto no topo e no fundo; direção em que o quadril desce)
MACHINE_SQUAT = {
    # hack: costas no encosto reclinado; o quadril desce JUNTO com o encosto, em direção à plataforma
    "hack": dict(dx=-36, ankle_x=24, foot=10, lean=(-30, -30), path=None, side=-1, shoulder_pads=True),
    # pêndulo: o braço do aparelho gira, então o quadril desce e vai para trás num arco; tronco quase reto
    "pendulo": dict(dx=-10, ankle_x=24, foot=8, lean=(-16, -6), path=(-0.45, -1), side=-1, shoulder_pads=True),
    # V-squat: carga nos ombros, corpo desce mais reto, pés um pouco à frente
    "vsquat": dict(dx=-8, ankle_x=18, foot=0, lean=(-8, -2), path=(-0.25, -1), side=-1, shoulder_pads=True),
    # hack invertido: de frente para o encosto, peito apoiado; tronco inclina e o quadril vai para trás
    "invertido": dict(dx=-12, ankle_x=24, foot=0, lean=(20, 45), path=(-0.3, -1), side=1, shoulder_pads=False),
}


def machine_squat(m, kind="hack", ax=0.0, w=15, toeout=15, ankle_max=34):
    """Hack, hack invertido, pêndulo e V-squat. O topo é calculado para o joelho ficar quase esticado (~15°) e o
    fundo desce até o joelho passar de 90° sem o tornozelo ou o quadril passarem do limite."""
    c = dict(MACHINE_SQUAT[kind])
    # ax: pés mais à frente (+) ou mais embaixo do corpo (−) na plataforma; o quadril fica no mesmo lugar
    c["dx"] -= ax
    plat = (c["ankle_x"] + ax, 14)
    px = c["ankle_x"]
    slab(m, (px - 30, plat[1] - 4, 0), (px + 30, plat[1] + 18, 0), t=4, w=70, c="steel", z="back")
    ft = legs({"ankle": (plat[0], plat[1] + A0), "foot": c["foot"], "w": w, "toeout": toeout, "wpole": (1, 0.1, 0.25)})
    lt, lb = c["lean"]
    T, _, _ = torso_frame({"lean": lt})
    path = norm((-T[0], -T[1], 0)) if c["path"] is None else norm((c["path"][0], c["path"][1], 0))
    an = (plat[0], plat[1] + A0)
    def pose_at(hx, hy, lean):
        return {"hip": (hx, hy), "lean": lean, "head": 0 if kind != "invertido" else -10, **ft,
                **arms({"sh": 0, "el": 0})}
    # topo: quadril a dx do tornozelo na horizontal, na altura em que o joelho fica em ~15°
    top_hip = None
    for k in range(0, 900):
        hy = an[1] + 95 - k * 0.1
        P = solve(pose_at(an[0] + c["dx"], hy, lt))
        if _knee_angle(P) >= 15:
            top_hip = (an[0] + c["dx"], hy)
            break
    assert top_hip, kind
    bot_hip, bot_lean = top_hip, lt
    for k in range(1, 120):
        s_ = k * 0.5
        lean = lt + (lb - lt) * min(1.0, s_ / 40)
        hx, hy = top_hip[0] + path[0] * s_, top_hip[1] + path[1] * s_
        P = solve(pose_at(hx, hy, lean))
        if _knee_angle(P) > 112 or _ankle_angle(P) < -ankle_max or _hip_angle(P) > 125:
            break
        bot_hip, bot_lean = (hx, hy), lean
    top, bot = pose_at(*top_hip, lt), pose_at(*bot_hip, bot_lean)
    side = c["side"]

    def hands(p):
        sh, T_, A_, R_ = sh_of(p)
        h = add(add(sh, A_, 6 * side * -1 if side < 0 else 4), T_, 4)
        return merge(p, **arms({"hand": (h[0], h[1]), "w": 26, "pole": (-1, -0.2, 0.4)}))
    top, bot = hands(top), hands(bot)
    m.extra("hp0", lambda P: add(add(P["hip"], anterior(P), 12.5 * side), sub(P["sh"], P["hip"]), -0.1))
    m.extra("hp1", lambda P: add(add(P["sh"], anterior(P), 12.5 * side), sub(P["sh"], P["hip"]), 0.2))
    m.prop("slab", a="hp0", b="hp1", t=8, w=36, c="pad")
    if c["shoulder_pads"]:
        m.extra("sp0", lambda P: add(add(P["shR"], anterior(P), 3), (0, 3, 0)))
        m.extra("sp1", lambda P: add(add(P["shL"], anterior(P), 3), (0, 3, 0)))
        m.prop("tube", p=["sp0", "sp1"], r=4, c="pad")
    # trilhos na direção em que o carrinho anda
    d = norm((bot["hip"][0] - top["hip"][0], bot["hip"][1] - top["hip"][1], 0))
    for zz in (-28, 28):
        tube(m, [add((top["hip"][0], top["hip"][1], zz), d, -40), add((bot["hip"][0], bot["hip"][1], zz), d, 30)], r=2.6, z="back")
    lift(m, top, bot, concentric_first=False)


exv("hack", cam=35)(lambda m, **o: machine_squat(m, **o))
exv("agachamento-v-squat", cam=35)(lambda m, **o: machine_squat(m, "vsquat", **o))
exv("agachamento-pendulo", cam=35)(lambda m, **o: machine_squat(m, "pendulo", **o))
ex("hack-invertido", cam=35)(lambda m: machine_squat(m, "invertido"))


@ex("agachamento-sissy", cam=0)
def _(m):
    tube(m, [(-30, 1.5, -26), (-30, 100, -26)], r=2.4, z="back")
    def pose(shin_a, thigh_a, head):
        an = (0, A0 + 4)
        kn = add(an, (math.sin(math.radians(shin_a)), math.cos(math.radians(shin_a))), L["shin"])
        hip = add(kn, (-math.sin(math.radians(thigh_a)), math.cos(math.radians(thigh_a))), L["thigh"])
        p = {"hip": (hip[0], hip[1]), "lean": -thigh_a, "head": head,
             **legs({"ankle": an, "foot": -25, "w": 11, "pole": (0, 1, 0.1)}),
             "armR": {"sh": 60, "abd": 10, "el": 20},
             "armL": {"hand": (-30, hip[1] + 22, -26), "pole": (-0.5, -0.6, 0.6)}}
        return p
    top, bot = pose(4, 2, 0), pose(62, 30, 20)
    lift(m, top, bot, concentric_first=False)


# ---------- afundos ----------

def split_pose(hip_y, front_x=30, back_x=-44, back_h=None, lean=4, back_foot=-85, hx=-6):
    lr = {"ankle": (front_x, A0), "foot": 0, "w": 12, "pole": (0, 1, 0.1)}
    if back_h is not None:
        ll = {"ankle": (back_x, back_h), "foot": 180, "w": 12, "pole": (0, 1, 0)}
    else:
        ll = {"toe": (back_x, 1.0), "foot": back_foot, "w": 12, "pole": (0, 1, 0)}
    return {"hip": (hx, hip_y), "lean": lean, "head": 0, "legR": lr, "legL": ll}


def lunge(m, load="halter", bulgarian=False, smith=False, step=0.0):
    if bulgarian:
        bench(m, -96, -44, 46, w=30)
        # step: pé da frente mais longe do banco (+) ou mais perto (−)
        top = split_pose(88, front_x=26 + step, back_x=-56, back_h=50, lean=8 - step * 0.4, hx=-4)
        bot = split_pose(56 - max(0, step) * 0.4, front_x=26 + step, back_x=-56, back_h=50, lean=16 - step * 0.6, hx=-12 + step * 0.6)
    else:
        # step: passo mais longo (+) ou mais curto (−), metade para cada pé
        top = split_pose(86, front_x=30 + step / 2, back_x=-44 - step / 2, lean=2 + max(0, step) * 0.3)
        bot = split_pose(52 - max(0, step) * 0.4, front_x=30 + step / 2, back_x=-44 - step / 2, lean=4 + max(0, step) * 0.5)
    if load == "halter":
        a = hang_db(m)
        top, bot = merge(top, **a), merge(bot, **a)
    else:
        back_bar(m)
        top, bot = back_arms(top), back_arms(bot)
        if smith:
            rails(m, top["hip"][0] + 4)
    lift(m, top, bot, concentric_first=False)


exv("afundo", cam=35)(lambda m, **o: lunge(m, **o))
exv("afundo-barra", cam=35)(lambda m, **o: lunge(m, "barra", **o))
exv("afundo-smith", cam=35)(lambda m, **o: lunge(m, "barra", smith=True, **o))
exv("agachamento-bulgaro", cam=35)(lambda m, **o: lunge(m, bulgarian=True, **o))
exv("agachamento-bulgaro-smith", cam=35)(lambda m, **o: lunge(m, "barra", bulgarian=True, smith=True, **o))
exv("agachamento-bulgaro-barra", cam=35)(lambda m, **o: lunge(m, "barra", bulgarian=True, **o))


@ex("afundo-reverso", cam=35)
def _(m):
    a = hang_db(m)
    st = standing(**a, **legs({"ankle": (0, A0), "foot": 0, "w": 12}))
    midp = merge(split_pose(80, front_x=4, back_x=-30, lean=4, hx=-6), **a)
    bot = merge(split_pose(52, front_x=4, back_x=-62, lean=10, hx=-16), **a)
    m.timeline(st, (midp, 0.6, "io"), (bot, 1.4, "io"), hold(bot, 0.2), (midp, 0.6, "io"), (st, 0.5, "io"), hold(st, 0.5))


@ex("passada-andando", cam=0)
def _(m):
    a = hang_db(m)
    def swap(p):
        q = dict(p); q["legR"], q["legL"] = p["legL"], p["legR"]
        return q
    st = standing(**a, **legs({"ankle": (0, A0), "foot": 0, "w": 12}))
    bot = merge(split_pose(52, front_x=34, back_x=-40, lean=4, hx=-4), **a)
    m.timeline(st, (bot, 1.4, "io"), hold(bot, 0.2), (st, 0.9, "io"), hold(st, 0.2),
               (swap(bot), 1.4, "io"), hold(swap(bot), 0.2), (st, 0.9, "io"), hold(st, 0.2))


@ex("subida-banco", cam=0)
def _(m):
    bh = 42
    slab(m, (10, bh / 2, 0), (60, bh / 2, 0), t=bh, w=44, c="frame", z="back")
    a = hang_db(m)
    st = {"hip": (-6, 72), "lean": 22, "head": -6, **a,
          "legR": {"ankle": (30, bh + A0), "foot": 0, "w": 11, "pole": (0, 1, 0.1)},
          "legL": {"ankle": (-12, A0), "foot": 0, "w": 11}}
    top = {"hip": (28, bh + STAND_HIP_Y - 1), "lean": 0, "head": 0, **a,
           "legR": {"ankle": (30, bh + A0), "foot": 0, "w": 11},
           "legL": {"ankle": (34, bh + A0), "foot": 0, "w": 11}}
    lift(m, st, top, top=0.5, bottom=0.4)


# ---------- leg press ----------

LEG_PRESS = {
    #            quadril, inclinação do encosto, trilho (graus)
    #            quadril, encosto, trilho, linha do pé acima do trilho (graus)
    "45": ((0, 40), -62, 45, 12),
    "horizontal": ((0, 56), -28, 0, 14),
    "vertical": ((0, 18), -90, 90, 8),
}


def leg_press(m, kind="45", shift=0.0, w=14, toeout=10, one=False, line_extra=0.0, ankle_max=34):
    """Leg press. Os pés ficam numa linha a (trilho + 5°) a partir do quadril, a 85 cm no topo (joelho quase
    esticado), e o carrinho desce ao longo do trilho até o joelho passar de 90° sem o tornozelo dobrar além de
    ~33°. shift: quanto o pé anda na plataforma (cm, + = mais alto); w/toeout: base."""
    hip, lean, rail, line = LEG_PRESS[kind]
    T, A, R = torso_frame({"lean": lean})
    back0 = add(hip, A, -12)
    slab(m, add(back0, T, -4), add(back0, T, 64), t=9, w=40, z="back")
    if kind != "vertical":
        slab(m, back0, add(add(back0, A, 4), (1, 0, 0), 30), t=9, w=40, z="back")
        tube(m, [add(back0, T, 20), (hip[0] - 30, 1.5, 0)], z="back")
    tube(m, [(-46, 1.5, 0), (130, 1.5, 0)], r=2.6, z="back")
    rd, fa = dir2(rail), rail + 90
    fd = dir2(fa)
    std_top = add(hip, dir2(rail + line + line_extra), 85)
    kp = dir2(rail + line + line_extra + 90)   # joelho dobra para o lado do peito, nunca para o chão
    # pé deslocado na placa: a placa é a mesma, então o ponto do topo anda junto com o carrinho até a perna
    # ficar a 85 cm do quadril (joelho quase esticado)
    p0 = add(std_top, fd, shift)
    best = None
    for k in range(-400, 401):
        t = k * 0.1
        q = add(p0, rd, t)
        dd = abs(math.dist(q, (hip[0], hip[1], 0)) - 85)
        if best is None or dd < best[0]:
            best = (dd, t)
    a_top = add(p0, rd, best[1])
    car_top = best[1]   # deslocamento do carrinho em relação à posição padrão

    # pegas ao lado do assento: as mãos seguram ali
    grip = add(add(hip, T, 16), A, 4)
    for zz in (-32, 32):
        tube(m, [(grip[0], grip[1], zz), add(add(grip, A, 10), (0, 0, zz), 1)], r=1.8, c="steel", z="back")
    base = {"hip": hip, "lean": lean, "head": -14, **arms({"hand": (grip[0], grip[1]), "w": 32, "pole": (-0.2, 1, 0.6)})}

    def lg(a):
        r = {"ankle": (a[0], a[1]), "foot": fa, "w": w, "toeout": toeout, "wpole": (kp[0], kp[1], 0.12)}
        if one:
            return {"legR": r, "legL": {"hip": 70, "knee": 95, "pf": 10}}
        return legs(r)

    # curso: até 34 cm, parando antes de o joelho passar de 115° ou o tornozelo dobrar mais de 33°
    travel = 0.0
    for k in range(1, 69):
        t = k * 0.5
        P = solve(merge(base, **lg(add(a_top, rd, -t))))
        hipf = 180 - math.degrees(math.acos(max(-1, min(1, dot(norm(sub(P["sh"], P["hip"])), norm(sub(P["knR"], P["hpR"])))))))
        if _knee_angle(P) > 112 or _ankle_angle(P) < -ankle_max or hipf > 142:   # além disso a lombar descola do encosto
            break
        travel = t
    a_bot = add(a_top, rd, -travel)
    bot = merge(base, **lg(a_bot)); top = merge(base, **lg(a_top))
    for zz in (-26, 26):
        tube(m, [add(add(a_bot, rd, -30), dir2(fa), -14), add(add(a_top, rd, 40), dir2(fa), -14)], r=3, z="back")
    # placa: presa ao carrinho (acompanha o tornozelo, descontando o deslocamento do pé)
    plate = lambda P: add(add(P["anR"] if one else mid(P["anR"], P["anL"]), rd, L["sole"] + 3), fd, -shift)
    m.extra("pf1", lambda P: add(plate(P), fd, 35))
    m.extra("pf2", lambda P: add(plate(P), fd, -40))
    m.prop("slab", a="pf1", b="pf2", t=4, w=70, c="steel")
    lift(m, top, bot, concentric_first=False)


exv("leg-press", cam=35)(lambda m, **o: leg_press(m, "45", **o))
exv("leg-press-horizontal", cam=35)(lambda m, **o: leg_press(m, "horizontal", **o))
ex("leg-press-unilateral", cam=35)(lambda m: leg_press(m, "45", one=True))
ex("leg-press-pes-altos", cam=35)(lambda m: leg_press(m, "45", shift=12))
exv("leg-press-vertical", cam=35)(lambda m, **o: leg_press(m, "vertical", **o))


# ---------- cadeiras e mesas ----------

def knee_machine(m, curl=False, one=False):
    hip, lean = (0, 62), -12 if not curl else -18
    T, A, R = torso_frame({"lean": lean})
    slab(m, (-12, 50, 0), (40, 50, 0), t=8, w=38, z="back")
    slab(m, (-14, 56, 0), add((-14, 56), T, 52), t=8, w=38, z="back")
    tube(m, [(10, 45, 0), (10, 1.5, 0)], z="back")
    base = {"hip": hip, "lean": lean, "head": 4, **arms({"sh": 22, "abd": 18, "el": 30})}
    if curl:
        a_spec, b_spec = {"hip": 84, "knee": 4, "pf": 10}, {"hip": 84, "knee": 105, "pf": 10}
    else:
        a_spec, b_spec = {"hip": 78, "knee": 92, "pf": 10}, {"hip": 78, "knee": 8, "pf": 10}
    rest = {"hip": 78, "knee": 92, "pf": 10}
    if one:
        a, b = merge(base, legR=a_spec, legL=rest), merge(base, legR=b_spec, legL=rest)
    else:
        a, b = merge(base, **legs(a_spec)), merge(base, **legs(b_spec))
    piv = solve(a)["knR"]
    m.fix("pivR", add(piv, (0, 0, 8)))
    sgn = -1 if curl else 1
    def roll(P):
        kn, an = (P["knR"], P["anR"]) if one else (mid(P["knR"], P["knL"]), mid(P["anR"], P["anL"]))
        a_ = norm(sub(P["asR"], P["knR"]))
        return add(mid(kn, an, 0.86), a_, 9.5 * sgn)
    m.extra("roll", roll)
    m.extra("rollR", lambda P: add(P["roll"], (0, 0, 22)))
    m.extra("rollL", lambda P: add(P["roll"], (0, 0, -22)))
    m.prop("tube", p=["pivR", "rollR"], r=2, c="steel")
    m.prop("tube", p=["rollL", "rollR"], r=5, c="pad")
    if curl:
        kp = solve(a)
        tube(m, [add(kp["knR"], (4, 9, -22)), add(kp["knL"], (4, 9, 22))], r=5, c="pad", z="back")
    lift(m, a, b, top=0.6)


ex("cadeira-flexora", cam=35)(lambda m: knee_machine(m, curl=True))
ex("cadeira-extensora-unilateral", cam=35)(lambda m: knee_machine(m, one=True))


@ex("mesa-flexora-unilateral", cam=35)
def _(m):
    bench(m, -62, 70, 50, w=36)
    base = {"hip": (0, 61), "lean": 90, "head": 30, **arms({"sh": 150, "abd": 25, "el": 60}), "legL": {"hip": 4, "knee": 4, "pf": 20}}
    bot = merge(base, legR={"hip": 4, "knee": 4, "pf": 20})
    top = merge(base, legR={"hip": 4, "knee": 112, "pf": 20})
    piv = solve(bot)["knR"]
    m.fix("pivR", add(piv, (0, 0, 10)))
    m.extra("roll", lambda P: add(mid(P["knR"], P["anR"], 0.88), norm(sub(P["asR"], P["knR"])), -9))
    m.extra("rollR", lambda P: add(P["roll"], (0, 0, 14)))
    m.extra("rollL", lambda P: add(P["roll"], (0, 0, -6)))
    m.prop("tube", p=["pivR", "rollR"], r=2, c="steel")
    m.prop("tube", p=["rollL", "rollR"], r=5, c="pad")
    lift(m, bot, top, top=0.5)


def standing_leg(m, kind):
    """Movimentos de uma perna em pé: flexora, coice, abdução, adução, extensão de quadril."""
    st = {"ankle": (0, A0), "foot": 0, "w": 12}
    lean, hipx, cam_side = 0, -2, 1
    if kind in ("flexora-em-pe", "flexora-polia"):
        lean = 14
        a, b = {"hip": 6, "knee": 4, "pf": 10}, {"hip": 10, "knee": 110, "pf": 10}
    elif kind == "coice":
        lean = 32
        a, b = {"hip": 30, "knee": 60, "pf": 10}, {"hip": -38, "knee": 14, "pf": 10}
    elif kind == "extensao":
        lean = 10
        a, b = {"hip": 22, "knee": 4, "pf": 10}, {"hip": -30, "knee": 4, "pf": 10}
    elif kind == "abducao":
        a, b = {"hip": 0, "abd": 2, "knee": 2}, {"hip": 0, "abd": 42, "knee": 2}
    else:  # aducao
        a, b = {"hip": 2, "abd": 28, "knee": 2}, {"hip": 6, "abd": -14, "knee": 2}
    base = standing(hip=(hipx, STAND_HIP_Y - 0.8), lean=lean, head=-lean * 0.4, legL=st, legR=st)
    sh, *_ = sh_of(base)
    if kind in ("abducao", "aducao"):
        z = -90 if kind == "abducao" else 90
        tower(m, 0, z=z)
        cable(m, (0, 10, z * 0.95), to="anR")
        base = merge(base, armR={"sh": 4, "abd": 14, "el": 20} if kind == "abducao" else {"hand": (0, 120, 80), "pole": (-0.2, -1, 0.4)},
                     armL={"hand": (0, 120, -80), "pole": (-0.2, -1, -0.4)} if kind == "abducao" else {"sh": 4, "abd": 14, "el": 20})
    else:
        tx = 55 if lean < 20 else 70
        tower(m, tx)
        hy = sh[1] - 20
        base = merge(base, **arms({"hand": (tx - 4, hy), "w": 20, "pole": (-0.2, -1, 0.3)}))
        if kind in ("flexora-polia", "coice", "extensao"):
            cable(m, (tx - 4, 10, 8), to="anR")
        elif kind == "flexora-em-pe":
            m.extra("fpd", lambda P: add(P["anR"], (-6, 0, 0)))
            m.extra("fpdR", lambda P: add(P["fpd"], (0, 0, 10))); m.extra("fpdL", lambda P: add(P["fpd"], (0, 0, -10)))
            m.prop("tube", p=["fpdL", "fpdR"], r=4.5, c="pad")
            lever(m, add(solve(merge(base, legR=a))["knR"], (0, 0, 14)), "fpdR", "fpv")
    lift(m, dict(base, legR=a), dict(base, legR=b), top=0.5)


ex("flexora-em-pe", cam=35)(lambda m: standing_leg(m, "flexora-em-pe"))
ex("flexora-polia", cam=35)(lambda m: standing_leg(m, "flexora-polia"))
ex("gluteo-polia", cam=35)(lambda m: standing_leg(m, "coice"))
ex("extensao-quadril-polia", cam=35)(lambda m: standing_leg(m, "extensao"))
ex("abducao-polia", cam=90)(lambda m: standing_leg(m, "abducao"))
ex("adutora-polia", cam=90)(lambda m: standing_leg(m, "aducao"))


@ex("gluteo-maquina", cam=35)
def _(m):
    hip = (0, 92)
    lean = 62
    T, A, R = torso_frame({"lean": lean})
    pad0 = add(hip, A, 13)
    slab(m, add(pad0, T, 0), add(pad0, T, 40), t=8, w=30, z="back")
    tube(m, [add(pad0, T, 16), (40, 1.5, 0)], z="back")
    base = {"hip": hip, "lean": lean, "head": 10, "legL": {"ankle": (-6, A0), "foot": 0, "w": 12},
            **arms({"hand": (52, 110), "w": 22, "pole": (-0.4, -1, 0.3)})}
    a = merge(base, legR={"hip": 70, "knee": 90, "pf": 10})
    b = merge(base, legR={"hip": -20, "knee": 70, "pf": 10})
    m.extra("gmp", lambda P: add(P["toR"], (0, 0, 0)))
    m.extra("gmpR", lambda P: add(mid(P["heR"], P["anR"]), (0, 0, 8))); m.extra("gmpL", lambda P: add(mid(P["heR"], P["anR"]), (0, 0, -8)))
    m.prop("slab", a="gmpL", b="gmpR", t=3, w=16, c="steel")
    lever(m, (hip[0] + 4, hip[1] - 6, 22), "gmpR", "gmv")
    lift(m, a, b, top=0.5)


def quadruped():
    hip = (0, 52)
    sh = (49, 61)
    lean = math.degrees(math.atan2(sh[0] - hip[0], sh[1] - hip[1]))
    k = {"hip": lean, "knee": 92, "pf": 75}
    return {"hip": hip, "lean": lean, "head": -lean + 70, **legs(k),
            **arms({"hand": (sh[0] + 2, 0.5), "w": 20, "pole": (-1, -0.2, 0.2)})}, lean


@ex("gluteo-4-apoios", cam=35)
def _(m):
    base, ln = quadruped()
    a = merge(base, legR={"hip": ln, "knee": 92, "pf": 30})
    b = merge(base, legR={"hip": -8, "knee": 92, "pf": 30})
    ball(m, "anR", r=4.5, c="plate")
    lift(m, a, b, top=0.5)


@ex("abducao-caneleira", cam=90)
def _(m):
    lg = {"hip": 6, "abd": 0, "knee": 2}
    base = {"hip": (0, 12, 0), "lean": 0, "roll": 90, "head": 0, "legL": {"hip": 6, "abd": 0, "knee": 30},
            "armL": {"sh": 180, "abd": 0, "el": 120}, "armR": {"sh": 60, "abd": 0, "el": 60}}
    a, b = merge(base, legR=dict(lg, abd=4)), merge(base, legR=dict(lg, abd=44))
    ball(m, "anR", r=4.5, c="plate")
    lift(m, a, b, top=0.5)


@ex("abducao-elastico", cam=90)
def _(m):
    def pose(o):
        return standing(hip=(-16, 80), lean=24, head=-6, **legs({"ankle": (0, A0), "foot": 0, "w": 20, "toeout": 10, "pole": (0, 1, o)}),
                        **arms({"sh": 40, "abd": 10, "el": 80}))
    a, b = pose(0.0), pose(1.0)
    m.extra("mbR", lambda P: mid(P["knR"], P["anR"], 0.15)); m.extra("mbL", lambda P: mid(P["knL"], P["anL"], 0.15))
    band(m, "mbR", "mbL")
    lift(m, a, b, top=0.6)


def abductor(m, out=True, lean=-12, hipflex=84):
    hip = (0, 58)
    seat(m, hip, lean)
    base = {"hip": hip, "lean": lean, "head": 0, **arms({"sh": 30, "abd": 20, "el": 50})}
    o, i = {"hip": hipflex, "abd": 42, "knee": 85, "pf": 0}, {"hip": hipflex, "abd": 4, "knee": 85, "pf": 0}
    a, b = (merge(base, **legs(i)), merge(base, **legs(o))) if out else (merge(base, **legs(o)), merge(base, **legs(i)))
    sgn = 1 if out else -1
    for s in ("R", "L"):
        zz = 1 if s == "R" else -1
        m.extra(f"ab{s}", (lambda s, zz: lambda P: add(mid(P["kn" + s], P["an" + s], 0.25), (0, 0, zz * sgn * 7)))(s, zz))
        m.extra(f"ab{s}2", (lambda s: lambda P: add(P[f"ab{s}"], (0, -14, 0)))(s))
        m.prop("tube", p=[f"ab{s}", f"ab{s}2"], r=5, c="pad")
    lift(m, a, b, top=0.6)


ex("cadeira-abdutora", cam=90)(lambda m: abductor(m))
ex("cadeira-abdutora-inclinada", cam=90)(lambda m: abductor(m, lean=30, hipflex=114))
ex("cadeira-adutora", cam=90)(lambda m: abductor(m, out=False))


# ---------- flexoras no chão ----------

@ex("flexao-nordica", cam=0)
def _(m):
    kn = (0, 6)
    an = (-40, 7)
    slab(m, (-20, 2, 0), (20, 2, 0), t=4, w=40, c="pad", z="back")
    tube(m, [(an[0] - 2, an[1] + 7, -16), (an[0] - 2, an[1] + 7, 16)], r=4, c="pad", z="back")
    def pose(a, arm):
        hip = add(kn, (math.sin(math.radians(a)), math.cos(math.radians(a))), L["thigh"])
        return {"hip": (hip[0], hip[1]), "lean": a, "head": 0, **arms(arm),
                **legs({"ankle": an, "foot": 175, "w": 11, "pole": (0, 1, 0)})}
    top = pose(0, {"sh": 30, "abd": 8, "el": 90})
    bot = pose(62, {"sh": 75, "abd": 14, "el": 40})
    m.timeline(top, (bot, 2.6, "in"), hold(bot, 0.2), (top, 1.2, "io"), hold(top, 0.5))


@ex("flexora-bola", cam=0)
def _(m):
    shp = (-30, 10)
    def pose(hip_y, ank):
        c = (shp[1] - hip_y) / L["torso"]
        lean = -math.degrees(math.acos(max(-1, min(1, c))))
        return {"shAt": shp, "lean": lean, "head": 60, **legs({"ankle": ank, "foot": 20, "w": 9, "pole": (0, 1, 0)}),
                **arms({"hand": (shp[0] + 30, 2), "w": 30, "pole": (0, 0, 1)})}
    a = pose(30, (96, 26))   # pernas quase esticadas, calcanhar em cima da bola
    b = pose(36, (54, 26))
    m.extra("bl", lambda P: add(mid(P["heR"], P["heL"]), (2, -14, 0)))
    m.prop("ball", at="bl", r=16, c="pad")
    lift(m, a, b, top=0.5)


# ---------- glúteos no banco e no chão ----------

def hip_thrust(m, kind="barra", feet_x=0.0):
    bench(m, -70, 4, 46, w=60)
    shp = (-4, 54)
    one = kind == "unilateral"
    # trava no topo: tronco e coxa em linha, canela vertical. O tornozelo fica uma coxa à frente do quadril do topo.
    lean_top = -86
    def mk(ax):
        return {"shAt": shp, "head": 30, **legs({"ankle": (ax, A0), "foot": 0, "w": 13, "toeout": 12, "wpole": (0, 1, 0.08)})}
    Tt, _, _ = torso_frame({"lean": lean_top})
    knee_line = add(add(shp, Tt, -L["torso"]), Tt, -L["thigh"])   # joelho na linha do tronco
    ank_x = knee_line[0] + 2 + feet_x   # canela vertical embaixo do joelho (feet_x: pés mais longe/perto)
    base = mk(ank_x)
    def pose(lean):
        p = merge(base, lean=lean)
        T, A, R = torso_frame(p)
        hip = add(shp, T, -L["torso"])
        h = add(add(hip, A, 13), T, 4)
        if one:
            p = merge(dict(p, legL={"hip": 96, "knee": 80, "pf": 10}), **arms({"sh": 90, "abd": 70, "el": 10}))
            return p
        return merge(p, **arms({"hand": (h[0], h[1]), "w": 30, "pole": (0.3, 1, 1)}))
    bot, top = pose(-52), pose(lean_top)
    if kind in ("barra", "smith"):
        barbell(m, center=lambda P: add(P["hip"], anterior(P), 15), axis=lambda P: sub(P["hpR"], P["hpL"]))
        if kind == "smith":
            rails(m, 44)
    elif kind == "maquina":
        m.extra("htp", lambda P: add(P["hip"], anterior(P), 14))
        m.extra("htpR", lambda P: add(P["htp"], (0, 0, 24))); m.extra("htpL", lambda P: add(P["htp"], (0, 0, -24)))
        m.prop("tube", p=["htpL", "htpR"], r=5, c="pad")
        lever(m, (-30, 80, 30), "htpR", "htv", r=2.6)
        bot, top = merge(bot, **arms({"sh": 80, "abd": 50, "el": 70})), merge(top, **arms({"sh": 80, "abd": 50, "el": 70}))
    lift(m, bot, top, top=0.7)


exv("elevacao-pelvica", cam=35)(lambda m, **o: hip_thrust(m, "barra", **o))
exv("elevacao-pelvica-maquina", cam=35)(lambda m, **o: hip_thrust(m, "maquina", **o))
exv("elevacao-pelvica-smith", cam=35)(lambda m, **o: hip_thrust(m, "smith", **o))
ex("elevacao-pelvica-unilateral", cam=35)(lambda m: hip_thrust(m, "unilateral"))


def bridge(m, frog=False, bar=True):
    shp = (-30, 10)
    ank = (52, A0) if not frog else (40, A0)
    lg = {"ankle": ank, "foot": 0, "w": 16, "pole": (0, 1, 0.1)}
    if frog:
        lg = {"ankle": ank, "foot": 0, "w": 6, "toeout": 60, "pole": (0, 0.3, 1)}
    def pose(hip_y):
        c = (shp[1] - hip_y) / L["torso"]
        lean = -math.degrees(math.acos(max(-1, min(1, c))))
        return {"shAt": shp, "lean": lean, "head": 70, **legs(lg)}
    bot, top = pose(12), pose(36)
    if bar:
        barbell(m, center=lambda P: add(P["hip"], anterior(P), 15), axis=lambda P: sub(P["hpR"], P["hpL"]))
        def hands(p):
            T, A, R = torso_frame(p)
            hip = add(shp, T, -L["torso"])
            h = add(add(hip, A, 13), T, 4)
            return merge(p, **arms({"hand": (h[0], h[1]), "w": 30, "pole": (0.3, 1, 1)}))
        bot, top = hands(bot), hands(top)
    else:
        arm = {"hand": (shp[0] + 34, 2), "w": 28, "pole": (0, 0, 1)}
        bot, top = merge(bot, **arms(arm)), merge(top, **arms(arm))
    lift(m, bot, top, top=0.7)


ex("ponte-gluteo", cam=35)(lambda m: bridge(m))
ex("frog-pump", cam=35)(lambda m: bridge(m, frog=True, bar=False))


# ---------- panturrilhas ----------

def calf_stand(m, load="maquina", one=False, bent=False, toeout=4):
    step = 14
    slab(m, (-8, step / 2, 0), (30, step / 2, 0), t=step, w=60, c="frame", z="back")
    toe = (24, step + 0.5)
    def pose_for(fa):
        lr = {"toe": toe, "foot": fa, "w": 11, "toeout": toeout}
        an = add(add((toe[0], toe[1], 0), dir2(fa - 90), -L["sole"] * 0.694), dir2(fa), -9.96)
        hip = add(an, (-2.5, L["thigh"] + L["shin"] - 0.8, 0))
        p = {"hip": (hip[0], hip[1]), "lean": 80 if bent else 2, "head": 20 if bent else 0, "legR": lr,
             "legL": {"hip": 10, "knee": 80, "pf": 20} if one else lr}
        sh, *_ = sh_of(p)
        if load == "halter":
            return merge(p, armR={"sh": 0, "abd": 9, "el": 4}, armL={"hand": (sh[0] + 30, sh[1] - 10, -24), "pole": (-0.2, -1, 0.3)})
        if load == "smith":
            return back_arms(p)
        if bent:
            return merge(p, **arms({"hand": (sh[0] + 6, 78), "w": 22, "pole": (-1, 0, 0.3)}))
        if load == "nenhum":
            return merge(p, **arms({"hand": (sh[0] + 30, sh[1] - 4), "w": 24, "pole": (-0.2, -1, 0.3)}))
        return merge(p, **arms({"hand": (sh[0] + 5, sh[1] + 10), "w": 26, "pole": (-1, -0.4, 0.5)}))
    bot, top = pose_for(24), pose_for(-38)
    if load == "halter":
        dumbbell(m, "R", grip="fwd")
        tube(m, [(60, 1.5, -24), (60, 110, -24)], r=2.4, z="back")
    elif load == "smith":
        back_bar(m)
        rails(m, 0)
    elif load == "nenhum":
        tube(m, [(56, 1.5, 0), (56, 150, 0)], r=2.4, z="back")
    elif bent:
        slab(m, (16, 74, 0), (52, 74, 0), t=8, w=40, z="back")
        tube(m, [(40, 70, 0), (40, 1.5, 0)], z="back")
        m.extra("bpd", lambda P: add(P["hip"], (-2, 9, 0)))
        m.extra("bpdR", lambda P: add(P["bpd"], (0, 0, 18))); m.extra("bpdL", lambda P: add(P["bpd"], (0, 0, -18)))
        m.prop("tube", p=["bpdL", "bpdR"], r=5.5, c="pad")
        lever(m, (-50, 70, 26), "bpdR", "bpv")
    elif load == "hack":
        m.extra("hkp0", lambda P: add(P["hip"], anterior(P), -12.5))
        m.extra("hkp1", lambda P: add(P["sh"], anterior(P), -12.5))
        m.prop("slab", a="hkp0", b="hkp1", t=8, w=36, c="pad")
        m.extra("pd", lambda P: add(P["sh"], (-1, 6, 0)))
        m.extra("pdR", lambda P: add(P["shR"], (-1, 6, 0))); m.extra("pdL", lambda P: add(P["shL"], (-1, 6, 0)))
        m.prop("tube", p=["pdL", "pdR"], r=5.5, c="pad")
        for zz in (-28, 28):
            tube(m, [(-20, 1.5, zz), (-6, 200, zz)], r=2.6, z="back")
    lift(m, bot, top, top=0.6, bottom=0.6, up=0.9, down=1.6)


exv("panturrilha-smith", cam=35)(lambda m, **o: calf_stand(m, "smith", **o))
ex("panturrilha-halter", cam=35)(lambda m: calf_stand(m, "halter", one=True))
exv("panturrilha-hack", cam=35)(lambda m, **o: calf_stand(m, "hack", **o))
exv("panturrilha-burrinho", cam=0)(lambda m, **o: calf_stand(m, "maquina", bent=True, **o))
exv("panturrilha-degrau", cam=35)(lambda m, **o: calf_stand(m, "nenhum", **o))


@ex("panturrilha-sentado", cam=35)
def _(m):
    hip = (0, 52)
    seat(m, hip, 0, back=False)
    slab(m, (30, 6, 0), (58, 6, 0), t=12, w=50, c="frame", z="back")
    toe = (50, 12.5)
    def pose(fa):
        return {"hip": hip, "lean": 0, "head": 0, **legs({"toe": toe, "foot": fa, "w": 13, "toeout": 4, "pole": (0, 1, 0.1)}),
                **arms({"hand": (46, 62), "w": 22, "pole": (-0.5, -1, 0.3)})}
    a, b = pose(24), pose(-34)
    m.extra("kp", lambda P: add(mid(P["knR"], P["knL"], 0.5), (6, 6, 0)))
    m.extra("kpR", lambda P: add(P["kp"], (0, 0, 22))); m.extra("kpL", lambda P: add(P["kp"], (0, 0, -22)))
    m.prop("tube", p=["kpL", "kpR"], r=5, c="pad")
    lever(m, (-30, 66, 28), "kpR", "kpv")
    lift(m, a, b, top=0.6, bottom=0.6, up=0.9, down=1.6)


@ex("panturrilha-leg", cam=35)
def _(m):
    hip, lean = (0, 40), -62
    T, A, R = torso_frame({"lean": lean})
    back0 = add(hip, A, -12)
    slab(m, add(back0, T, -4), add(back0, T, 64), t=9, w=40, z="back")
    slab(m, back0, add(add(back0, A, 4), (1, 0, 0), 30), t=9, w=40, z="back")
    tube(m, [(-46, 1.5, 0), (130, 1.5, 0)], r=2.6, z="back")
    rd = dir2(45)
    # perna quase esticada (joelho ~10°): é o gastrocnêmio que trabalha
    an = add(hip, norm((1, 0.9, 0)), 85.5)
    grip = add(add(hip, T, 16), A, 4)
    for zz in (-32, 32):
        tube(m, [(grip[0], grip[1], zz), add(add(grip, A, 10), (0, 0, zz), 1)], r=1.8, c="steel", z="back")
    base = {"hip": hip, "lean": lean, "head": -14, **arms({"hand": (grip[0], grip[1]), "w": 32, "pole": (-0.2, 1, 0.6)})}
    kp = dir2(45 + 90)
    lg = lambda fa: legs({"ankle": (an[0], an[1]), "foot": fa, "w": 14, "toeout": 6, "wpole": (kp[0], kp[1], 0.12)})
    a = merge(base, **lg(160))
    b = merge(base, **lg(100))
    m.extra("pf1", lambda P: add(mid(P["baR"], P["baL"]), rd, 3))
    m.extra("pf1a", lambda P: add(P["pf1"], dir2(135), 25))
    m.extra("pf1b", lambda P: add(P["pf1"], dir2(135), -45))
    m.prop("slab", a="pf1a", b="pf1b", t=4, w=70, c="steel")
    lift(m, a, b, top=0.6, bottom=0.6, up=0.9, down=1.6)


@ex("tibial-anterior", cam=35)
def _(m):
    hip = (0, 58)
    seat(m, hip, -4, back=False)
    base = seated(hip=hip, lean=-4, ankle_x=46, **arms({"hand": (10, 52), "w": 24, "pole": (-0.2, -1, 0.3)}))
    a = merge(base, **legs({"ankle": (46, A0), "foot": -18, "w": 14, "toeout": 6}))
    b = merge(base, **legs({"ankle": (46, A0), "foot": 26, "w": 14, "toeout": 6}))
    m.extra("tp", lambda P: add(mid(mid(P["toR"], P["toL"]), mid(P["anR"], P["anL"]), 0.4), (0, 5, 0)))
    m.extra("tpR", lambda P: add(P["tp"], (0, 0, 20))); m.extra("tpL", lambda P: add(P["tp"], (0, 0, -20)))
    m.prop("tube", p=["tpL", "tpR"], r=4, c="pad")
    lift(m, a, b, top=0.5, up=0.8, down=1.4)
