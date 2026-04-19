import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var resistanceChangeInterval: Int = 7
    @State private var tankCapacity: Double = 2.0
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(
                        "Changer tous les \(resistanceChangeInterval) jours",
                        value: $resistanceChangeInterval,
                        in: 1...30
                    )
                    .onChange(of: resistanceChangeInterval) { _, newValue in
                        dataManager.settings.resistanceChangeInterval = newValue
                        dataManager.saveDataIfNeeded()
                    }
                } header: {
                    Text("Résistance")
                } footer: {
                    Text("Intervalle de changement de résistance en jours.")
                }
                
                Section {
                    StepperTextField(
                        title: "Capacité",
                        value: $tankCapacity,
                        in: 0.1...10.0,
                        step: 0.1,
                        unit: "ml"
                    )
                    .onChange(of: tankCapacity) { _, newValue in
                                dataManager.settings.tankCapacity = newValue
                        dataManager.saveDataIfNeeded()
                            }
                } header: {
                    Text("Tank")
                } footer: {
                    Text("Utilisez les boutons +/- ou saisissez directement une valeur (virgule ou point acceptés)")
                }
                
                Section {
                    Toggle("Défis et badges", isOn: Binding(
                        get: { dataManager.settings.enableChallenges },
                        set: { newValue in
                            dataManager.settings.enableChallenges = newValue
                            dataManager.saveDataIfNeeded()
                        }
                    ))
                } header: {
                    Text("Gamification")
                } footer: {
                    Text("Activez ou désactivez les défis et badges. L'onglet sera masqué si désactivé.")
                }
                
            }
            .navigationTitle("Paramètres")
            .onAppear {
                resistanceChangeInterval = dataManager.settings.resistanceChangeInterval
                tankCapacity = dataManager.settings.tankCapacity
            }
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(DataManager.shared)
}

