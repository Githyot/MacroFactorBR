# Guias próprios (pt/en) — peito, costas, ombro. Formato: E(id, edb_query, pt=(setup, steps, mistakes, tip), en=(...))
from base import E

E("supino-maquina", "lever chest press",
  pt=(["Banco com os pegadores na linha do **meio do peito**.", "Pés firmes no chão; costas e quadril encostados."],
      ["Escápulas **para trás e para baixo** antes de empurrar.", "Cotovelos a ~45° do tronco (não em T).", "Empurre até quase esticar, **sem travar** os cotovelos.", "Volte em 2–3 s até sentir o peito alongar."],
      ["Ombros subindo e indo à frente no fim do movimento.", "Descer curto para pôr mais carga."],
      "Use sempre a mesma máquina: cada uma tem uma curva de carga diferente."),
  en=(["Set the seat so the handles line up with **mid-chest**.", "Feet planted; back and hips against the pad."],
      ["Pull the shoulder blades **back and down** before you press.", "Elbows at ~45° from the torso (not flared in a T).", "Press until almost straight, **without locking** the elbows.", "Lower in 2–3 s until the chest stretches."],
      ["Shoulders rolling up and forward at the top.", "Cutting the range short to load more weight."],
      "Always use the same machine: each one has a different resistance curve."))

E("supino-inclinado-maquina", "lever incline chest press",
  pt=(["Pegadores na altura do **alto do peito**.", "Escápulas presas no banco a série toda."],
      ["Empurre para cima e um pouco à frente, sem travar os cotovelos.", "Desça em 2–3 s até alongar a parte de cima do peito."],
      ["Banco alto demais: o ombro passa a fazer o trabalho.", "Tirar as costas do encosto para ganhar força."],
      "Se for o primeiro exercício do dia, faça 2 séries de aproximação (~50% × 10 e ~75% × 5)."),
  en=(["Handles at **upper-chest** height.", "Shoulder blades pinned to the pad for the whole set."],
      ["Press up and slightly forward without locking the elbows.", "Lower in 2–3 s until the upper chest stretches."],
      ["Seat too high: the shoulders take over.", "Lifting the back off the pad to gain leverage."],
      "If it is the first exercise of the day, do 2 ramp-up sets (~50% × 10 and ~75% × 5)."))

E("supino-inclinado-articulado", "lever incline chest press",
  pt=(["Pegadores na altura do **alto do peito**; escápulas encaixadas no banco."],
      ["Empurre em arco para cima, sem travar os cotovelos.", "Volte devagar até alongar o peito."],
      ["Encolher os ombros na volta."],
      "Pode fazer um braço por vez para igualar os lados."),
  en=(["Handles at **upper-chest** height; shoulder blades set on the pad."],
      ["Press up in an arc without locking the elbows.", "Return slowly until the chest stretches."],
      ["Shrugging the shoulders on the way back."],
      "You can train one arm at a time to even out the sides."))

E("supino-declinado-articulado", "lever decline chest press",
  pt=(["Pegadores na linha da **parte de baixo do peito**.", "Peito aberto, escápulas encaixadas."],
      ["Empurre em direção aos pés, em arco, sem travar os cotovelos.", "Volte devagar até alongar o peito."],
      ["Encolher os ombros na volta."], None),
  en=(["Handles in line with the **lower chest**.", "Chest up, shoulder blades set."],
      ["Press down toward your feet in an arc, without locking the elbows.", "Return slowly until the chest stretches."],
      ["Shrugging on the way back."], None))

E("supino-articulado", "lever chest press",
  pt=(["Pegadores na linha do meio do peito."],
      ["Escápulas para trás e para baixo; cotovelos a ~45°.", "Empurre até quase esticar e volte alongando o peito."],
      ["Um lado compensando o outro: mantenha o ritmo igual nos dois braços."],
      "Unilateral ajuda a equilibrar um lado mais fraco: comece por ele."),
  en=(["Handles in line with mid-chest."],
      ["Shoulder blades back and down; elbows at ~45°.", "Press until almost straight and return with a chest stretch."],
      ["One side compensating for the other: keep the same tempo on both arms."],
      "Single-arm work helps fix a weaker side: start with it."))

