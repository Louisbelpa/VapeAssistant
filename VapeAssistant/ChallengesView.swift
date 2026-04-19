import SwiftUI

struct ChallengesView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var selectedTab = 0 // 0 = Défis, 1 = Badges
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Sélecteur d'onglets
                Picker("", selection: $selectedTab) {
                    Text("Défis").tag(0)
                    Text("Badges").tag(1)
                }
                .pickerStyle(.segmented)
                .padding()
                
                if selectedTab == 0 {
                    ChallengesTabView()
                        .environmentObject(dataManager)
                } else {
                    BadgesTabView()
                        .environmentObject(dataManager)
                }
            }
            .navigationTitle("Défis")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}

// MARK: - Vue des Défis
struct ChallengesTabView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showingCreateChallenge = false
    
    var activeChallenges: [Challenge] {
        dataManager.challenges.filter { $0.isActive && !$0.isCompleted }
    }
    
    var completedChallenges: [Challenge] {
        dataManager.challenges.filter { $0.isCompleted }
    }
    
    var body: some View {
        List {
            // Défis actifs
            if !activeChallenges.isEmpty {
                Section {
                    ForEach(activeChallenges) { challenge in
                        ChallengeRow(challenge: challenge)
                            .environmentObject(dataManager)
                    }
                    .onDelete { indexSet in
                        let challengesToDelete = indexSet.map { activeChallenges[$0] }
                        for challenge in challengesToDelete {
                            dataManager.deleteChallenge(challenge)
                        }
                    }
                } header: {
                    Text("Défis en cours")
                }
            }
            
            // Défis complétés
            if !completedChallenges.isEmpty {
                Section {
                    ForEach(completedChallenges) { challenge in
                        ChallengeRow(challenge: challenge)
                            .environmentObject(dataManager)
                    }
                    .onDelete { indexSet in
                        let challengesToDelete = indexSet.map { completedChallenges[$0] }
                        for challenge in challengesToDelete {
                            dataManager.deleteChallenge(challenge)
                        }
                    }
                } header: {
                    Text("Défis complétés")
                }
            }
            
            // Bouton pour créer un défi
            Section {
                Button {
                    showingCreateChallenge = true
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text("Créer un nouveau défi")
                    }
                }
            }
            
            // Défis suggérés
            Section {
                SuggestedChallengesView()
                    .environmentObject(dataManager)
            } header: {
                Text("Défis suggérés")
            }
        }
        .environment(\.locale, Locale(identifier: "fr_FR"))
        .sheet(isPresented: $showingCreateChallenge) {
            CreateChallengeView()
                .environmentObject(dataManager)
        }
    }
}

// MARK: - Ligne de défi
struct ChallengeRow: View {
    let challenge: Challenge
    @EnvironmentObject var dataManager: DataManager
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(challenge.name)
                        .font(.headline)
                    
