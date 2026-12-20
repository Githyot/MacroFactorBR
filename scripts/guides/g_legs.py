from base import E

E("leg-press", "sled 45° leg press",
  pt=(["Pés no meio da plataforma, na largura dos ombros, pontas levemente para fora."],
      ["Desça até os joelhos perto do peito, **sem a lombar descolar** do banco.", "Empurre com o pé inteiro; joelhos alinhados com os pés.", "Não trave os joelhos em cima."],
      ["Lombar e quadril saindo do banco embaixo.", "Joelhos caindo para dentro."], None),
  en=(["Feet mid-platform, shoulder-width, toes slightly out."],
      ["Lower until the knees are near the chest, **without the lower back peeling off** the pad.", "Push through the whole foot; knees track over the toes.", "Don't lock the knees at the top."],
      ["Lower back and hips rolling off the seat at the bottom.", "Knees caving in."], None))

E("leg-press-pes-altos", "sled 45° leg press",
  pt=(["Pés na **parte alta** da plataforma, mais afastados (mais glúteo e posterior)."],
      ["Mesmas regras do leg press: lombar colada, joelhos alinhados, sem travar."],
      ["Subir a carga no meio das séries."], None),
  en=(["Feet **high** on the platform and wider (more glutes and hamstrings)."],
      ["Same rules as the leg press: back flat, knees tracking, no lockout."],
      ["Adding weight between sets."], None))

E("leg-press-horizontal", "lever seated leg press",
  pt=(["Encosto ajustado para os joelhos começarem perto de 90°; pés na largura dos ombros."],
      ["Empurre com o pé inteiro sem travar; volte até o quadril começar a sair do banco."],
      ["Quadril descolando."], None),
  en=(["Set the back pad so the knees start near 90°; feet shoulder-width."],
      ["Press through the whole foot without locking; return until the hips start to lift."],
      ["Hips lifting off."], None))

E("cadeira-extensora", "lever leg extension",
  pt=(["Joelho alinhado com o eixo da máquina; rolo logo acima do tornozelo; quadril colado no banco."],
      ["Estique as pernas e segure **1 s em cima**.", "Desça controlando."],
      ["Chutar o peso.", "Tirar o quadril do banco."],
      "Última série até a falha."),
  en=(["Knee lined up with the machine axis; pad just above the ankle; hips glued to the seat."],
      ["Extend and hold **1 s at the top**.", "Lower under control."],
      ["Kicking the weight up.", "Lifting the hips."],
      "Last set to failure."))

E("cadeira-flexora", "lever seated leg curl",
  pt=(["Coxas bem presas, joelho no eixo. Pode ficar encostado: sentado, o posterior já trabalha alongado."],
      ["Dobre até o fim e volte devagar até quase esticar."],
      ["Quadril saindo do banco.", "Voltar rápido."],
      "Última série até a falha. Se for o primeiro do dia, faça 1–2 séries de aproximação."),
  en=(["Thighs locked down, knee on the axis. Leaning back is fine: seated, the hamstrings already work stretched."],
      ["Curl all the way and return slowly to almost straight."],
      ["Hips lifting.", "Letting it snap back."],
      "Last set to failure. If it opens the session, do 1–2 ramp-up sets."))

E("mesa-flexora", "lever lying leg curl",
  pt=(["Deitado, joelho logo depois da borda do banco; rolo acima do calcanhar."],
      ["Dobre até o fim sem tirar o quadril do banco.", "Volte devagar."],
      ["Quadril empinando."], None),
  en=(["Lying down, knees just past the pad edge; roller above the heels."],
      ["Curl all the way without lifting the hips.", "Return slowly."],
      ["Hips piking up."], None))

E("panturrilha-leg", "sled calf press on leg press",
  pt=(["Ponta dos pés na borda da plataforma; **joelhos esticados** (sem travar)."],
      ["Desça o máximo e **segure 2 s embaixo**.", "Suba até a ponta dos pés."],
      ["Quicar.", "Dobrar os joelhos."],
      "Última série até a falha."),
  en=(["Balls of the feet on the platform edge; **knees straight** (not locked)."],
      ["Lower as far as possible and **hold 2 s at the bottom**.", "Rise onto your toes."],
      ["Bouncing.", "Bending the knees."],
      "Last set to failure."))

E("panturrilha-pe", "lever standing calf raise",
  pt=(["Ombros sob os apoios; ponta dos pés no degrau; joelhos esticados."],
      ["Desça o máximo, segure 2 s e suba até a ponta dos pés."],
      ["Quicar embaixo."], None),
  en=(["Shoulders under the pads; balls of the feet on the step; knees straight."],
      ["Lower fully, hold 2 s, rise onto your toes."],
      ["Bouncing at the bottom."], None))