E("supino-sentado-maquina", "lever chest press",
  pt=(["Pegadores na linha do meio do peito; costas no encosto."],
      ["Escápulas para trás; cotovelos a ~45°.", "Empurre sem travar e volte em 2–3 s."],
      ["Ombros indo à frente no fim."], None),
  en=(["Handles at mid-chest; back on the pad."],
      ["Shoulder blades back; elbows at ~45°.", "Press without locking and return in 2–3 s."],
      ["Shoulders rolling forward at the end."], None))

E("supino-reto-barra", "barbell bench press",
  pt=(["Olhos embaixo da barra; pegada um pouco mais larga que os ombros.", "Escápulas **juntas e para baixo**, leve arco na lombar, pés firmes."],
      ["Desça a barra até a linha do mamilo, cotovelos a ~45–70°.", "Toque o peito sem quicar e empurre de volta até acima dos ombros."],
      ["Glúteo saindo do banco.", "Punhos dobrados para trás: a barra fica sobre o antebraço."],
      "Com carga alta, use alguém para ajudar ou os pinos de segurança."),
  en=(["Eyes under the bar; grip slightly wider than the shoulders.", "Shoulder blades **squeezed and down**, slight arch, feet planted."],
      ["Lower the bar to nipple line, elbows at ~45–70°.", "Touch the chest without bouncing and press back over the shoulders."],
      ["Butt coming off the bench.", "Wrists bent back: keep the bar over the forearms."],
      "With heavy loads, use a spotter or the safety pins."))

E("supino-reto-halter", "dumbbell bench press",
  pt=(["Leve os halteres apoiados nas coxas e deite junto com eles.", "Escápulas para trás e para baixo."],
      ["Desça com cotovelos a ~45° até sentir o peito alongar.", "Suba aproximando os halteres, sem bater um no outro."],
      ["Descer rápido e perder o controle embaixo."], None),
  en=(["Kick the dumbbells up from your thighs as you lie back.", "Shoulder blades back and down."],
      ["Lower with elbows at ~45° until the chest stretches.", "Press up bringing the dumbbells together without clanking them."],
      ["Dropping fast and losing control at the bottom."], None))

E("supino-inclinado-halter", "dumbbell incline bench press",
  pt=(["Banco a **30–45°**. Leve os halteres apoiados nas coxas e deite junto com eles."],
      ["Halteres na linha do alto do peito, cotovelos a ~45°.", "Desça até alongar o peito e suba aproximando os halteres."],
      ["Banco a 60° ou mais (vira exercício de ombro).", "Descer rápido e perder o controle embaixo."], None),
  en=(["Bench at **30–45°**. Kick the dumbbells up from your thighs as you lie back."],
      ["Dumbbells over the upper chest, elbows at ~45°.", "Lower to a chest stretch and press up bringing them together."],
      ["Bench at 60° or more (turns into a shoulder press).", "Dropping fast at the bottom."], None))

E("crucifixo-maquina", "lever pec deck fly",
  pt=(["Pegadores na **altura do peito**; braços paralelos ao chão.", "Peito aberto, ombros para trás, costas no encosto."],
      ["Cotovelos **levemente dobrados e fixos** a série toda.", "Abra até alongar o peito e feche com **1 s de pausa**.", "Volte devagar, sem deixar o peso bater."],
      ["Fechar empurrando com as mãos (vira supino).", "Ombros indo à frente no fim."], None),
  en=(["Handles at **chest height**; arms parallel to the floor.", "Chest up, shoulders back, back on the pad."],
      ["Elbows **slightly bent and locked in place** the whole set.", "Open to a chest stretch and close with a **1 s squeeze**.", "Return slowly without letting the stack touch."],
      ["Pressing with the hands (turns it into a press).", "Shoulders rolling forward at the end."], None))