                    Text(challenge.description)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                if challenge.isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.title2)
                } else {
                    Image(systemName: challengeIcon(for: challenge.type))
                        .foregroundColor(challengeColor(for: challenge.type))
                        .font(.title2)
                }
            }
            
            // Barre de progression
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Progression")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(Int(challenge.progressPercentage * 100))%")
                        .font(.caption)
                        .fontWeight(.semibold)
                }
                
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.gray.opacity(0.2))
                            .frame(height: 8)
                        
                        RoundedRectangle(cornerRadius: 4)
                            .fill(challengeColor(for: challenge.type))
                            .frame(width: geometry.size.width * challenge.progressPercentage, height: 8)
                    }
                }
                .frame(height: 8)
                
                HStack {
                    if challenge.type == .reduceConsumption {
                        // Pour les défis de réduction, afficher en pourcentage
                        Text(String(format: "%.1f%% / %.1f%%", challenge.currentProgress, challenge.target))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else if challenge.type == .streak || challenge.type == .consistency {
                        // Pour les défis de série et consistance, afficher en nombre de jours
                        Text("\(Int(challenge.currentProgress)) / \(Int(challenge.target)) jour\(Int(challenge.target) > 1 ? "s" : "")")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        // Pour les défis d'objectif, afficher en ml
                        Text("\(challenge.currentProgress.formattedVolume()) / \(challenge.target.formattedVolume())")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    if let daysRemaining = challenge.daysRemaining, !challenge.isCompleted {
                        Text("\(daysRemaining) jour\(daysRemaining > 1 ? "s" : "") restant\(daysRemaining > 1 ? "s" : "")")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
    
    private func challengeIcon(for type: ChallengeType) -> String {
        switch type {
        case .reduceConsumption: return "arrow.down.circle.fill"
        case .streak: return "flame.fill"
        case .goal: return "target"
        case .consistency: return "chart.line.uptrend.xyaxis"
        }
    }
    
    private func challengeColor(for type: ChallengeType) -> Color {
        switch type {
        case .reduceConsumption: return .green
        case .streak: return .orange
        case .goal: return .blue
        case .consistency: return .purple
        }
    }
}

// MARK: - Défis suggérés
struct SuggestedChallengesView: View {
    @EnvironmentObject var dataManager: DataManager
    
    var body: some View {
        let suggestions = dataManager.getSuggestedChallenges()
        
        ForEach(suggestions, id: \.id) { suggestion in
            Button {
                dataManager.createChallenge(from: suggestion)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(suggestion.name)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundColor(.primary)
                        
                        Text(suggestion.description)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    Image(systemName: "plus.circle")
                        .foregroundColor(.blue)
                }
            }
        }
    }
}

// MARK: - Vue des Badges
struct BadgesTabView: View {
    @EnvironmentObject var dataManager: DataManager
    
    var unlockedBadges: [Badge] {
        dataManager.badges.filter { $0.isUnlocked }.sorted { ($0.unlockedDate ?? Date.distantPast) > ($1.unlockedDate ?? Date.distantPast) }
    }
    
    var lockedBadges: [Badge] {
        dataManager.badges.filter { !$0.isUnlocked }
    }
    
    var body: some View {
        List {
            // Statistiques
            Section {
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(unlockedBadges.count)")
                            .font(.title)
                            .fontWeight(.bold)
                        Text("Badges débloqués")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    VStack(alignment: .trailing) {
                        Text("\(dataManager.badges.count)")
                            .font(.title)
                            .fontWeight(.bold)
                        Text("Total")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            
            // Badges débloqués
            if !unlockedBadges.isEmpty {
                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))], spacing: 20) {
                        ForEach(unlockedBadges) { badge in
                            BadgeCard(badge: badge, isUnlocked: true)
                        }
                    }
                } header: {
                    Text("Badges débloqués")
                }
            }
            
            // Badges verrouillés
            if !lockedBadges.isEmpty {
                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))], spacing: 20) {
                        ForEach(lockedBadges) { badge in
                            BadgeCard(badge: badge, isUnlocked: false)
                        }
                    }
                } header: {
                    Text("Badges à débloquer")
                }
            }
        }
    }
}

// MARK: - Carte de badge
struct BadgeCard: View {
    let badge: Badge
    let isUnlocked: Bool
    
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(isUnlocked ? badge.color.opacity(0.2) : Color.gray.opacity(0.1))
                    .frame(width: 70, height: 70)
                
                Image(systemName: badge.icon)
                    .font(.system(size: 32))
                    .foregroundColor(isUnlocked ? badge.color : .gray.opacity(0.5))
            }
            
            Text(badge.name)
                .font(.caption)
                .fontWeight(.medium)
                .multilineTextAlignment(.center)
                .foregroundColor(isUnlocked ? .primary : .secondary)
                .lineLimit(2)
            
            if !isUnlocked && badge.progress > 0 {
                ProgressView(value: badge.progress)
                    .progressViewStyle(LinearProgressViewStyle())
            }
        }
        .frame(width: 80)
    }
}

