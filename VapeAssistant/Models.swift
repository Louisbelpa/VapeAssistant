import Foundation
import SwiftUI

// Modèle pour un liquide
struct Liquid: Identifiable, Codable {
    let id: UUID
    var name: String
    var brand: String
    var volume: Double // Nombre de fioles (pour compatibilité avec l'existant)
    var volumePerBottle: Double? // Volume en ml par fiole (ex: 10ml, 50ml)
    var nicotineStrength: Double? // en mg/ml
    var purchaseDate: Date?
    var expiryDate: Date?
    var notes: String? // Notes personnelles
    var rating: Int? // Note de 1 à 5
    var flavorProfile: String? // Profil de goût
    var colorName: String? // Nom de la couleur pour l'icône (ex: "blue", "red", "green", etc.)
    var isNicotineSalt: Bool // Indique si le liquide est en sel de nicotine
    var isFavorite: Bool // Indique si le liquide est en favoris
    
    enum CodingKeys: String, CodingKey {
        case id, name, brand, volume, volumePerBottle, nicotineStrength
        case purchaseDate, expiryDate, notes, rating, flavorProfile
        case colorName, isNicotineSalt, isFavorite
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        brand = try container.decode(String.self, forKey: .brand)
        volume = try container.decode(Double.self, forKey: .volume)
        volumePerBottle = try container.decodeIfPresent(Double.self, forKey: .volumePerBottle)
        nicotineStrength = try container.decodeIfPresent(Double.self, forKey: .nicotineStrength)
        purchaseDate = try container.decodeIfPresent(Date.self, forKey: .purchaseDate)
        expiryDate = try container.decodeIfPresent(Date.self, forKey: .expiryDate)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        rating = try container.decodeIfPresent(Int.self, forKey: .rating)
        flavorProfile = try container.decodeIfPresent(String.self, forKey: .flavorProfile)
        colorName = try container.decodeIfPresent(String.self, forKey: .colorName)
        isNicotineSalt = try container.decodeIfPresent(Bool.self, forKey: .isNicotineSalt) ?? false
        isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(brand, forKey: .brand)
        try container.encode(volume, forKey: .volume)
        try container.encodeIfPresent(volumePerBottle, forKey: .volumePerBottle)
        try container.encodeIfPresent(nicotineStrength, forKey: .nicotineStrength)
        try container.encodeIfPresent(purchaseDate, forKey: .purchaseDate)
        try container.encodeIfPresent(expiryDate, forKey: .expiryDate)
        try container.encodeIfPresent(notes, forKey: .notes)
        try container.encodeIfPresent(rating, forKey: .rating)
        try container.encodeIfPresent(flavorProfile, forKey: .flavorProfile)
        try container.encodeIfPresent(colorName, forKey: .colorName)
        try container.encode(isNicotineSalt, forKey: .isNicotineSalt)
        try container.encode(isFavorite, forKey: .isFavorite)
    }
    
    // Volume total en ml (calculé)
    var totalVolumeMl: Double {
        if let volumePerBottle = volumePerBottle {
            return volume * volumePerBottle
        }
        // Par défaut, on suppose 10ml par fiole si non spécifié
        return volume * 10.0
    }
    
    init(id: UUID = UUID(), name: String, brand: String, volume: Double, volumePerBottle: Double? = nil, nicotineStrength: Double? = nil, purchaseDate: Date? = nil, expiryDate: Date? = nil, notes: String? = nil, rating: Int? = nil, flavorProfile: String? = nil, colorName: String? = nil, isNicotineSalt: Bool = false, isFavorite: Bool = false) {
        self.id = id
        self.name = name
        self.brand = brand
        self.volume = volume
        self.volumePerBottle = volumePerBottle
        self.nicotineStrength = nicotineStrength
        self.purchaseDate = purchaseDate
        self.expiryDate = expiryDate
        self.notes = notes
        self.rating = rating
        self.flavorProfile = flavorProfile
        self.colorName = colorName
        self.isNicotineSalt = isNicotineSalt
        self.isFavorite = isFavorite
    }
    
    // Propriété calculée pour obtenir la couleur
    var iconColor: Color {
        guard let colorName = colorName else { return .blue }
        return LiquidColorHelper.color(from: colorName)
    }
}