E("crossover", "cable cross-over variation",
  pt=(["Polias na altura dos ombros; um passo à frente, tronco levemente inclinado."],
      ["Cotovelos levemente dobrados e fixos.", "Feche as mãos à frente do peito em arco e segure 1 s.", "Volte até sentir o peito alongar."],
      ["Dobrar e esticar os cotovelos (vira supino)."], None),
  en=(["Pulleys at shoulder height; one step forward, torso slightly leaning."],
      ["Elbows slightly bent and fixed.", "Bring the hands together in front of the chest in an arc; hold 1 s.", "Return until the chest stretches."],
      ["Bending and straightening the elbows (turns it into a press)."], None))

E("supino-elastico", "band bench press",
  pt=(["Elástico preso atrás de você na altura do peito, ou passando pelas costas."],
      ["Empurre à frente até quase esticar e volte controlando a tensão."],
      ["Deixar o elástico puxar rápido na volta."],
      "Afaste-se do ponto de apoio para aumentar a tensão."),
  en=(["Band anchored behind you at chest height, or wrapped around your back."],
      ["Press forward until almost straight and return controlling the tension."],
      ["Letting the band snap back."],
      "Step away from the anchor to add tension."))

E("flexao", "push-up",
  pt=(["Mãos um pouco mais largas que os ombros; corpo em linha reta da cabeça aos pés."],
      ["Desça com cotovelos a ~45° até o peito quase tocar o chão.", "Empurre o chão e volte, abdômen e glúteo firmes."],
      ["Quadril caindo ou empinado.", "Cotovelos abertos em T."],
      "Fácil demais: pés num banco. Difícil demais: mãos num banco."),
  en=(["Hands slightly wider than the shoulders; body in a straight line head to heels."],
      ["Lower with elbows at ~45° until the chest nearly touches the floor.", "Push the floor away, abs and glutes tight."],
      ["Hips sagging or piking up.", "Elbows flared into a T."],
      "Too easy: feet on a bench. Too hard: hands on a bench."))

# ---- Costas
E("puxada-frente", "cable pulldown",
  pt=(["Coxas bem presas no apoio.", "Pegada pronada um pouco mais larga que os ombros, **sem o polegar**."],
      ["Primeiro **desça os ombros**, depois puxe.", "Pense em levar os **cotovelos ao bolso de trás**.", "Barra até o queixo ou o alto do peito, não além.", "Em cima, deixe as costas alongarem por completo."],
      ["Jogar o tronco para trás para puxar.", "Puxar com o bíceps: se sentir muito, baixe a carga ou use fitas (straps)."], None),
  en=(["Thighs locked under the pad.", "Overhand grip slightly wider than the shoulders, **thumbless**."],
      ["First **pull the shoulders down**, then pull.", "Think of driving the **elbows into your back pockets**.", "Bar to chin or upper chest, no lower.", "At the top, let the back stretch fully."],
      ["Leaning back to yank the weight.", "Pulling with the biceps: if you feel them a lot, drop the load or use straps."], None))

E("puxada-pegada-aberta", "cable pulldown",
  pt=(["Coxas presas; pegada bem aberta, sem o polegar."],
      ["Desça os ombros e puxe a barra até o alto do peito.", "Volte alongando as costas."],
      ["Puxar atrás da nuca.", "Balançar o tronco."], None),
  en=(["Thighs locked; wide thumbless grip."],
      ["Depress the shoulders and pull the bar to the upper chest.", "Return with a full stretch."],
      ["Pulling behind the neck.", "Swinging the torso."], None))

E("puxada-neutra", "cable close grip pulldown",
  pt=(["Barra de pegada neutra; coxas presas."],
      ["Desça os ombros e puxe os cotovelos rentes ao corpo até o peito.", "Volte devagar até esticar os braços."],
      ["Encurtar a volta."], None),
  en=(["Neutral-grip handle; thighs locked."],
      ["Depress the shoulders and pull the elbows close to the body down to the chest.", "Return slowly to straight arms."],
      ["Cutting the stretch short."], None))

E("puxada-triangulo", "cable close grip pulldown",
  pt=(["Triângulo na polia alta; coxas presas."],
      ["Desça os ombros, puxe o triângulo até o alto do peito com os cotovelos rentes.", "Volte alongando."],
      ["Jogar o tronco para trás."], None),
  en=(["V-handle on the high pulley; thighs locked."],
      ["Depress the shoulders and pull the handle to the upper chest, elbows tucked.", "Return to a stretch."],
      ["Leaning way back."], None))