// MARK: - Vue de création de défi
struct CreateChallengeView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    
    @State private var challengeName = ""
    @State private var challengeDescription = ""
    @State private var selectedType: ChallengeType = .reduceConsumption
    @State private var targetValue: Double = 10.0 // Valeur par défaut pour réduction
    @State private var durationDays: Int = 7
    
    // Mettre à jour la valeur par défaut selon le type
    private func updateDefaultValues(for type: ChallengeType) {
        switch type {
        case .reduceConsumption:
            targetValue = 10.0
        case .streak, .consistency:
            targetValue = 7.0
        case .goal:
            let avg = dataManager.averageDailyConsumption(days: 7)
            targetValue = max(1.0, avg * 7) // 7 jours de moyenne, minimum 1 ml
        }
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nom du défi", text: $challengeName)
                    TextField("Description", text: $challengeDescription, axis: .vertical)
                        .lineLimit(3...6)
                } header: {
                    Text("Informations")
                }
                
                Section {
                    Picker("", selection: $selectedType) {
                        Text("Réduire ma consommation moyenne").tag(ChallengeType.reduceConsumption)
                        Text("Atteindre mon objectif X jours de suite").tag(ChallengeType.streak)
                        Text("Consommer moins de X ml sur Y jours").tag(ChallengeType.goal)
                        Text("Enregistrer ma consommation X jours consécutifs").tag(ChallengeType.consistency)
                    }
                    .onChange(of: selectedType) { _, newType in
                        updateDefaultValues(for: newType)
                    }
                } header: {
                    Text("Type de défi")
                } footer: {
                    Text(challengeTypeDescription(for: selectedType))
                }
                
                Section {
                    if selectedType == .reduceConsumption {
                        HStack {
                            Text("Réduction cible")
                            Spacer()
                            Stepper("\(String(format: "%.1f", targetValue))%", value: $targetValue, in: 1...100, step: 1.0)
                        }
                    } else if selectedType == .goal {
                        HStack {
                            Text("Consommation max")
                            Spacer()
                            Stepper("\(targetValue.formattedVolume())", value: $targetValue, in: 0...1000, step: 0.1)
                        }
                    } else {
                        // Pour streak et consistency, la cible est le nombre de jours
                        HStack {
                            Text("Nombre de jours")
                            Spacer()
                            Stepper("\(Int(targetValue)) jour\(Int(targetValue) > 1 ? "s" : "")", value: $targetValue, in: 1...90, step: 1.0)
                        }
                    }
                    
                    if selectedType != .streak && selectedType != .consistency {
                        HStack {
                            Text("Durée du défi")
                            Spacer()
                            Stepper("\(durationDays) jour\(durationDays > 1 ? "s" : "")", value: $durationDays, in: 1...90)
                        }
                    }
                } header: {
                    Text("Paramètres")
                }
            }
            .navigationTitle("Nouveau défi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Créer") {
                        createChallenge()
                    }
                    .disabled((selectedType == .reduceConsumption && targetValue <= 0) || 
                              (selectedType != .reduceConsumption && targetValue <= 0))
                }
            }
        }
    }
    
    private func createChallenge() {
        let endDate: Date?
        // Pour streak et consistency, pas de date de fin (défi continu jusqu'à atteinte de l'objectif)
        if selectedType == .streak || selectedType == .consistency {
            endDate = nil
        } else {
            endDate = Calendar.current.date(byAdding: .day, value: durationDays, to: Date())
        }
        
        let challenge = Challenge(
            name: challengeName.isEmpty ? defaultChallengeName(for: selectedType) : challengeName,
            description: challengeDescription.isEmpty ? defaultChallengeDescription(for: selectedType, target: targetValue, duration: durationDays) : challengeDescription,
            type: selectedType,
            target: targetValue,
            startDate: Date(),
            endDate: endDate
        )
        dataManager.addChallenge(challenge)
        dismiss()
    }
    
    private func defaultChallengeName(for type: ChallengeType) -> String {
        switch type {
        case .reduceConsumption: return "Réduire ma consommation"
        case .streak: return "Série d'objectifs"
        case .goal: return "Limite de consommation"
        case .consistency: return "Suivi régulier"
        }
    }
    
    private func defaultChallengeDescription(for type: ChallengeType, target: Double, duration: Int) -> String {
        switch type {
        case .reduceConsumption:
            return "Réduire ma consommation moyenne de \(String(format: "%.1f", target))% sur \(duration) jour\(duration > 1 ? "s" : "")"
        case .streak:
            return "Atteindre mon objectif quotidien \(Int(target)) jour\(Int(target) > 1 ? "s" : "") consécutif\(Int(target) > 1 ? "s" : "")"
        case .goal:
            return "Consommer moins de \(target.formattedVolume()) sur \(duration) jour\(duration > 1 ? "s" : "")"
        case .consistency:
            return "Enregistrer ma consommation \(Int(target)) jour\(Int(target) > 1 ? "s" : "") consécutif\(Int(target) > 1 ? "s" : "")"
        }
    }
    
    private func challengeTypeDescription(for type: ChallengeType) -> String {
        switch type {
        case .reduceConsumption:
            return "Compare votre consommation moyenne depuis le début du défi avec la période équivalente précédente"
        case .streak:
            return "Atteignez votre objectif quotidien un certain nombre de jours consécutifs"
        case .goal:
            return "Ne dépassez pas une consommation totale sur une période donnée"
        case .consistency:
            return "Enregistrez votre consommation un certain nombre de jours consécutifs (même si c'est 0 ml)"
        }
    }
}

#Preview {
    ChallengesView()
        .environmentObject(DataManager.shared)
}

