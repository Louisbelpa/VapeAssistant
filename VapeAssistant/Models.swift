import Foundation
import SwiftUI

// Modèle pour un liquide
struct Liquid: Identifiable, Codable {
    let id: UUID
    var name: String
    var brand: String
    var volume: Double // Nombre de fioles (pour compatibilité avec l'existant)
    var volumePerBottle: Double? // Volume en ml par fiole (ex: 10ml, 50ml)
    var openBottleMl: Double? // Ce qu'il reste dans la fiole entamée, ou nil si toutes sont pleines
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
        case id, name, brand, volume, volumePerBottle, openBottleMl, nicotineStrength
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
        openBottleMl = try container.decodeIfPresent(Double.self, forKey: .openBottleMl)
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
        try container.encodeIfPresent(openBottleMl, forKey: .openBottleMl)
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
        guard volume >= 1 else { return 0 }
        return (volume - 1) * bottleCapacity + currentBottleMl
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
        guard let colorName = colorName else { return LiquidColorHelper.color(from: "blue") }
        return LiquidColorHelper.color(from: colorName)
    }
}

// Une seule façon de décrire un liquide, partout dans l'app
extension Liquid {
    /// Nom complet, tel qu'il est noté dans l'historique.
    var fullName: String { brand.isEmpty ? name : "\(brand) - \(name)" }
    
    /// « 3 mg », « 20 mg, sel », ou nil si le dosage n'est pas connu.
    var strengthText: String? {
        guard let nicotineStrength else { return isNicotineSalt ? "Sel" : nil }
        return "\(nicotineStrength.formattedNumber()) mg" + (isNicotineSalt ? ", sel" : "")
    }
    
    /// Marque et dosage.
    var detail: String {
        [brand, strengthText ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }
    
    var stockText: String {
        switch Int(volume) {
        case ..<1: return "Épuisé"
        case 1: return openBottleMl == nil ? "Dernière fiole" : "Reste \(currentBottleMl.formattedVolume())"
        case let count: return "\(count) fioles" + (openBottleMl == nil ? "" : ", \(totalVolumeMl.formattedVolume())")
        }
    }
}

// Le stock en ml : une fiole entamée, les autres pleines
extension Liquid {
    /// Contenance d'une fiole, 10 ml si elle n'est pas précisée.
    var bottleCapacity: Double {
        guard let volumePerBottle, volumePerBottle > 0 else { return 10 }
        return volumePerBottle
    }
    
    /// Ce qu'il reste dans la fiole en cours.
    var currentBottleMl: Double {
        volume < 1 ? 0 : min(openBottleMl ?? bottleCapacity, bottleCapacity)
    }
    
    /// Répartit un total en ml entre fioles pleines et fiole entamée.
    mutating func setTotalVolume(_ total: Double) {
        // Au dixième, sans quoi les arrondis laisseraient des fioles à 0 ml
        let rounded = (total * 10).rounded() / 10
        guard rounded > 0 else {
            volume = 0
            openBottleMl = nil
            return
        }
        let count = max(1, (rounded / bottleCapacity - 0.001).rounded(.up))
        let open = ((rounded - (count - 1) * bottleCapacity) * 10).rounded() / 10
        volume = count
        openBottleMl = open < bottleCapacity ? open : nil
    }
    
    /// Verse du liquide hors du stock.
    /// - Returns: la quantité retirée, moindre que demandé si le stock ne suffit pas.
    mutating func pour(_ amount: Double) -> Double {
        let taken = min(max(0, amount), totalVolumeMl)
        if taken > 0 { setTotalVolume(totalVolumeMl - taken) }
        return taken
    }
    