E("puxada-supinada", "cable underhand pulldown",
  pt=(["Pegada supinada (palmas para você) na largura dos ombros."],
      ["Desça os ombros e puxe os cotovelos para baixo e para trás.", "Volte alongando as costas."],
      ["Transformar em rosca (puxar só com o braço)."], None),
  en=(["Underhand grip, shoulder-width."],
      ["Depress the shoulders and drive the elbows down and back.", "Return to a full stretch."],
      ["Turning it into a curl."], None))

E("puxada-articulada", "lever front pulldown",
  pt=(["Coxas presas; pegadores ao alcance com os braços esticados."],
      ["Desça os ombros e puxe os cotovelos para baixo e para trás.", "Segure 1 s embaixo e volte alongando."],
      ["Encolher os ombros no começo da puxada."], None),
  en=(["Thighs locked; handles reachable with straight arms."],
      ["Depress the shoulders and pull the elbows down and back.", "Hold 1 s at the bottom and return to a stretch."],
      ["Shrugging at the start of the pull."], None))

E("puxada-articulada-unilateral", "lever front pulldown",
  pt=(["Coxas presas; um braço de cada vez."],
      ["Comece alongado, desça o ombro e puxe o cotovelo até as costelas.", "Segure 1 s e volte devagar."],
      ["Girar o tronco."], "Comece pelo lado mais fraco."),
  en=(["Thighs locked; one arm at a time."],
      ["Start stretched, depress the shoulder, pull the elbow to your ribs.", "Hold 1 s and return slowly."],
      ["Twisting the torso."], "Start with your weaker side."))

E("puxada-unilateral-polia", "cable one arm lat pulldown",
  pt=(["Pegador em D; fique **de lado** para a máquina, para o cabo descer pelo lado do corpo."],
      ["Comece com o braço todo esticado e alongado.", "Primeiro desça o ombro, depois puxe o **cotovelo até as costelas**. Segure 1 s.", "Pegada neutra, sem o polegar; tronco parado."],
      ["Girar o tronco para ajudar a puxar."], None),
  en=(["D-handle; stand or kneel **sideways** to the machine so the cable runs down your side."],
      ["Start with the arm fully stretched.", "Depress the shoulder first, then pull the **elbow to your ribs**. Hold 1 s.", "Neutral, thumbless grip; torso still."],
      ["Twisting the torso to help the pull."], None))

E("remada-articulada", "lever seated row",
  pt=(["Banco com os pegadores entre o meio e a parte de baixo do peito.", "Alcance com o braço esticado e o ombro levemente à frente."],
      ["Pegada neutra, cotovelos rentes ao corpo. **Peito sempre colado no apoio.**", "Escápula primeiro, depois o cotovelo em direção ao quadril; 1 s de pausa.", "Volte alongando as costas."],
      ["Tirar o peito do apoio para puxar com o tronco."],
      "Pode fazer um braço por vez; comece pelo lado mais fraco."),
  en=(["Seat so the handles sit between mid and lower chest.", "Reach with a straight arm and the shoulder slightly forward."],
      ["Neutral grip, elbows close to the body. **Chest glued to the pad.**", "Shoulder blade first, then elbow toward the hip; 1 s pause.", "Return with a full back stretch."],
      ["Peeling the chest off the pad to use the torso."],
      "You can go one arm at a time; start with the weaker side."))

E("remada-articulada-unilateral", "lever seated row",
  pt=(["Peito no apoio; um braço por vez."],
      ["Escápula primeiro, cotovelo em direção ao quadril, 1 s de pausa.", "Volte alongando."],
      ["Girar o tronco."], "Comece pelo lado mais fraco."),
  en=(["Chest on the pad; one arm at a time."],
      ["Shoulder blade first, elbow toward the hip, 1 s pause.", "Return to a stretch."],
      ["Twisting the torso."], "Start with your weaker side."))

