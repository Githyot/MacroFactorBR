"""Posição e inclinação dos pés nos aparelhos e exercícios de perna: onde pôr os pés e o que muda.

Cada entrada: (posição padrão da animação, [variações → o que enfatizam]), em pt e en.
Os efeitos são de ênfase (o músculo trabalha um pouco mais ou menos), não de isolamento.
"""

_PRESS_PT = [
    "Padrão: pés no meio da plataforma, na largura do quadril, pontas levemente para fora (10–20°), calcanhar inteiro apoiado.",
    "Pés mais altos na plataforma: o quadril dobra mais e o joelho menos → mais glúteos e posteriores de coxa.",
    "Pés mais baixos: o joelho dobra mais e passa da ponta do pé → mais quadríceps (exige tornozelo e joelho sem dor).",
    "Pés afastados com as pontas para fora: mais adutores e glúteos; pés juntos: mais quadríceps (vasto lateral).",
    "Joelhos sempre na direção das pontas dos pés; não deixe o calcanhar sair da plataforma nem a lombar descolar do encosto.",
]
_PRESS_EN = [
    "Default: feet mid-platform, hip-width apart, toes slightly out (10–20°), whole heel down.",
    "Feet higher on the platform: more hip bend, less knee bend → more glutes and hamstrings.",
    "Feet lower: more knee bend, knees travel past the toes → more quads (needs pain-free ankles and knees).",
    "Wide stance with toes out: more adductors and glutes; narrow stance: more quads (outer quad).",
    "Keep knees tracking over the toes; don't let the heels lift or the lower back peel off the pad.",
]
_SQUAT_MACHINE_PT = [
    "Padrão: pés na largura do quadril, um pouco à frente do corpo, pontas levemente para fora.",
    "Pés mais à frente: mais glúteos e posteriores, menos carga no joelho.",
    "Pés mais embaixo do corpo (ou calcanhar elevado): o joelho avança mais → mais quadríceps.",
    "Base larga com pontas para fora: mais adutores e glúteos.",
]
_SQUAT_MACHINE_EN = [
    "Default: feet hip-width, slightly in front of the body, toes a little out.",
    "Feet further forward: more glutes and hamstrings, less stress on the knee.",
    "Feet more under the body (or heels raised): knees travel further → more quads.",
    "Wide stance with toes out: more adductors and glutes.",
]
_CALF_PT = [
    "Padrão: só a parte da frente do pé (bola do pé) no apoio, pés na largura do quadril, calcanhar livre para descer abaixo da plataforma.",
    "Pontas para fora: um pouco mais a cabeça interna (medial) da panturrilha; pontas para dentro: um pouco mais a externa (lateral). O efeito é pequeno: o principal é a amplitude completa.",
    "Joelho estendido (em pé, leg press): gastrocnêmio; joelho dobrado (sentado): sóleo.",
    "Desça até alongar bem, pause 1 s embaixo e suba até a ponta dos pés, sem quicar.",
]
_CALF_EN = [
    "Default: only the front of the foot (ball of the foot) on the edge, hip-width, heels free to drop below the platform.",
    "Toes out: slightly more inner (medial) calf head; toes in: slightly more outer (lateral) head. The effect is small: full range matters most.",
    "Straight knee (standing, leg press): gastrocnemius; bent knee (seated): soleus.",
    "Lower into a full stretch, pause 1 s at the bottom and rise onto the toes, no bouncing.",
]
_SEATED_CALF_PT = [
    "Padrão: bola do pé na plataforma, joelhos sob a almofada, pés na largura do quadril.",
    "Com o joelho dobrado o gastrocnêmio quase não ajuda: o trabalho vai para o sóleo.",
    "Pontas para fora ou para dentro mudam pouco: priorize descer bem o calcanhar e subir até o fim.",
]
_SEATED_CALF_EN = [
    "Default: ball of the foot on the platform, knees under the pad, hip-width.",
    "With the knee bent the gastrocnemius barely helps: the work shifts to the soleus.",
    "Toes in or out change little: prioritize a deep heel drop and a full rise.",
]
_EXT_PT = [
    "Padrão: costas apoiadas, joelho alinhado ao eixo da máquina, rolo logo acima do tornozelo, pés relaxados (neutros).",
    "Pontas dos pés para fora ou para dentro mudam muito pouco a ativação do quadríceps: mantenha neutro e confortável para o joelho.",
    "Encosto mais reclinado (quadril mais aberto) alonga o reto femoral e aumenta o trabalho dele.",
]
_EXT_EN = [
    "Default: back against the pad, knee aligned with the machine pivot, roller just above the ankle, feet relaxed (neutral).",
    "Turning the toes in or out barely changes quad activation: keep them neutral and comfortable for the knee.",
    "A more reclined backrest (hip more open) stretches the rectus femoris and makes it work more.",
]
_CURL_PT = [
    "Padrão: joelho alinhado ao eixo da máquina, rolo logo acima do calcanhar, pés neutros.",
    "Pé em ponta (tornozelo estendido): a panturrilha ajuda menos e o trabalho fica nos posteriores de coxa.",
    "Ponta do pé puxada para cima: a panturrilha ajuda mais e a carga sobe, mas os posteriores trabalham um pouco menos.",
    "Pontas para dentro: um pouco mais semitendíneo/semimembranoso (parte interna); pontas para fora: um pouco mais bíceps femoral (parte externa).",
]
_CURL_EN = [
    "Default: knee aligned with the machine pivot, roller just above the heel, feet neutral.",
    "Pointed toes (ankle extended): the calf helps less and the hamstrings do the work.",
    "Toes pulled up: the calf helps more and you lift more, but the hamstrings work slightly less.",
    "Toes in: slightly more inner hamstrings (semitendinosus/semimembranosus); toes out: slightly more outer (biceps femoris).",
]
_HIP_THRUST_PT = [
    "Padrão: pés na largura do quadril, canela vertical no alto do movimento, peso no calcanhar.",
    "Pés mais longe do corpo: mais posteriores de coxa; pés mais perto: mais quadríceps.",
    "Pontas e joelhos levemente para fora: mais glúteo (médio e máximo).",
]
_HIP_THRUST_EN = [
    "Default: feet hip-width, shins vertical at the top, weight on the heels.",
    "Feet further from the body: more hamstrings; feet closer: more quads.",
    "Toes and knees slightly out: more glutes (medius and maximus).",
]
_ABD_PT = [
    "Padrão: costas apoiadas, pés nos apoios, almofadas na lateral dos joelhos.",
    "Tronco inclinado para a frente (ou quadril mais dobrado): mais glúteo máximo superior; tronco encostado: mais glúteo médio.",
]
_ABD_EN = [
    "Default: back on the pad, feet on the rests, pads on the outside of the knees.",
    "Torso leaning forward (more hip bend): more upper glute max; torso against the pad: more glute medius.",
]
_ADD_PT = [
    "Padrão: costas apoiadas, pés nos apoios, almofadas na parte interna dos joelhos.",
    "Abra só até sentir alongar a virilha sem dor; mais abertura = mais alongamento dos adutores.",
]
_ADD_EN = [
    "Default: back on the pad, feet on the rests, pads on the inside of the knees.",
    "Open only as far as a pain-free groin stretch; a wider start = a longer stretch for the adductors.",
]
_SMITH_SQUAT_PT = [
    "Padrão: pés um pouco à frente da barra, na largura do quadril, pontas levemente para fora.",
    "Pés bem à frente: mais glúteos e posteriores; pés sob a barra: mais quadríceps.",
    "Base larga com pontas para fora: mais adutores e glúteos.",
]
_SMITH_SQUAT_EN = [
    "Default: feet slightly in front of the bar, hip-width, toes a little out.",
    "Feet far forward: more glutes and hamstrings; feet under the bar: more quads.",
    "Wide stance with toes out: more adductors and glutes.",
]
_LUNGE_PT = [
    "Padrão: passo longo o bastante para a canela da frente ficar quase vertical embaixo.",
    "Passo mais longo e tronco inclinado: mais glúteos; passo curto com o joelho avançando: mais quadríceps.",
    "Peso no pé da frente (calcanhar e bola do pé); o pé de trás só equilibra.",
]
_LUNGE_EN = [
    "Default: a stride long enough that the front shin is nearly vertical at the bottom.",
    "Longer stride with a forward lean: more glutes; shorter stride with the knee travelling: more quads.",
    "Weight on the front foot (heel and ball); the back foot only balances.",
]
_SQUAT_PT = [
    "Padrão: pés na largura dos ombros, pontas para fora (15–30°), peso distribuído no pé inteiro.",
    "Base larga (sumô) com pontas bem para fora: mais adutores e glúteos.",
    "Calcanhar elevado (anilha ou tênis de levantamento): joelho avança mais → mais quadríceps e tronco mais vertical.",
    "Joelhos na direção das pontas dos pés durante toda a descida.",
]
_SQUAT_EN = [
    "Default: feet shoulder-width, toes out (15–30°), weight across the whole foot.",
    "Wide (sumo) stance with toes well out: more adductors and glutes.",
    "Heels raised (plate or lifting shoes): knees travel further → more quads and a more upright torso.",
    "Knees tracking over the toes all the way down.",
]