E("panturrilha-sentado", "lever seated calf raise",
  pt=(["Apoio sobre as coxas, perto dos joelhos; ponta dos pés no degrau."],
      ["Desça o máximo, segure 2 s e suba."],
      ["Quicar."], None),
  en=(["Pad on the thighs near the knees; balls of the feet on the step."],
      ["Lower fully, hold 2 s and rise."],
      ["Bouncing."], None))

E("agachamento-bulgaro", "dumbbell single leg split squat",
  pt=(["De costas para o banco, peito do pé de trás apoiado nele; pé da frente a um passo grande do banco."],
      ["Tronco levemente à frente; desça até o joelho de trás quase tocar o chão.", "Empurre pelo calcanhar e meio do pé da frente.", "Faça todas as reps de um lado, depois o outro, e então descanse."],
      ["Joelho da frente caindo para dentro.", "Pé da frente perto demais do banco."],
      "Aqueça sem peso. Mais glúteo: desça mais e aproxime o pé da frente 5–10 cm. Para equilibrar, apoie uma mão."),
  en=(["Back to the bench, top of the rear foot on it; front foot a big step away."],
      ["Torso slightly forward; lower until the back knee nearly touches the floor.", "Drive through the heel and mid-foot of the front leg.", "Do all reps on one side, then the other, then rest."],
      ["Front knee caving in.", "Front foot too close to the bench."],
      "Warm up with no weight. More glutes: go deeper and bring the front foot 5–10 cm closer. Hold onto something for balance."))

E("agachamento-livre", "barbell full squat",
  pt=(["Barra no trapézio; pés na largura dos ombros, pontas levemente para fora."],
      ["Trave o abdômen, desça sentando entre os calcanhares.", "Desça ao menos até a coxa ficar paralela, coluna neutra.", "Suba empurrando o chão, joelhos alinhados com os pés."],
      ["Calcanhar saindo do chão.", "Joelhos caindo para dentro.", "Lombar arredondando no fundo."],
      "Com carga alta, use os pinos de segurança do rack."),
  en=(["Bar on the upper traps; feet shoulder-width, toes slightly out."],
      ["Brace and sit down between your heels.", "Reach at least parallel with a neutral spine.", "Drive up by pushing the floor, knees tracking the toes."],
      ["Heels lifting.", "Knees caving in.", "Butt wink at the bottom."],
      "With heavy loads, set the rack safety pins."))

E("afundo", "dumbbell lunge",
  pt=(["Halteres ao lado do corpo; passo longo à frente."],
      ["Desça até o joelho de trás quase tocar o chão.", "Empurre com o pé da frente para voltar."],
      ["Joelho da frente caindo para dentro.", "Passo curto demais."], None),
  en=(["Dumbbells at your sides; take a long step forward."],
      ["Lower until the back knee nearly touches the floor.", "Push through the front foot to come back."],
      ["Front knee caving in.", "Step too short."], None))

E("cadeira-adutora", "lever seated hip adduction",
  pt=(["Costas no encosto; apoios na parte interna dos joelhos; comece com abertura confortável."],
      ["Feche as pernas e segure 1 s.", "Abra devagar até sentir alongar."],
      ["Soltar o peso na volta."], None),
  en=(["Back on the pad; pads on the inner knees; start at a comfortable stretch."],
      ["Squeeze the legs together, hold 1 s.", "Open slowly to a stretch."],
      ["Letting the weight drop."], None))

E("cadeira-abdutora", "lever seated hip abduction",
  pt=(["Costas no encosto (ou tronco à frente para mais glúteo); apoios na parte externa dos joelhos."],
      ["Abra as pernas o máximo e segure 1 s.", "Feche devagar."],
      ["Fazer com impulso."], None),
  en=(["Back on the pad (or lean forward for more glutes); pads on the outer knees."],
      ["Push the legs apart as far as possible, hold 1 s.", "Close slowly."],
      ["Using momentum."], None))

E("elevacao-pelvica", "barbell glute bridge",
  pt=(["Escápulas apoiadas no banco, barra com proteção sobre o quadril; pés na largura do quadril."],
      ["Suba o quadril até alinhar tronco e coxas; aperte o glúteo 1 s.", "Queixo levemente para baixo; desça controlando."],
      ["Arquear a lombar em vez de estender o quadril."], None),
  en=(["Upper back on a bench, padded bar over the hips; feet hip-width."],
      ["Drive the hips up until torso and thighs line up; squeeze 1 s.", "Chin slightly tucked; lower under control."],
      ["Arching the lower back instead of extending the hips."], None))

