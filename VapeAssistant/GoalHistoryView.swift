import SwiftUI

struct GoalHistoryView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var selectedDays: Int
    @State private var refreshDate = Date()
    
    init(initialDays: Int = 30) {
        _selectedDays = State(initialValue: initialDays)
    }
    
    var history: [(date: Date, consumption: Double, goal: Double?, progress: Double?)] {
        _ = refreshDate // Forcer le rafraîchissement
        return dataManager.dailyGoalHistory(days: selectedDays)
    }
    
    // Compter les jours avec des consommations réelles (non nulles)
    var daysWithData: Int {
        history.filter { $0.consumption > 0 }.count
    }
    
    // Vérifier si on a assez de données pour la période sélectionnée
    var hasEnoughData: Bool {
        if selectedDays == 7 {
            return true // Toujours afficher pour 7 jours
        }
        // Pour 30j et 90j, vérifier qu'on a au moins 50% des jours avec des données
        return daysWithData >= (selectedDays / 2)
    }
    
    var body: some View {
        Group {
            ThemedList {
                // Sélecteur de période
                Section {
                    Picker("Période", selection: $selectedDays) {
                        Text("7 jours").tag(7)
                        Text("30 jours").tag(30)
                        Text("90 jours").tag(90)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Période")
                }
                
                if !hasEnoughData && (selectedDays == 30 || selectedDays == 90) {
                    Section {
                        ContentUnavailableView {
                            Label("Données insuffisantes", systemImage: "chart.bar.doc.horizontal")
                        } description: {
                            Text("Il manque des données pour analyser cette période. Revenez lorsque vous aurez plus de consommations enregistrées.")
                        }
                    }
                } else if dataManager.dailyGoal() != nil {
                    // Statistiques globales
                    Section {
                        // Compte tous les jours où l'objectif est atteint exactement (== 100%)
                        let completedDays = history.filter { ($0.progress ?? 0) == 1.0 }.count
                        // Compte tous les jours où l'objectif est dépassé (> 100%)
                        let exceededDays = history.filter { ($0.progress ?? 0) > 1.0 }.count
                        // Compte tous les jours où la consommation est inférieure à l'objectif (< 100%)
                        let underDays = history.filter { ($0.progress ?? 0) < 1.0 }.count
                        let averageProgress = history.compactMap { $0.progress }.reduce(0, +) / Double(history.count)
                        
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Pile sur l'objectif")
                                    .font(.subheadline)
                                    .foregroundColor(Theme.muted)
                                Text("\(completedDays) / \(history.count)")
                                    .font(.title2)
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title)
                                .foregroundColor(Theme.accent)
                        }
                        .padding(.vertical, 4)
                        
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Sous l'objectif")
                                    .font(.subheadline)
                                    .foregroundColor(Theme.muted)
                                Text("\(underDays) / \(history.count)")
                                    .font(.title2)
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.title)
                                .foregroundColor(Theme.accent)
                        }
                        .padding(.vertical, 4)
                        
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Objectif dépassé")
                                    .font(.subheadline)
                                    .foregroundColor(Theme.muted)
                                Text("\(exceededDays) / \(history.count)")
                                    .font(.title2)
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.title)
                                .foregroundColor(Theme.warning)
                        }
                        .padding(.vertical, 4)
                        
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Moyenne de progression")
                                    .font(.subheadline)
                                    .foregroundColor(Theme.muted)
                                Text(String(format: "%.0f%%", locale: Locale(identifier: "fr_FR"), averageProgress * 100))
                                    .font(.title2)
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .font(.title)
                                .foregroundColor(Theme.accent)
                        }
                        .padding(.vertical, 4)
                    } header: {
                        Text("Statistiques")
                    }
                    
                    // Historique détaillé
                    Section {
                        if history.isEmpty {
                            Text("Aucune donnée disponible")
                                .foregroundColor(Theme.muted)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 20)
                        } else {
                            ForEach(history, id: \.date) { day in
                                GoalHistoryRow(
                                    date: day.date,
                                    consumption: day.consumption,
                                    goal: day.goal,
                                    progress: day.progress
                                )
                            }
                        }
                    } header: {
                        Text("Historique")
                    }
                }
            }
            .navigationTitle("Anciens objectifs")
            .onAppear {
                refreshDate = Date()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                let calendar = Calendar.current
                let now = Date()
                if !calendar.isDate(refreshDate, inSameDayAs: now) {
                    refreshDate = now
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("QuickActionPerformed"))) { _ in
                refreshDate = Date()
            }
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
                let calendar = Calendar.current
                let now = Date()
                if !calendar.isDate(refreshDate, inSameDayAs: now) {
                    refreshDate = now
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                // Mise à jour immédiate quand le jour change (à minuit)
                refreshDate = Date()
            }
        }
    }
}

struct GoalHistoryRow: View {
    let date: Date
    let consumption: Double
    let goal: Double?
    let progress: Double?
    
    var isToday: Bool {
        Calendar.current.isDateInToday(date)
    }
    
    // DateFormatter en singleton pour éviter les recréations
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE d MMM"
        formatter.locale = Locale(identifier: "fr_FR")
        return formatter
    }()
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(isToday ? "Aujourd’hui" : Self.dateFormatter.string(from: date))
                    .font(.headline)
                    .foregroundColor(isToday ? Theme.accent : .primary)
                Spacer()
                if let progress = progress {
                    let percentage = Int(progress * 100)
                    Text("\(percentage)%")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(progressColor(progress))
                }
            }
            
            if let goal = goal, goal > 0 {
                HStack {
                    Text(consumption.formattedVolume())
                        .font(.subheadline)
                        .foregroundColor(Theme.muted)
                    Text("/")
                        .font(.subheadline)
                        .foregroundColor(Theme.muted)
                    Text(goal.formattedVolume())
                        .font(.subheadline)
                        .foregroundColor(Theme.muted)
                }
                
                ProgressView(value: min(1.0, progress ?? 0))
                    .tint(progressColor(progress ?? 0))
            } else {
                Text(String(format: "%.1f ml", locale: Locale(identifier: "fr_FR"), consumption))
                    .font(.subheadline)
                    .foregroundColor(Theme.muted)
            }
        }
        .padding(.vertical, 4)
    }
    
    func progressColor(_ progress: Double) -> Color {
        if progress > 1.0 {
            return Theme.warning // Dépassement de l'objectif
        } else if progress >= 1.0 {
            return Theme.accent // Objectif atteint exactement
        } else if progress >= 0.75 {
            return Theme.accent
        } else if progress >= 0.5 {
            return Theme.accent
        } else {
            return Theme.warning
        }
    }
}

#Preview {
    GoalHistoryView()
        .environmentObject(DataManager.shared)
}