E("remada-maquina", "lever seated row",
  pt=(["Peito no apoio; pegadores ao alcance com o braço esticado."],
      ["Puxe os cotovelos para trás, rentes ao corpo, e junte as escápulas.", "Volte devagar até alongar."],
      ["Tirar o peito do apoio."], None),
  en=(["Chest on the pad; handles reachable with straight arms."],
      ["Drive the elbows back close to the body and squeeze the shoulder blades.", "Return slowly to a stretch."],
      ["Lifting the chest off the pad."], None))

E("remada-unilateral", "dumbbell one arm bent-over row",
  pt=(["Joelho e mão do mesmo lado no banco; coluna reta, paralela ao chão."],
      ["Puxe o **cotovelo para trás, em direção ao quadril** (\"guardar o halter no bolso\"), não para cima.", "O halter faz um arco até a cintura.", "Embaixo, deixe o ombro descer para alongar."],
      ["Girar o tronco para subir o halter.", "Puxar o cotovelo para o alto (vira trapézio e ombro)."],
      "Descanse só depois de fazer os dois lados."),
  en=(["Same-side knee and hand on the bench; back flat, parallel to the floor."],
      ["Drive the **elbow back toward the hip** (\"put the dumbbell in your pocket\"), not straight up.", "The dumbbell travels in an arc to the waist.", "At the bottom, let the shoulder drop for a stretch."],
      ["Rotating the torso to lift the weight.", "Pulling the elbow high (turns into traps and shoulder)."],
      "Rest only after both sides are done."))

E("remada-baixa", "cable seated row",
  pt=(["Pés no apoio, joelhos levemente dobrados; triângulo (pegada neutra)."],
      ["Tronco reto e quase parado; puxe o triângulo até o abdômen.", "Escápulas juntas no fim, 1 s de pausa; volte alongando as costas."],
      ["Balançar o tronco para frente e para trás.", "Encolher os ombros."], None),
  en=(["Feet on the platform, knees slightly bent; V-handle (neutral grip)."],
      ["Torso tall and nearly still; pull the handle to your belly.", "Squeeze the shoulder blades, 1 s pause; return to a stretch."],
      ["Rocking the torso back and forth.", "Shrugging."], None))

E("remada-curvada", "barbell bent over row",
  pt=(["Pegada na largura dos ombros; joelhos levemente dobrados, tronco inclinado ~45°."],
      ["Coluna neutra; puxe a barra até a parte baixa do abdômen.", "Desça controlando, sem perder a posição do tronco."],
      ["Levantar o tronco a cada repetição.", "Arredondar a lombar."], None),
  en=(["Shoulder-width grip; knees slightly bent, torso at ~45°."],
      ["Neutral spine; row the bar to your lower belly.", "Lower under control without losing the torso angle."],
      ["Standing up with every rep.", "Rounding the lower back."], None))

E("pulldown", "cable straight arm pulldown",
  pt=(["Polia alta, barra reta; um passo atrás, tronco levemente inclinado."],
      ["Braços quase esticados; leve a barra em arco até as coxas.", "Volte devagar até alongar as costas."],
      ["Dobrar os cotovelos (vira tríceps)."], None),
  en=(["High pulley, straight bar; step back, slight forward lean."],
      ["Arms nearly straight; sweep the bar in an arc to your thighs.", "Return slowly to a lat stretch."],
      ["Bending the elbows (turns into triceps)."], None))

E("barra-fixa", "pull-up",
  pt=(["Pegada pronada um pouco mais larga que os ombros."],
      ["Desça os ombros, puxe até o queixo passar a barra.", "Desça até esticar os braços por completo."],
      ["Meia repetição.", "Balançar as pernas para subir."],
      "Ainda não consegue? Use a barra assistida ou faça só a descida lenta."),
  en=(["Overhand grip slightly wider than the shoulders."],
      ["Depress the shoulders and pull until the chin clears the bar.", "Lower to fully straight arms."],
      ["Half reps.", "Kipping with the legs."],
      "Can't do one yet? Use the assisted machine or slow negatives."))