// Modèle pour une résistance
struct Resistance: Identifiable, Codable {
    let id: UUID
    var brand: String
    var model: String
    var ohms: Double
    var quantity: Int
    var purchaseDate: Date?
    var lowStockThreshold: Int? // Seuil d'alerte stock bas
    
    init(id: UUID = UUID(), brand: String, model: String, ohms: Double, quantity: Int, purchaseDate: Date? = nil, lowStockThreshold: Int? = nil) {
        self.id = id
        self.brand = brand
        self.model = model
        self.ohms = ohms
        self.quantity = quantity
        self.purchaseDate = purchaseDate
        self.lowStockThreshold = lowStockThreshold
    }
}

// Modèle pour les cotons
struct Cotton: Identifiable, Codable {
    let id: UUID
    var boxCount: Int // Nombre de boîtes (chaque boîte contient 20 cotons)
    
    init(id: UUID = UUID(), boxCount: Int) {
        self.id = id
        self.boxCount = boxCount
    }
    
    // Calculer le nombre total de cotons
    var totalCotons: Int {
        boxCount * 20
    }
}

// Modèle pour une entrée de consommation de liquide
struct LiquidConsumption: Identifiable, Codable {
    let id: UUID
    var date: Date
    var liquidId: UUID
    var amount: Double // en ml
    var liquidName: String // pour référence rapide
    
    init(id: UUID = UUID(), date: Date = Date(), liquidId: UUID, amount: Double, liquidName: String) {
        self.id = id
        self.date = date
        self.liquidId = liquidId
        self.amount = amount
        self.liquidName = liquidName
    }
}

// Modèle pour un changement de résistance
struct ResistanceChange: Identifiable, Codable {
    let id: UUID
    var date: Date
    var resistanceId: UUID
    var resistanceModel: String // pour référence rapide
    var ohms: Double
    var mlConsumed: Double? // ml consommés depuis le dernier changement (optionnel pour rétrocompatibilité)
    
    init(id: UUID = UUID(), date: Date = Date(), resistanceId: UUID, resistanceModel: String, ohms: Double, mlConsumed: Double? = nil) {
        self.id = id
        self.date = date
        self.resistanceId = resistanceId
        self.resistanceModel = resistanceModel
        self.ohms = ohms
        self.mlConsumed = mlConsumed
    }
}

// Modèle pour les paramètres de l'application
struct AppSettings: Codable {
    var resistanceChangeInterval: Int // en jours
    var tankCapacity: Double // capacité du tank en ml
    var dailyConsumptionGoal: Double? // Objectif de consommation quotidienne en ml
    var weeklyConsumptionGoal: Double? // Objectif de consommation hebdomadaire en ml
    var lowStockAlertEnabled: Bool // Alertes de stock bas
    var lowStockThreshold: Int // Seuil par défaut pour stock bas
    var enableChallenges: Bool // Activer/désactiver les défis et badges
    
    init(resistanceChangeInterval: Int = 7, tankCapacity: Double = 2.0, dailyConsumptionGoal: Double? = nil, weeklyConsumptionGoal: Double? = nil, lowStockAlertEnabled: Bool = true, lowStockThreshold: Int = 3, enableChallenges: Bool = true) {
        self.resistanceChangeInterval = resistanceChangeInterval
        self.tankCapacity = tankCapacity
        self.dailyConsumptionGoal = dailyConsumptionGoal
        self.weeklyConsumptionGoal = weeklyConsumptionGoal
        self.lowStockAlertEnabled = lowStockAlertEnabled
        self.lowStockThreshold = lowStockThreshold
        self.enableChallenges = enableChallenges
    }
}

// Modèle pour les données complètes de l'application (pour export/import)
struct AppData: Codable {
    var liquids: [Liquid]
    var resistances: [Resistance]
    var cottons: [Cotton]
    var liquidConsumptions: [LiquidConsumption]
    var resistanceChanges: [ResistanceChange]
    var settings: AppSettings
    var tankState: TankState
    var badges: [Badge]
    var challenges: [Challenge]
    var exportDate: Date
    
    init(liquids: [Liquid] = [], resistances: [Resistance] = [], cottons: [Cotton] = [], liquidConsumptions: [LiquidConsumption] = [], resistanceChanges: [ResistanceChange] = [], settings: AppSettings = AppSettings(), tankState: TankState = TankState(), badges: [Badge] = [], challenges: [Challenge] = [], exportDate: Date = Date()) {
        self.liquids = liquids
        self.resistances = resistances
        self.cottons = cottons
        self.liquidConsumptions = liquidConsumptions
        self.resistanceChanges = resistanceChanges
        self.settings = settings
        self.tankState = tankState
        self.badges = badges
        self.challenges = challenges
        self.exportDate = exportDate
    }
}