    /// Une fiole entamée ne peut ni manquer de fiole, ni dépasser sa contenance.
    mutating func tidyStock() {
        if volume < 1 || currentBottleMl >= bottleCapacity { openBottleMl = nil }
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
    var nicotineStrength: Double? // en mg/ml, noté à l'enregistrement
    
    init(id: UUID = UUID(), date: Date = Date(), liquidId: UUID, amount: Double, liquidName: String, nicotineStrength: Double? = nil) {
        self.nicotineStrength = nicotineStrength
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
    var hasCompletedOnboarding: Bool // Onboarding déjà affiché
    var reductionPlan: ReductionPlan? = nil // Objectif quotidien qui baisse par paliers

    enum CodingKeys: String, CodingKey {
        case resistanceChangeInterval, tankCapacity, dailyConsumptionGoal, weeklyConsumptionGoal
        case lowStockAlertEnabled, lowStockThreshold, hasCompletedOnboarding, reductionPlan
    }

    init(resistanceChangeInterval: Int = 7, tankCapacity: Double = 2.0, dailyConsumptionGoal: Double? = nil, weeklyConsumptionGoal: Double? = nil, lowStockAlertEnabled: Bool = true, lowStockThreshold: Int = 3, hasCompletedOnboarding: Bool = false) {
        self.resistanceChangeInterval = resistanceChangeInterval
        self.tankCapacity = tankCapacity
        self.dailyConsumptionGoal = dailyConsumptionGoal
        self.weeklyConsumptionGoal = weeklyConsumptionGoal
        self.lowStockAlertEnabled = lowStockAlertEnabled
        self.lowStockThreshold = lowStockThreshold
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        resistanceChangeInterval = try container.decodeIfPresent(Int.self, forKey: .resistanceChangeInterval) ?? 7
        tankCapacity = try container.decodeIfPresent(Double.self, forKey: .tankCapacity) ?? 2.0
        dailyConsumptionGoal = try container.decodeIfPresent(Double.self, forKey: .dailyConsumptionGoal)
        weeklyConsumptionGoal = try container.decodeIfPresent(Double.self, forKey: .weeklyConsumptionGoal)
        lowStockAlertEnabled = try container.decodeIfPresent(Bool.self, forKey: .lowStockAlertEnabled) ?? true
        lowStockThreshold = try container.decodeIfPresent(Int.self, forKey: .lowStockThreshold) ?? 3
        hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        reductionPlan = try container.decodeIfPresent(ReductionPlan.self, forKey: .reductionPlan)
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
    var exportDate: Date
    
    init(liquids: [Liquid] = [], resistances: [Resistance] = [], cottons: [Cotton] = [], liquidConsumptions: [LiquidConsumption] = [], resistanceChanges: [ResistanceChange] = [], settings: AppSettings = AppSettings(), tankState: TankState = TankState(), exportDate: Date = Date()) {
        self.liquids = liquids
        self.resistances = resistances
        self.cottons = cottons
        self.liquidConsumptions = liquidConsumptions
        self.resistanceChanges = resistanceChanges
        self.settings = settings
        self.tankState = tankState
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
    var drawnFromStock: Double? // Part du tank prise dans le stock, rendue si le liquide était mal noté
    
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
    /// `deep` porte du texte blanc (niveau du tank), `bright` reste lisible sur fond sombre.
    private static let tones: [(name: String, deep: UInt32, bright: UInt32)] = [
        ("blue", 0x1F66B5, 0x6BA8EE),
        ("red", 0xC2334D, 0xF07A8C),
        ("green", 0x2E7D43, 0x6CC384),
        ("orange", 0xA6550E, 0xEFA35A),
        ("purple", 0x7D45B5, 0xBE93EA),
        ("pink", 0xB83A7E, 0xF08CBD),
        ("yellow", 0x8A6A00, 0xE0BE4A),
        ("cyan", 0x0B7490, 0x5CC4DE),
        ("mint", 0x0E7C6B, 0x54CDB5),
        ("teal", 0x0F6F78, 0x5CBCC6),
        ("indigo", 0x4B4FB8, 0x9A9EF0)
    ]
    
    static let availableColors: [(name: String, color: Color)] = tones.map {
        ($0.name, Theme.dynamic($0.deep, $0.bright))
    }
    
    static func frenchName(_ name: String) -> String {
        ["blue": "bleu", "red": "rouge", "green": "vert", "orange": "orange", "purple": "violet", "pink": "rose",
         "yellow": "jaune", "cyan": "cyan", "mint": "menthe", "teal": "sarcelle", "indigo": "indigo"][name] ?? name
    }
    
    static func color(from name: String) -> Color {
        availableColors.first(where: { $0.name == name })?.color ?? availableColors[0].color
    }
    
    /// Couleur du liquide dans le tank : identique en clair et en sombre.
    static func tankColor(from name: String?) -> Color {
        Color(hex: tones.first(where: { $0.name == name })?.deep ?? tones[0].deep)
    }
}