E("lombar-maquina", "lever back extension",
  pt=(["Encosto na altura das escápulas; quadril bem apoiado."],
      ["Estenda o tronco até ficar alinhado com as pernas, sem passar disso.", "Volte devagar, coluna neutra."],
      ["Hiperestender (arquear demais) no fim.", "Fazer com impulso."], None),
  en=(["Pad at shoulder-blade height; hips well supported."],
      ["Extend until the torso lines up with the legs, no further.", "Return slowly with a neutral spine."],
      ["Hyperextending at the top.", "Using momentum."], None))

E("hiperextensao", "hyperextension",
  pt=(["Apoio logo abaixo do quadril; pés presos."],
      ["Desça com a coluna neutra e suba até alinhar o corpo.", "Aperte o glúteo em cima."],
      ["Arquear além da linha do corpo."], None),
  en=(["Pad just below the hips; feet locked."],
      ["Lower with a neutral spine and come up to a straight line.", "Squeeze the glutes at the top."],
      ["Arching past neutral."], None))

E("stiff", "barbell straight leg deadlift",
  pt=(["Barra na frente das coxas; pés na largura do quadril."],
      ["Joelhos **quase esticados** e fixos; **quadril para trás**.", "Desça com a barra rente às pernas até o posterior esticar.", "Suba empurrando o quadril à frente, coluna neutra o tempo todo."],
      ["Arredondar a lombar para descer mais.", "Afastar a barra das pernas."], None),
  en=(["Bar in front of the thighs; feet hip-width."],
      ["Knees **almost straight** and fixed; **hips back**.", "Lower with the bar close to the legs until the hamstrings stretch.", "Drive the hips forward to stand, spine neutral throughout."],
      ["Rounding the lower back to go deeper.", "Letting the bar drift away from the legs."], None))

E("terra-romeno-halter", "dumbbell romanian deadlift",
  pt=(["Joelhos levemente dobrados (15–20°) e fixos; peso no meio do pé e no calcanhar.", "Trave o abdômen antes de descer."],
      ["**Quadril para trás** (bumbum em direção à parede), halteres rentes às pernas.", "Coluna neutra; desça só até o posterior esticar (perto do joelho).", "Suba empurrando o quadril à frente."],
      ["Sentir a lombar: baixe a carga e pare antes."],
      "Teste: de costas para a parede, empurre o quadril até encostar."),
  en=(["Knees slightly bent (15–20°) and fixed; weight on mid-foot and heels.", "Brace your abs before going down."],
      ["**Hips back** (butt toward the wall), dumbbells close to the legs.", "Neutral spine; go down only until the hamstrings stretch (around the knee).", "Drive the hips forward to stand."],
      ["Feeling it in the lower back: lighten the load and stop higher."],
      "Drill: stand with your back to a wall and push your hips back until they touch it."))

E("terra-romeno", "barbell romanian deadlift",
  pt=(["Joelhos levemente dobrados e fixos; barra rente às coxas."],
      ["Quadril para trás, coluna neutra; desça até o posterior esticar.", "Suba empurrando o quadril à frente."],
      ["Arredondar a lombar.", "Transformar em agachamento (joelhos dobrando)."], None),
  en=(["Knees slightly bent and fixed; bar against the thighs."],
      ["Hips back, neutral spine; lower until the hamstrings stretch.", "Drive the hips forward to stand."],
      ["Rounding the back.", "Turning it into a squat (knees bending)."], None))

E("levantamento-terra", "barbell deadlift",
  pt=(["Barra sobre o meio do pé; pegada logo fora das pernas.", "Canelas encostam na barra, coluna neutra, peito aberto."],
      ["Trave o abdômen e empurre o chão com as pernas.", "Barra sobe rente ao corpo; termine com o quadril à frente.", "Desça pelo mesmo caminho."],
      ["Lombar arredondada.", "Barra longe do corpo."], None),
  en=(["Bar over mid-foot; grip just outside the legs.", "Shins touch the bar, neutral spine, chest up."],
      ["Brace and push the floor away with your legs.", "Bar travels close to the body; finish with hips through.", "Lower along the same path."],
      ["Rounded lower back.", "Bar drifting away from the body."], None))