# ---- Abdômen
E("abdominal-polia", "cable kneeling crunch",
  pt=(["De joelhos de frente para a polia alta, corda ao lado da cabeça."],
      ["**Enrole a coluna**, levando as costelas ao quadril. O quadril fica fixo.", "Volte devagar até alongar o abdômen."],
      ["Puxar com os braços.", "Sentar nos calcanhares (vira movimento de quadril)."], None),
  en=(["Kneel facing the high pulley, rope beside your head."],
      ["**Curl the spine**, bringing the ribs to the pelvis. Hips stay fixed.", "Return slowly to an ab stretch."],
      ["Pulling with the arms.", "Sitting back on the heels (turns into a hip movement)."], None))

E("abdominal-maquina", "lever seated crunch",
  pt=(["Costas apoiadas (o encosto acompanha); pés presos."],
      ["Enrole a coluna levando as costelas ao quadril.", "Volte sem arquear para trás."],
      ["Puxar com os braços ou empurrar com as pernas."], None),
  en=(["Back supported (the pad moves with you); feet hooked."],
      ["Curl the spine bringing ribs to pelvis.", "Return without arching back."],
      ["Pulling with the arms or pushing with the legs."], None))

E("abdominal-supra", "crunch floor",
  pt=(["Deitado, joelhos dobrados, pés no chão; mãos no peito ou ao lado da cabeça."],
      ["Enrole a parte de cima do tronco, tirando as escápulas do chão.", "Desça devagar."],
      ["Puxar a cabeça com as mãos."], None),
  en=(["Lying down, knees bent, feet flat; hands on chest or by the head."],
      ["Curl the upper torso, lifting the shoulder blades.", "Lower slowly."],
      ["Yanking the head with the hands."], None))

E("abdominal-infra", "lying leg raise flat bench",
  pt=(["Deitado no chão ou banco, mãos ao lado do corpo ou segurando o banco."],
      ["Suba as pernas e **tire o quadril do chão** no topo.", "Desça devagar sem arquear a lombar."],
      ["Lombar descolando na descida."], None),
  en=(["Lying on the floor or a bench, hands at your sides or gripping the bench."],
      ["Raise the legs and **lift the hips** at the top.", "Lower slowly without arching the lower back."],
      ["Lower back arching on the way down."], None))

E("elevacao-joelhos-paralela", "captains chair straight leg raise",
  pt=(["Antebraços apoiados, costas no encosto."],
      ["Suba os joelhos passando da linha do quadril e **enrole o quadril no topo**.", "Desça controlando, sem balançar."],
      ["Balançar as pernas.", "Subir só até a linha do quadril."],
      "Ao fazer 15 fácil, estique mais as pernas."),
  en=(["Forearms on the pads, back against the backrest."],
      ["Raise the knees past hip level and **curl the pelvis up at the top**.", "Lower under control, no swinging."],
      ["Swinging the legs.", "Stopping at hip level."],
      "Once 15 is easy, straighten the legs more."))

E("elevacao-pernas-paralela", "captains chair straight leg raise",
  pt=(["Antebraços apoiados, costas no encosto, pernas estendidas."],
      ["Suba as **pernas retas** até a linha do quadril ou um pouco acima.", "Desça devagar, sem balançar."],
      ["Dobrar os joelhos para facilitar.", "Arquear a lombar na descida."],
      "Se ainda não fizer 8 com as pernas retas, comece pela versão com joelhos dobrados."),
  en=(["Forearms on the pads, back against the backrest, legs straight."],
      ["Raise the **straight legs** to hip level or slightly above.", "Lower slowly, no swinging."],
      ["Bending the knees to make it easier.", "Arching the lower back on the way down."],
      "If you can't do 8 with straight legs yet, start with the bent-knee version."))

E("prancha", "front plank",
  pt=(["Antebraços no chão, cotovelos sob os ombros; corpo em linha."],
      ["**Prancha RKC:** aperte glúteo e abdômen ao máximo e puxe os cotovelos em direção aos pés.", "2 × 20–40 s."],
      ["Quadril caindo ou empinado.", "Segurar a respiração."], None),
  en=(["Forearms on the floor, elbows under the shoulders; body in a line."],
      ["**RKC plank:** squeeze glutes and abs as hard as possible and pull the elbows toward your feet.", "2 × 20–40 s."],
      ["Hips sagging or piking.", "Holding your breath."], None))

# ---- Cardio
E("bike-air", "assault bike",
  pt=(["Banco na altura do quadril: perna quase esticada embaixo."],
      ["Empurre e puxe os braços enquanto pedala.", "Aquecimento: 5 min leve."],
      None, None),
  en=(["Seat at hip height: leg nearly straight at the bottom."],
      ["Push and pull with the arms while pedaling.", "Warm-up: 5 easy minutes."],
      None, None))

E("eliptico", "elliptical machine walk",
  pt=(["Pés inteiros nos pedais; postura alta."],
      ["Ritmo leve de 15–20 min depois do treino."], None, None),
  en=(["Whole feet on the pedals; tall posture."],
      ["Easy pace for 15–20 min after lifting."], None, None))
