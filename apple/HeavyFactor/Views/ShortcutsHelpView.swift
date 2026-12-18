import SwiftUI

/// Passo a passo da automação do Atalhos que copia o peso do Apple Saúde para o app.
struct ShortcutsHelpView: View {
    @Environment(\.openURL) private var openURL

    private let steps: [(String, String)] = [
        ("clock", "No app Atalhos, abra Automação, toque em + e escolha \"Hora do Dia\". Escolha um horário depois da pesagem (ex.: 9:00), \"Diariamente\" e \"Executar Imediatamente\"."),
        ("heart.text.square", "Adicione a ação \"Encontrar Amostras de Saúde\". Tipo: Peso. Ordenar por: Data de Início, Mais Recentes Primeiro. Limite: 1."),
        ("scalemass", "Adicione a ação \"Registrar peso\" do HeavyFactor. Em Peso, toque e escolha \"Amostras de Saúde\" (se pedir, escolha \"Valor\"). Em Data, escolha \"Amostras de Saúde\" › \"Data de Início\"."),
        ("percent", "Opcional: repita os passos 2 e 3 com o tipo \"Percentual de Gordura Corporal\" e a ação \"Registrar % de gordura\"."),
        ("app.badge.checkmark", "Dica: crie uma segunda automação igual com o gatilho \"App › HeavyFactor › É Aberto\" para trazer o peso sempre que abrir o app."),
    ]

    var body: some View {
        Form {
            Section {
                Text("Instalado pelo AltStore, o iPhone não deixa o app falar direto com o Apple Saúde. O Atalhos tem acesso ao Saúde e entrega a pesagem para o app, que recalcula as metas sozinho.")
                    .font(.subheadline)
            }
            Section("Automação diária") {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                    Label {
                        Text("\(i + 1). \(step.1)").font(.subheadline)
                    } icon: {
                        Image(systemName: step.0).foregroundStyle(.tint)
                    }
                }
            }
            Section {
                Button("Abrir o Atalhos", systemImage: "arrow.up.forward.app") {
                    if let url = URL(string: "shortcuts://") { openURL(url) }
                }
            } footer: {
                Text("Na primeira vez, o Atalhos pede permissão para ler o peso no Saúde. A pesagem entra com o coração ao lado, como as do Saúde.")
            }
        }
        .navigationTitle("Saúde pelo Atalhos")
        .navigationBarTitleDisplayMode(.inline)
    }
}