// Modèle pour le tank actuel
struct TankState: Codable {
    var currentLiquidId: UUID?
    var currentLiquidName: String?
    var fillDate: Date?
    var isEmpty: Bool
    var currentAmount: Double // Quantité actuelle en ml
    
    init(currentLiquidId: UUID? = nil, currentLiquidName: String? = nil, fillDate: Date? = nil, isEmpty: Bool = true, currentAmount: Double = 0) {
        self.currentLiquidId = currentLiquidId
        self.currentLiquidName = currentLiquidName
        self.fillDate = fillDate
        self.isEmpty = isEmpty
        self.currentAmount = currentAmount
    }
}

// Helper pour gérer les couleurs des liquides
struct LiquidColorHelper {
    static let availableColors: [(name: String, color: Color)] = [
        ("blue", .blue),
        ("red", .red),
        ("green", .green),
        ("orange", .orange),
        ("purple", .purple),
        ("pink", .pink),
        ("yellow", .yellow),
        ("cyan", .cyan),
        ("mint", .mint),
        ("teal", .teal),
        ("indigo", .indigo)
    ]
    
    static func color(from name: String) -> Color {
        return availableColors.first(where: { $0.name == name })?.color ?? .blue
    }
}

// MARK: - Gamification

// Type de défi
enum ChallengeType: String, Codable {
    case reduceConsumption = "reduce_consumption" // Réduire la consommation
    case streak = "streak" // Série de jours consécutifs
    case goal = "goal" // Atteindre un objectif
    case consistency = "consistency" // Consistance
}

// Modèle pour un badge
struct Badge: Identifiable, Codable {
    let id: String
    let name: String
    let description: String
    let icon: String
    let colorName: String
    var unlockedDate: Date?
    var progress: Double // 0.0 à 1.0
    
    var isUnlocked: Bool {
        unlockedDate != nil
    }
    
    var color: Color {
        BadgeColorHelper.color(from: colorName)
    }
    
    init(id: String, name: String, description: String, icon: String, colorName: String, unlockedDate: Date? = nil, progress: Double = 0.0) {
        self.id = id
        self.name = name
        self.description = description
        self.icon = icon
        self.colorName = colorName
        self.unlockedDate = unlockedDate
        self.progress = progress
    }
}

// Modèle pour un défi
struct Challenge: Identifiable, Codable {
    let id: UUID
    var name: String
    var description: String
    var type: ChallengeType
    var target: Double // Cible à atteindre
    var currentProgress: Double // Progression actuelle
    var startDate: Date
    var endDate: Date?
    var isActive: Bool
    var isCompleted: Bool
    var completedDate: Date?
    
    var progressPercentage: Double {
        guard target > 0 else { return 0 }
        return min(currentProgress / target, 1.0)
    }
    
    var daysRemaining: Int? {
        guard let endDate = endDate else { return nil }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: Date(), to: endDate).day
        return max(0, days ?? 0)
    }
    
    init(id: UUID = UUID(), name: String, description: String, type: ChallengeType, target: Double, currentProgress: Double = 0.0, startDate: Date = Date(), endDate: Date? = nil, isActive: Bool = true, isCompleted: Bool = false, completedDate: Date? = nil) {
        self.id = id
        self.name = name
        self.description = description
        self.type = type
        self.target = target
        self.currentProgress = currentProgress
        self.startDate = startDate
        self.endDate = endDate
        self.isActive = isActive
        self.isCompleted = isCompleted
        self.completedDate = completedDate
    }
}

// Helper pour les couleurs des badges
struct BadgeColorHelper {
    static func color(from name: String) -> Color {
        switch name {
        case "gold": return .yellow
        case "silver": return .gray
        case "bronze": return .orange
        case "blue": return .blue
        case "green": return .green
        case "purple": return .purple
        case "red": return .red
        default: return .blue
        }
    }
}

// Modèle pour une suggestion de défi
struct ChallengeSuggestion: Identifiable {
    let id = UUID()
    let name: String
    let description: String
    let type: ChallengeType
    let target: Double
    let durationDays: Int
}