FEET = {
    "leg-press": (_PRESS_PT, _PRESS_EN),
    "leg-press-horizontal": (_PRESS_PT, _PRESS_EN),
    "leg-press-vertical": (_PRESS_PT, _PRESS_EN),
    "leg-press-pes-altos": ([
        "Aqui os pés ficam no alto da plataforma: o quadril dobra mais → ênfase em glúteos e posteriores de coxa.",
    ] + _PRESS_PT[3:], [
        "Here the feet sit high on the platform: more hip bend → emphasis on glutes and hamstrings.",
    ] + _PRESS_EN[3:]),
    "leg-press-unilateral": (["Padrão: um pé no meio da plataforma, alinhado ao quadril daquele lado; o outro fora da plataforma."] + _PRESS_PT[1:3] + _PRESS_PT[4:],
                             ["Default: one foot mid-platform, in line with that hip; the other foot off the platform."] + _PRESS_EN[1:3] + _PRESS_EN[4:]),
    "hack": (_SQUAT_MACHINE_PT, _SQUAT_MACHINE_EN),
    "hack-invertido": (_SQUAT_MACHINE_PT, _SQUAT_MACHINE_EN),
    "agachamento-pendulo": (_SQUAT_MACHINE_PT, _SQUAT_MACHINE_EN),
    "agachamento-v-squat": (_SQUAT_MACHINE_PT, _SQUAT_MACHINE_EN),
    "agachamento-belt": (_SQUAT_MACHINE_PT, _SQUAT_MACHINE_EN),
    "agachamento-smith": (_SMITH_SQUAT_PT, _SMITH_SQUAT_EN),
    "afundo-smith": (_LUNGE_PT, _LUNGE_EN),
    "agachamento-bulgaro": (_LUNGE_PT, _LUNGE_EN),
    "agachamento-bulgaro-smith": (_LUNGE_PT, _LUNGE_EN),
    "agachamento-bulgaro-barra": (_LUNGE_PT, _LUNGE_EN),
    "agachamento-livre": (_SQUAT_PT, _SQUAT_EN),
    "agachamento-pausado": (_SQUAT_PT, _SQUAT_EN),
    "agachamento-box": (_SQUAT_PT, _SQUAT_EN),
    "agachamento-sumo": (_SQUAT_PT, _SQUAT_EN),
    "agachamento-sumo-barra": (_SQUAT_PT, _SQUAT_EN),
    "agachamento-goblet": (_SQUAT_PT, _SQUAT_EN),
    "panturrilha-pe": (_CALF_PT, _CALF_EN),
    "panturrilha-leg": (_CALF_PT, _CALF_EN),
    "panturrilha-hack": (_CALF_PT, _CALF_EN),
    "panturrilha-smith": (_CALF_PT, _CALF_EN),
    "panturrilha-degrau": (_CALF_PT, _CALF_EN),
    "panturrilha-halter": (_CALF_PT, _CALF_EN),
    "panturrilha-burrinho": (_CALF_PT, _CALF_EN),
    "panturrilha-sentado": (_SEATED_CALF_PT, _SEATED_CALF_EN),
    "cadeira-extensora": (_EXT_PT, _EXT_EN),
    "cadeira-extensora-unilateral": (_EXT_PT, _EXT_EN),
    "cadeira-flexora": (_CURL_PT, _CURL_EN),
    "mesa-flexora": (_CURL_PT, _CURL_EN),
    "mesa-flexora-unilateral": (_CURL_PT, _CURL_EN),
    "elevacao-pelvica": (_HIP_THRUST_PT, _HIP_THRUST_EN),
    "elevacao-pelvica-maquina": (_HIP_THRUST_PT, _HIP_THRUST_EN),
    "elevacao-pelvica-smith": (_HIP_THRUST_PT, _HIP_THRUST_EN),
    "elevacao-pelvica-unilateral": (_HIP_THRUST_PT, _HIP_THRUST_EN),
    "cadeira-abdutora": (_ABD_PT, _ABD_EN),
    "cadeira-abdutora-inclinada": (_ABD_PT, _ABD_EN),
    "cadeira-adutora": (_ADD_PT, _ADD_EN),
}


