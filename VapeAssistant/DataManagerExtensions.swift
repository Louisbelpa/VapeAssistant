import Foundation
import SwiftUI

// MARK: - Extensions DataManager pour nouvelles fonctionnalités

extension DataManager {
    // DateFormatter en singleton pour éviter les recréations
    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM yyyy"
        formatter.locale = Locale(identifier: "fr_FR")
        return formatter
    }()
    
    private static let csvDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()
    
    // MARK: - Prédictions et estimations
    
    func estimatedDaysUntilResistanceChange() -> Int? {
        guard lastResistanceChange() != nil else { return nil }
        let daysSince = daysSinceLastResistanceChange() ?? 0
        return max(0, settings.resistanceChangeInterval - daysSince)
    }
    
    func estimatedDaysUntilLiquidRunsOut() -> Int? {
        let totalStock = liquids.reduce(0) { $0 + $1.totalVolumeMl }
        let dailyAvg = averageDailyConsumption(days: 30)
        guard dailyAvg > 0 else { return nil }
        return Int(totalStock / dailyAvg)
    }
    
    func estimatedDaysUntilCottonRunsOut() -> Int? {
        let totalCottons = totalCotons()
        guard totalCottons > 0 else { return nil }
        // Consommation moyenne de 2 cotons par jour
        let dailyConsumption = 2.0
        return Int(Double(totalCottons) / dailyConsumption)
    }
    
    func estimatedDaysUntilResistanceRunsOut() -> Int? {
        let totalResistances = totalResistancesInStock()
        guard totalResistances > 0 else { return nil }
        
        // Calculer la consommation moyenne de résistances par jour
        // Basé sur l'intervalle de changement configuré
        let interval = settings.resistanceChangeInterval
        guard interval > 0 else { return nil }
        
        // Si on change de résistance tous les X jours, on consomme 1/X résistance par jour
        let dailyConsumption = 1.0 / Double(interval)
        
        // Calculer combien de jours jusqu'à épuisement
        return Int(Double(totalResistances) / dailyConsumption)
    }
    
    func estimatedNextPurchaseDate() -> Date? {
        guard let days = estimatedDaysUntilResistanceChange() else { return nil }
        return Calendar.current.date(byAdding: .day, value: days, to: Date())
    }
    
    // MARK: - Alertes de stock bas
    
    func checkLowStock() -> (liquids: [Liquid], resistances: [Resistance], cottons: [Cotton]) {
        let lowLiquids = liquids.filter { $0.volume < Double(settings.lowStockThreshold) }
        let lowResistances = resistances.filter { 
            let threshold = $0.lowStockThreshold ?? settings.lowStockThreshold
            return $0.quantity <= threshold
        }
        let lowCottons = cottons.filter { $0.boxCount <= settings.lowStockThreshold }
        return (lowLiquids, lowResistances, lowCottons)
    }
    
    func hasLowStock() -> Bool {
        let (liquids, resistances, cottons) = checkLowStock()
        return !liquids.isEmpty || !resistances.isEmpty || !cottons.isEmpty
    }
    
    // MARK: - Objectifs personnels
    
    // Consommation pour un jour spécifique (sur 24h : de 00:00:00 à 23:59:59.999...)
    func consumptionForDate(_ date: Date) -> Double {
        let calendar = Calendar.current
        // Début du jour à 00:00:00
        let startOfDay = calendar.startOfDay(for: date)
        // Début du jour suivant à 00:00:00 (exclu, donc on couvre jusqu'à 23:59:59.999...)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) ?? startOfDay
        
        // Filtrer les consommations entre le début du jour et le début du jour suivant (exclu)
        // Cela couvre exactement 24 heures : de 00:00:00 à 23:59:59.999...
        return liquidConsumptions
            .filter { $0.date >= startOfDay && $0.date < endOfDay }
            .reduce(0) { $0 + $1.amount }
    }
    
    // Consommation d'aujourd'hui (sur 24h : de 00:00:00 à 23:59:59)
    func todayConsumption() -> Double {
        return consumptionForDate(Date())
    }
    
    // Progression de l'objectif quotidien pour aujourd'hui
    func todayGoalProgress() -> Double? {
        guard let goal = settings.dailyConsumptionGoal, goal > 0 else { return nil }
        let today = todayConsumption()
        return min(1.0, today / goal)
        }
        
    func dailyGoalProgress() -> Double? {
        guard let goal = settings.dailyConsumptionGoal, goal > 0 else { return nil }
        let today = todayConsumption() // Utiliser la consommation d'aujourd'hui
        return min(1.0, today / goal)
    }
    
    // Calculer la date du début de la semaine en cours (dernier lundi à minuit)
    func currentWeekStart() -> Date? {
        let calendar = Calendar.current
        let today = Date()
        
        // Trouver le jour de la semaine actuel (1 = dimanche, 2 = lundi, etc.)
        let weekday = calendar.component(.weekday, from: today)
        
        // Calculer le nombre de jours depuis le dernier lundi
        let daysSinceMonday: Int
        if weekday == 2 {
            // Aujourd'hui est lundi, le début de semaine est aujourd'hui
            daysSinceMonday = 0
        } else if weekday == 1 {
            // Aujourd'hui est dimanche, le début de semaine est il y a 6 jours (le lundi de cette semaine)
            daysSinceMonday = -6
        } else {
            // Pour les autres jours, calculer les jours depuis le dernier lundi
            // weekday: 3=mardi (1 jour), 4=mercredi (2 jours), 5=jeudi (3 jours), 6=vendredi (4 jours), 7=samedi (5 jours)
            daysSinceMonday = -(weekday - 2)
        }
        
        // Calculer la date du dernier lundi
        guard let lastMonday = calendar.date(byAdding: .day, value: daysSinceMonday, to: today) else {
            return nil
        }
        
        // Retourner le début du jour (minuit)
        return calendar.startOfDay(for: lastMonday)
    }
    
    // Consommation depuis le début de la semaine en cours (depuis le dernier lundi)
    func currentWeekConsumption() -> Double {
        guard let weekStart = currentWeekStart() else { return 0 }
        let now = Date()
        
        return liquidConsumptions
            .filter { $0.date >= weekStart && $0.date <= now }
            .reduce(0) { $0 + $1.amount }
    }
    
    func weeklyGoalProgress() -> Double? {
        guard let goal = settings.weeklyConsumptionGoal, goal > 0 else { return nil }
        let weekly = currentWeekConsumption()
        return min(1.0, weekly / goal)
    }
    
    // Calculer la date du prochain reset de l'objectif hebdomadaire (prochain lundi)
    func nextWeeklyGoalResetDate() -> Date? {
        let calendar = Calendar.current
        let today = Date()
        
        // Trouver le jour de la semaine actuel (1 = dimanche, 2 = lundi, etc.)
        let weekday = calendar.component(.weekday, from: today)
        
        // Calculer le nombre de jours jusqu'au prochain lundi
        // Si on est lundi (weekday = 2), le prochain lundi est dans 7 jours
        // Sinon, calculer les jours restants jusqu'au prochain lundi
        let daysUntilMonday: Int
        if weekday == 2 {
            // Aujourd'hui est lundi, le prochain reset est dans 7 jours
            daysUntilMonday = 7
        } else if weekday == 1 {
            // Aujourd'hui est dimanche, le prochain reset est demain (lundi)
            daysUntilMonday = 1
        } else {
            // Pour les autres jours, calculer les jours jusqu'au prochain lundi
            // weekday: 3=mardi, 4=mercredi, 5=jeudi, 6=vendredi, 7=samedi
            daysUntilMonday = 9 - weekday // 9 - 3 = 6 (mardi -> lundi), 9 - 7 = 2 (samedi -> lundi)
        }
        
        // Calculer la date du prochain lundi à minuit
        guard let nextMonday = calendar.date(byAdding: .day, value: daysUntilMonday, to: today) else {
            return nil
        }
        
        // Retourner le début du jour (minuit)
        return calendar.startOfDay(for: nextMonday)
    }
    
    func isOverDailyGoal() -> Bool {
        guard let goal = settings.dailyConsumptionGoal, goal > 0 else { return false }
        let today = todayConsumption() // Utiliser la consommation d'aujourd'hui
        return today > goal
    }
    
    func isOverWeeklyGoal() -> Bool {
        guard let goal = settings.weeklyConsumptionGoal, goal > 0 else { return false }
        let weekly = currentWeekConsumption()
        return weekly > goal
    }
    
    // Historique des objectifs quotidiens
    func dailyGoalHistory(days: Int = 30) -> [(date: Date, consumption: Double, goal: Double?, progress: Double?)] {
        var history: [(date: Date, consumption: Double, goal: Double?, progress: Double?)] = []
        let calendar = Calendar.current
        let goal = settings.dailyConsumptionGoal
        
        for i in 0..<days {
            guard let date = calendar.date(byAdding: .day, value: -i, to: Date()) else { continue }
            let consumption = consumptionForDate(date)
            let progress: Double?
            if let goal = goal, goal > 0 {
                progress = consumption / goal // Permettre les valeurs > 1.0 pour les dépassements
            } else {
                progress = nil
            }
            history.append((date: date, consumption: consumption, goal: goal, progress: progress))
        }
        
        return history
    }
    
    // MARK: - Statistiques avancées
    
    func consumptionByDayOfWeek() -> [Int: Double] {
        var result: [Int: Double] = [:]
        for consumption in liquidConsumptions {
            let weekday = Calendar.current.component(.weekday, from: consumption.date)
            result[weekday, default: 0] += consumption.amount
        }
        return result
    }
    
    func peakConsumptionDay() -> (day: String, amount: Double)? {
        let byDay = consumptionByDayOfWeek()
        guard let max = byDay.max(by: { $0.value < $1.value }) else { return nil }
        let dayNames = ["Dim", "Lun", "Mar", "Mer", "Jeu", "Ven", "Sam"]
        return (dayNames[max.key - 1], max.value)
    }
    
    func monthlyComparison() -> [(month: String, amount: Double)] {
        let calendar = Calendar.current
        let now = Date()
        var result: [(month: String, amount: Double)] = []
        
        for i in 0..<6 {
            guard let monthDate = calendar.date(byAdding: .month, value: -i, to: now),
                  let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: monthDate)),
                  let monthEnd = calendar.date(byAdding: DateComponents(month: 1, day: -1), to: monthStart) else {
                continue
            }
            
            let monthConsumption = liquidConsumptions
                .filter { $0.date >= monthStart && $0.date <= monthEnd }
                .reduce(0) { $0 + $1.amount }
            
            // DateFormatter en singleton pour éviter les recréations
            let formatter = Self.monthFormatter
            result.append((formatter.string(from: monthDate), monthConsumption))
        }
        
        return result.reversed()
    }
    
    func consumptionTrend() -> Trend {
        let last7 = totalConsumption(days: 7)
        let calendar = Calendar.current
        let now = Date()
        guard let date14DaysAgo = calendar.date(byAdding: .day, value: -14, to: now),
              let date7DaysAgo = calendar.date(byAdding: .day, value: -7, to: now) else {
            return .stable
        }
        let previous7 = liquidConsumptions
            .filter { $0.date >= date14DaysAgo && $0.date < date7DaysAgo }
            .reduce(0) { $0 + $1.amount }
        
        if last7 > previous7 * 1.1 {
            return .increasing
        } else if last7 < previous7 * 0.9 {
            return .decreasing
        } else {
            return .stable
        }
    }
    
    enum Trend {
        case increasing, decreasing, stable
    }
    
    // MARK: - Données pour graphiques
    
    func consumptionDataPoints(days: Int = 30) -> [(date: Date, amount: Double)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let cutoffDate = calendar.date(byAdding: .day, value: -days, to: today) ?? today
        
        // Filtrer les consommations dans la période
        let filtered = liquidConsumptions.filter { consumption in
            let consumptionDay = calendar.startOfDay(for: consumption.date)
            return consumptionDay >= cutoffDate && consumptionDay <= today
        }
        
        // Pour les périodes longues, agréger par semaine ou par plusieurs jours
        if days > 30 {
            // Agréger par semaine pour 90 jours
        let grouped = Dictionary(grouping: filtered) { consumption in
                // Obtenir le début de la semaine pour cette consommation
                let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: consumption.date)
                return calendar.date(from: components) ?? calendar.startOfDay(for: consumption.date)
        }
        
            var weeklyAmounts: [Date: Double] = [:]
            for (weekStart, consumptions) in grouped {
                weeklyAmounts[weekStart] = consumptions.reduce(0) { $0 + $1.amount }
            }
            
            // Créer un point par semaine
            var result: [(date: Date, amount: Double)] = []
            var currentDate = cutoffDate
            // Aligner sur le début de la semaine
            let startComponents = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: currentDate)
            if let weekStart = calendar.date(from: startComponents) {
                currentDate = weekStart
            }
            
            while currentDate <= today {
                let amount = weeklyAmounts[currentDate] ?? 0.0
                result.append((date: currentDate, amount: amount))
                
                guard let nextWeek = calendar.date(byAdding: .weekOfYear, value: 1, to: currentDate) else {
                    break
                }
                currentDate = nextWeek
            }
            
            return result
        } else if days > 7 {
            // Pour 30 jours, agréger par 2 jours pour réduire le nombre de points
            let grouped = Dictionary(grouping: filtered) { consumption in
                let day = calendar.startOfDay(for: consumption.date)
                let daysSinceCutoff = calendar.dateComponents([.day], from: cutoffDate, to: day).day ?? 0
                let groupedDay = daysSinceCutoff / 2 * 2 // Grouper par paires de jours
                return calendar.date(byAdding: .day, value: groupedDay, to: cutoffDate) ?? day
            }
            
            var dailyAmounts: [Date: Double] = [:]
            for (date, consumptions) in grouped {
                dailyAmounts[date] = consumptions.reduce(0) { $0 + $1.amount }
            }
            
            // Créer un point tous les 2 jours
            var result: [(date: Date, amount: Double)] = []
            var currentDate = cutoffDate
            
            while currentDate <= today {
                let amount = dailyAmounts[currentDate] ?? 0.0
                result.append((date: currentDate, amount: amount))
                
                guard let nextDate = calendar.date(byAdding: .day, value: 2, to: currentDate) else {
                    break
                }
                currentDate = nextDate
            }
            
            return result
        } else {
            // Pour 7 jours, afficher tous les jours
            let grouped = Dictionary(grouping: filtered) { consumption in
                calendar.startOfDay(for: consumption.date)
            }
            
            var dailyAmounts: [Date: Double] = [:]
            for (date, consumptions) in grouped {
                dailyAmounts[date] = consumptions.reduce(0) { $0 + $1.amount }
            }
            
            // Créer un point de données pour chaque jour de la période (même si 0)
            var result: [(date: Date, amount: Double)] = []
            var currentDate = cutoffDate
            
            while currentDate <= today {
                let amount = dailyAmounts[currentDate] ?? 0.0
                result.append((date: currentDate, amount: amount))
                
                guard let nextDate = calendar.date(byAdding: .day, value: 1, to: currentDate) else {
                    break
                }
                currentDate = nextDate
            }
            
            return result
        }
    }
    
    // MARK: - Export/Import
    
    func exportData() -> AppData {
        return AppData(
            liquids: liquids,
            resistances: resistances,
            cottons: cottons,
            liquidConsumptions: liquidConsumptions,
            resistanceChanges: resistanceChanges,
            settings: settings,
            tankState: tankState,
            exportDate: Date()
        )
    }
    
    func importData(_ data: AppData) {
        liquids = data.liquids
        resistances = data.resistances
        cottons = data.cottons
        liquidConsumptions = data.liquidConsumptions
        resistanceChanges = data.resistanceChanges
        settings = data.settings
        tankState = data.tankState
        saveData()
    }
    
    func exportToJSON() -> Data? {
        let appData = exportData()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(appData)
    }
    
    func exportToCSV() -> String {
        var csv = "Date,Liquide,Quantité (ml)\n"
        let formatter = Self.csvDateFormatter
        for consumption in liquidConsumptions.sorted(by: { $0.date > $1.date }) {
            csv += "\(formatter.string(from: consumption.date)),\(consumption.liquidName),\(consumption.amount)\n"
        }
        return csv
    }
    
    func importFromJSON(_ data: Data) -> Bool {
        let decoder = JSONDecoder()
        // Accepter à la fois ISO8601 (chaînes) et timestamps numériques (secondes depuis ref. Swift = 1er janv. 2001)
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            if let string = try? container.decode(String.self) {
                // Format ISO8601
                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                if let date = formatter.date(from: string) { return date }
                formatter.formatOptions = [.withInternetDateTime]
                if let date = formatter.date(from: string) { return date }
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Date ISO8601 invalide: \(string)")
            }
            if let secondsSinceRef = try? container.decode(Double.self) {
                return Date(timeIntervalSinceReferenceDate: secondsSinceRef)
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Date attendue en chaîne ISO8601 ou nombre")
        }
        
        do {
            // Essayer de décoder avec la structure complète
            let appData = try decoder.decode(AppData.self, from: data)
            importData(appData)
            return true
        } catch {
            // Si le décodage échoue, essayer avec une structure partielle (anciens fichiers)
            // qui pourrait ne pas avoir badges et challenges
            do {
                // Créer une structure temporaire pour les anciens formats
                struct LegacyAppData: Codable {
                    var liquids: [Liquid]
                    var resistances: [Resistance]
                    var cottons: [Cotton]
                    var liquidConsumptions: [LiquidConsumption]
                    var resistanceChanges: [ResistanceChange]
                    var settings: AppSettings
                    var tankState: TankState
                    var badges: [Badge]?
                    var challenges: [Challenge]?
                    var exportDate: Date
                }
                
                let legacyData = try decoder.decode(LegacyAppData.self, from: data)
                
                // Convertir en AppData avec valeurs par défaut pour les champs manquants
                let appData = AppData(
                    liquids: legacyData.liquids,
                    resistances: legacyData.resistances,
                    cottons: legacyData.cottons,
                    liquidConsumptions: legacyData.liquidConsumptions,
                    resistanceChanges: legacyData.resistanceChanges,
                    settings: legacyData.settings,
                    tankState: legacyData.tankState,
                    badges: legacyData.badges ?? [],
                    challenges: legacyData.challenges ?? [],
                    exportDate: legacyData.exportDate
                )
                
                importData(appData)
                return true
            } catch {
                // Si même le format legacy échoue, retourner false
                print("Erreur d'import JSON: \(error)")
                return false
            }
        }
    }
}