# ---------- Variações de posição dos pés (seletor abaixo da animação) ----------
# Cada variação gera outra animação com as opções da função do exercício (kit.V). A primeira é a padrão
# (a animação normal). primary/secondary: músculos pintados nessa variação (None = os do exercício).
# Os efeitos são de ênfase, não de isolamento: o texto da dica diz isso.

def _v(key, pt, en, opts, primary=None, secondary=None, tip_pt="", tip_en=""):
    return {"key": key, "label": {"pt": pt, "en": en}, "opts": opts, "primary": primary, "secondary": secondary,
            "tip": {"pt": tip_pt, "en": tip_en}}


_V_PRESS = [
    _v("padrao", "Padrão", "Default", {}, tip_pt="Pés no meio da plataforma, na largura do quadril.",
       tip_en="Feet mid-platform, hip-width."),
    _v("altos", "Pés altos", "Feet high", {"shift": 12}, ["quadriceps", "gluteos"], ["posteriores"],
       "O quadril dobra mais e o joelho menos: mais glúteos e posteriores.",
       "More hip bend, less knee bend: more glutes and hamstrings."),
    _v("baixos", "Pés baixos", "Feet low", {"shift": -10, "ankle_max": 40}, ["quadriceps"], ["gluteos"],
       "O joelho dobra mais e passa da ponta do pé: mais quadríceps. Só se o joelho e o tornozelo não doerem.",
       "More knee bend, knees past the toes: more quads. Only if knees and ankles are pain-free."),
    _v("afastados", "Afastados", "Wide", {"w": 24, "toeout": 30}, ["quadriceps", "adutores"], ["gluteos"],
       "Pés afastados com as pontas para fora: mais adutores e glúteos.",
       "Wide stance with toes out: more adductors and glutes."),
    _v("juntos", "Juntos", "Narrow", {"w": 8, "toeout": 4}, ["quadriceps"], [],
       "Pés juntos: mais quadríceps, principalmente a parte de fora (vasto lateral).",
       "Narrow stance: more quads, especially the outer quad (vastus lateralis)."),
]
_V_MACHINE = [
    _v("padrao", "Padrão", "Default", {}, tip_pt="Pés na largura do quadril, um pouco à frente do corpo.",
       tip_en="Feet hip-width, slightly in front of the body."),
    _v("frente", "Pés à frente", "Feet forward", {"ax": 12}, ["quadriceps", "gluteos"], ["posteriores"],
       "Pés mais à frente: mais glúteos e posteriores, menos carga no joelho.",
       "Feet further forward: more glutes and hamstrings, less stress on the knee."),
    _v("embaixo", "Pés embaixo", "Feet under", {"ax": -6, "ankle_max": 41}, ["quadriceps"], ["gluteos"],
       "Pés mais embaixo do corpo: o joelho avança mais → mais quadríceps.",
       "Feet more under the body: knees travel further → more quads."),
    _v("larga", "Base larga", "Wide", {"w": 24, "toeout": 30}, ["quadriceps", "adutores"], ["gluteos"],
       "Base larga com as pontas para fora: mais adutores e glúteos.",
       "Wide stance with toes out: more adductors and glutes."),
]
_V_SQUAT = [
    _v("padrao", "Padrão", "Default", {}, tip_pt="Pés na largura dos ombros, pontas um pouco para fora.",
       tip_en="Feet shoulder-width, toes slightly out."),
    _v("sumo", "Sumô", "Sumo", {"sumo": True}, ["quadriceps", "adutores", "gluteos"], ["posteriores"],
       "Base bem larga com as pontas para fora: mais adutores e glúteos, tronco mais em pé.",
       "Very wide stance with toes out: more adductors and glutes, more upright torso."),
    _v("calcanhar", "Calcanhar elevado", "Heels raised", {"heels": True}, ["quadriceps"], ["gluteos"],
       "Calcanhar numa anilha fina (ou tênis de levantamento): o joelho avança mais → mais quadríceps.",
       "Heels on a thin plate (or lifting shoes): knees travel further → more quads."),
]
_V_LUNGE = [
    _v("padrao", "Padrão", "Default", {}, tip_pt="Passo médio: as duas pernas perto de 90° embaixo.",
       tip_en="Medium step: both knees near 90° at the bottom."),
    _v("curto", "Passo curto", "Short step", {"step": -12}, ["quadriceps"], ["gluteos"],
       "Passo curto: o joelho da frente avança mais → mais quadríceps.",
       "Short step: the front knee travels further → more quads."),
    _v("longo", "Passo longo", "Long step", {"step": 14}, ["gluteos", "quadriceps"], ["posteriores", "adutores"],
       "Passo longo e tronco um pouco inclinado: mais glúteos.",
       "Long step and a slight forward lean: more glutes."),
]
_V_THRUST = [
    _v("padrao", "Padrão", "Default", {}, tip_pt="No topo, canela na vertical.", tip_en="At the top, shins vertical."),
    _v("longe", "Pés longe", "Feet far", {"feet_x": 10}, ["gluteos"], ["posteriores"],
       "Pés mais longe do banco: mais posteriores de coxa.", "Feet further from the bench: more hamstrings."),
    _v("perto", "Pés perto", "Feet close", {"feet_x": -8}, ["gluteos"], ["quadriceps"],
       "Pés mais perto: o joelho dobra mais → mais quadríceps.", "Feet closer: more knee bend → more quads."),
]
_V_CALF = [
    _v("padrao", "Neutro", "Neutral", {}, tip_pt="Pontas para a frente.", tip_en="Toes pointing forward."),
    _v("fora", "Pontas para fora", "Toes out", {"toeout": 28}, None, None,
       "Pontas para fora: um pouco mais a cabeça interna da panturrilha. O efeito é pequeno.",
       "Toes out: slightly more inner calf head. The effect is small."),
    _v("dentro", "Pontas para dentro", "Toes in", {"toeout": -14}, None, None,
       "Pontas para dentro: um pouco mais a cabeça externa da panturrilha. O efeito é pequeno.",
       "Toes in: slightly more outer calf head. The effect is small."),
]

VARIANTS = {}
for _g, _ids in ((_V_PRESS, ["leg-press", "leg-press-horizontal", "leg-press-vertical"]),
                 (_V_MACHINE, ["hack", "agachamento-pendulo", "agachamento-v-squat"]),
                 (_V_SQUAT, ["agachamento-livre", "agachamento-smith", "agachamento-frontal", "agachamento-goblet"]),
                 (_V_LUNGE, ["afundo", "afundo-barra", "afundo-smith", "agachamento-bulgaro", "agachamento-bulgaro-smith",
                             "agachamento-bulgaro-barra"]),
                 (_V_THRUST, ["elevacao-pelvica", "elevacao-pelvica-smith", "elevacao-pelvica-maquina"]),
                 (_V_CALF, ["panturrilha-smith", "panturrilha-hack", "panturrilha-degrau", "panturrilha-burrinho"])):
    for _i in _ids:
        VARIANTS[_i] = _g
