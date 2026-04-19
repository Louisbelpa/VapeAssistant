import Foundation
import SwiftUI
import UIKit
import Combine

class DataManager: ObservableObject {
    static let shared = DataManager()
    
    @Published var liquids: [Liquid] = []
    @Published var resistances: [Resistance] = []
    @Published var cottons: [Cotton] = []
    @Published var liquidConsumptions: [LiquidConsumption] = []
    @Published var resistanceChanges: [ResistanceChange] = []
    @Published var settings: AppSettings = AppSettings()
    @Published var tankState: TankState = TankState()
    @Published var badges: [Badge] = []
    @Published var challenges: [Challenge] = []
    
    // Anciennes clés UserDefaults (pour migration)
    private let liquidsKey = "liquids"
    private let resistancesKey = "resistances"
    private let liquidConsumptionsKey = "liquidConsumptions"
    private let resistanceChangesKey = "resistanceChanges"
    private let settingsKey = "settings"
    private let tankStateKey = "tankState"
    
    // Cache des URLs pour éviter les recalculs
    private lazy var documentsPath: URL = {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }()
    
    // Fichier de sauvegarde dans Documents (mis en cache)
    private var dataFileURL: URL {
        documentsPath.appendingPathComponent("VapeAssistantData.json")
    }
    
    // Dossier pour les sauvegardes horodatées (mis en cache)
    private var backupsDirectoryURL: URL {
        documentsPath.appendingPathComponent("Backups", isDirectory: true)
    }
    
    // DateFormatter en singleton pour éviter les recréations
    private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    
    // Date de la dernière sauvegarde quotidienne
    private var lastDailyBackupDate: Date? {
        get {
            if let dateString = UserDefaults.standard.string(forKey: "lastDailyBackupDate"),
               let date = Self.iso8601Formatter.date(from: dateString) {
                return date
            }
            return nil
        }
        set {
            if let date = newValue {
                UserDefaults.standard.set(Self.iso8601Formatter.string(from: date), forKey: "lastDailyBackupDate")
            } else {
                UserDefaults.standard.removeObject(forKey: "lastDailyBackupDate")
            }
        }
    }
    
    // Timer pour sauvegarde automatique régulière (optimisé pour la batterie)
    private var autoSaveTimer: Timer?
    private let autoSaveInterval: TimeInterval = 300.0 // Sauvegarde toutes les 5 minutes (au lieu de 30s)
    
    // Dernière sauvegarde pour éviter les sauvegardes trop fréquentes
    private var lastSaveTime: Date = Date()
    private let minSaveInterval: TimeInterval = 10.0 // Minimum 10 secondes entre sauvegardes
    
    private init() {
        loadData()
        startAutoSave()
        setupAppLifecycleNotifications()
        
        // Vérifier si on doit faire une sauvegarde quotidienne au démarrage
        checkAndPerformDailyBackupIfNeeded()
    }
    
    // Vérifier et effectuer une sauvegarde quotidienne si nécessaire (en arrière-plan)
    private func checkAndPerformDailyBackupIfNeeded() {
        // Exécuter en arrière-plan pour ne pas bloquer le démarrage
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            
            // Si on n'a pas encore sauvegardé aujourd'hui, le faire maintenant
            if let lastBackup = self.lastDailyBackupDate {
                if !calendar.isDate(lastBackup, inSameDayAs: today) {
                    // Nouveau jour, sauvegarder
                    self.saveDailyBackup()
                }
            } else {
                // Première sauvegarde, créer une sauvegarde pour aujourd'hui
                self.saveDailyBackup()
            }
        }
    }
    
    deinit {
        stopAutoSave()
        NotificationCenter.default.removeObserver(self)
    }
    
    // Sauvegarde avec throttling pour éviter trop de sauvegardes
    func saveDataIfNeeded() {
        let now = Date()
        if now.timeIntervalSince(lastSaveTime) >= minSaveInterval {
            saveData()
            lastSaveTime = now
        }
    }
    
    // MARK: - Chargement et sauvegarde
    
    func loadData() {
        // Charger depuis Documents
        guard FileManager.default.fileExists(atPath: dataFileURL.path),
              let data = try? Data(contentsOf: dataFileURL) else {
            // Si pas de fichier, essayer UserDefaults
            loadFromUserDefaults()
            return
        }
        
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let appData = try? decoder.decode(AppData.self, from: data) else {
            // Si décodage échoue, essayer UserDefaults
            loadFromUserDefaults()
            return
        }
        
        // Mettre à jour sur le main thread (car @Published)
        liquids = appData.liquids
        resistances = appData.resistances
        cottons = appData.cottons
        liquidConsumptions = appData.liquidConsumptions
        resistanceChanges = appData.resistanceChanges
        settings = appData.settings
        tankState = appData.tankState
        badges = appData.badges.isEmpty ? initializeDefaultBadges() : appData.badges
        challenges = appData.challenges
        
        // Vérifier les badges et défis après le chargement uniquement si activés (en arrière-plan pour ne pas bloquer)
        if settings.enableChallenges {
            DispatchQueue.global(qos: .utility).async { [weak self] in
                guard let self = self else { return }
                // Exécuter les vérifications en arrière-plan
                self.checkAndUpdateBadges()
                self.checkAndUpdateChallenges()
            }
        }
    }
    
    private func loadFromUserDefaults() {
        // Si pas de fichier, essayer de migrer depuis UserDefaults (ancien système)
        var hasData = false
        
        if let data = UserDefaults.standard.data(forKey: liquidsKey),
           let decoded = try? JSONDecoder().decode([Liquid].self, from: data) {
            liquids = decoded
            hasData = true
        }
        
        if let data = UserDefaults.standard.data(forKey: resistancesKey),
           let decoded = try? JSONDecoder().decode([Resistance].self, from: data) {
            resistances = decoded
            hasData = true
        }
        
        if let data = UserDefaults.standard.data(forKey: liquidConsumptionsKey),
           let decoded = try? JSONDecoder().decode([LiquidConsumption].self, from: data) {
            liquidConsumptions = decoded
            hasData = true
        }
        
        if let data = UserDefaults.standard.data(forKey: resistanceChangesKey),
           let decoded = try? JSONDecoder().decode([ResistanceChange].self, from: data) {
            resistanceChanges = decoded
            hasData = true
        }
        
        if let data = UserDefaults.standard.data(forKey: settingsKey),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = decoded
            hasData = true
        }
        
        if let data = UserDefaults.standard.data(forKey: tankStateKey),
           let decoded = try? JSONDecoder().decode(TankState.self, from: data) {
            tankState = decoded
            hasData = true
        }
        
        // Si des données ont été trouvées dans UserDefaults, migrer vers le fichier
        if hasData {
            saveData() // Sauvegarder dans le nouveau système
        }
    }
    
    func saveData() {
        // Préparer les données sur le thread principal
        let appData = AppData(
            liquids: liquids,
            resistances: resistances,
            cottons: cottons,
            liquidConsumptions: liquidConsumptions,
            resistanceChanges: resistanceChanges,
            settings: settings,
            tankState: tankState,
            badges: badges,
            challenges: challenges,
            exportDate: Date()
        )
        
        // Encoder sur le thread principal (rapide)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(appData) else {
            saveToUserDefaultsFallback()
            return
        }
        
        // Écrire le fichier en background pour ne pas bloquer l'UI
        let saveURL = dataFileURL
        
        DispatchQueue.global(qos: .utility).async { [weak self] in
            do {
                // S'assurer que le dossier parent existe
                let fileManager = FileManager.default
                let parentDirectory = saveURL.deletingLastPathComponent()
                if !fileManager.fileExists(atPath: parentDirectory.path) {
                    try fileManager.createDirectory(at: parentDirectory, withIntermediateDirectories: true, attributes: nil)
                }
                
                try data.write(to: saveURL, options: .atomic)
                
                // Forcer la synchronisation du système de fichiers
                if let fileHandle = try? FileHandle(forWritingTo: saveURL) {
                    try? fileHandle.synchronize()
                    try? fileHandle.close()
                }
                
                // Mettre à jour la date de modification
                try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: saveURL.path)
            } catch {
                // En cas d'erreur, essayer de sauvegarder dans UserDefaults en fallback (sur main thread)
                DispatchQueue.main.async {
                    self?.saveToUserDefaultsFallback()
                }
            }
        }
    }
    
    // MARK: - Sauvegarde automatique
    
    private func startAutoSave() {
        // Arrêter le timer existant s'il y en a un
        stopAutoSave()
        
        // Démarrer un nouveau timer optimisé (seulement quand l'app est active)
        autoSaveTimer = Timer.scheduledTimer(withTimeInterval: autoSaveInterval, repeats: true) { [weak self] _ in
            // Sauvegarder seulement si l'app est active (économise la batterie)
            if UIApplication.shared.applicationState == .active {
                self?.saveDataIfNeeded()
            }
        }
        
        // Ajouter au run loop en mode default (pas .common pour économiser la batterie)
        if let timer = autoSaveTimer {
            RunLoop.current.add(timer, forMode: .default)
        }
    }
    
    private func stopAutoSave() {
        autoSaveTimer?.invalidate()
        autoSaveTimer = nil
    }
    
    private func setupAppLifecycleNotifications() {
        // Sauvegarder quand l'app passe en arrière-plan
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationWillResignActive),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
        
        // Sauvegarder quand l'app va être terminée
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationWillTerminate),
            name: UIApplication.willTerminateNotification,
            object: nil
        )
        
        // Sauvegarder quand l'app revient au premier plan
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
        
        // Sauvegarder quotidiennement à minuit
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(calendarDayChanged),
            name: .NSCalendarDayChanged,
            object: nil
        )
    }
    
    @objc private func applicationWillResignActive() {
        // Sauvegarder de manière synchrone quand l'app passe en arrière-plan
        // pour garantir que les données sont écrites avant la suspension
        saveDataSync()
    }
    
    @objc private func applicationWillTerminate() {
        // Sauvegarder immédiatement avant la fermeture
        stopAutoSave()
        saveDataSync()
    }
    
    @objc private func calendarDayChanged() {
        // Sauvegarder dans un fichier horodaté à minuit
        saveDailyBackup()
    }
    
    // Sauvegarde quotidienne dans un fichier horodaté
    private func saveDailyBackup() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        
        // Vérifier si on a déjà sauvegardé aujourd'hui
        if let lastBackup = lastDailyBackupDate,
           calendar.isDate(lastBackup, inSameDayAs: today) {
            return // Déjà sauvegardé aujourd'hui
        }
        
        // Préparer les données
        let appData = AppData(
            liquids: liquids,
            resistances: resistances,
            cottons: cottons,
            liquidConsumptions: liquidConsumptions,
            resistanceChanges: resistanceChanges,
            settings: settings,
            tankState: tankState,
            badges: badges,
            challenges: challenges,
            exportDate: Date()
        )
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(appData) else {
            return
        }
        
        // Créer le dossier Backups s'il n'existe pas
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: backupsDirectoryURL, withIntermediateDirectories: true, attributes: nil)
        } catch {
            print("Erreur lors de la création du dossier Backups: \(error)")
            return
        }
        
        // Créer le nom de fichier avec la date (format: VapeAssistantData_2024-01-15.json)
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let dateString = dateFormatter.string(from: today)
        let backupFileName = "VapeAssistantData_\(dateString).json"
        let backupURL = backupsDirectoryURL.appendingPathComponent(backupFileName)
        
        // Sauvegarder en arrière-plan
        DispatchQueue.global(qos: .utility).async { [weak self] in
            do {
                // S'assurer que le dossier parent existe
                let fileManager = FileManager.default
                let parentDirectory = backupURL.deletingLastPathComponent()
                if !fileManager.fileExists(atPath: parentDirectory.path) {
                    try fileManager.createDirectory(at: parentDirectory, withIntermediateDirectories: true, attributes: nil)
                }
                
                try data.write(to: backupURL, options: .atomic)
                
                // Mettre à jour la date de dernière sauvegarde
                DispatchQueue.main.async {
                    self?.lastDailyBackupDate = today
                }
                
                // Nettoyer les anciennes sauvegardes (garder les 30 derniers jours)
                self?.cleanOldBackups(keepDays: 30)
            } catch {
                print("Erreur lors de la sauvegarde quotidienne: \(error)")
            }
        }
    }
    
    // Nettoyer les anciennes sauvegardes, garder seulement les N derniers jours
    private func cleanOldBackups(keepDays: Int) {
        let fileManager = FileManager.default
        guard let files = try? fileManager.contentsOfDirectory(at: backupsDirectoryURL, includingPropertiesForKeys: [.creationDateKey], options: []) else {
            return
        }
        
        // Filtrer seulement les fichiers de sauvegarde
        let backupFiles = files.filter { $0.lastPathComponent.hasPrefix("VapeAssistantData_") && $0.lastPathComponent.hasSuffix(".json") }
        
        // Trier par date de création (plus récent en premier)
        let sortedFiles = backupFiles.sorted { file1, file2 in
            guard let date1 = try? file1.resourceValues(forKeys: [.creationDateKey]).creationDate,
                  let date2 = try? file2.resourceValues(forKeys: [.creationDateKey]).creationDate else {
                return false
            }
            return date1 > date2
        }
        
        // Supprimer les fichiers au-delà de keepDays
        if sortedFiles.count > keepDays {
            let filesToDelete = sortedFiles.suffix(from: keepDays)
            for file in filesToDelete {
                try? fileManager.removeItem(at: file)
            }
        }
    }
    
    // Sauvegarde synchrone pour les cas critiques (background/terminate)
    private func saveDataSync() {
        let appData = AppData(
            liquids: liquids,
            resistances: resistances,
            cottons: cottons,
            liquidConsumptions: liquidConsumptions,
            resistanceChanges: resistanceChanges,
            settings: settings,
            tankState: tankState,
            badges: badges,
            challenges: challenges,
            exportDate: Date()
        )
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(appData) else {
            saveToUserDefaultsFallback()
            return
        }
        
        let saveURL = dataFileURL
        
        // Écrire de manière synchrone pour garantir l'écriture avant suspension
        do {
            // S'assurer que le dossier parent existe
            let fileManager = FileManager.default
            let parentDirectory = saveURL.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: parentDirectory.path) {
                try fileManager.createDirectory(at: parentDirectory, withIntermediateDirectories: true, attributes: nil)
            }
            
            try data.write(to: saveURL, options: .atomic)
            synchronizeDocumentsFile()
        } catch {
            saveToUserDefaultsFallback()
        }
    }
    
    // Forcer la synchronisation du fichier
    private func synchronizeDocumentsFile() {
        let saveURL = dataFileURL
        if FileManager.default.fileExists(atPath: saveURL.path) {
            // Ouvrir le fichier en mode append pour synchroniser
            if let fileHandle = try? FileHandle(forWritingTo: saveURL) {
                try? fileHandle.synchronize()
                try? fileHandle.close()
            }
        }
    }
    
    @objc private func applicationDidBecomeActive() {
        // Ne pas recharger les données à chaque activation (elles sont déjà en mémoire)
        // Seulement redémarrer la sauvegarde automatique
        startAutoSave()
        
        // Sauvegarder seulement si nécessaire (pas à chaque activation)
        saveDataIfNeeded()
    }
    
    // Fallback vers UserDefaults en cas d'erreur avec le fichier
    private func saveToUserDefaultsFallback() {
        if let encoded = try? JSONEncoder().encode(liquids) {
            UserDefaults.standard.set(encoded, forKey: liquidsKey)
        }
        
        if let encoded = try? JSONEncoder().encode(resistances) {
            UserDefaults.standard.set(encoded, forKey: resistancesKey)
        }
        
        if let encoded = try? JSONEncoder().encode(liquidConsumptions) {
            UserDefaults.standard.set(encoded, forKey: liquidConsumptionsKey)
        }
        
        if let encoded = try? JSONEncoder().encode(resistanceChanges) {
            UserDefaults.standard.set(encoded, forKey: resistanceChangesKey)
        }
        
        if let encoded = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(encoded, forKey: settingsKey)
        }
        
        if let encoded = try? JSONEncoder().encode(tankState) {
            UserDefaults.standard.set(encoded, forKey: tankStateKey)
        }
    }
    
    // MARK: - Gestion des liquides
    
    func addLiquid(_ liquid: Liquid) {
        liquids.append(liquid)
        saveDataIfNeeded()
        checkAndNotifyLowStock()
    }
    
    func updateLiquid(_ liquid: Liquid) {
        if let index = liquids.firstIndex(where: { $0.id == liquid.id }) {
            liquids[index] = liquid
            saveDataIfNeeded()
        }
    }
    
    func deleteLiquid(_ liquid: Liquid) {
        liquids.removeAll { $0.id == liquid.id }
        saveDataIfNeeded()
    }
    
    // MARK: - Gestion des résistances
    
    func addResistance(_ resistance: Resistance) {
        resistances.append(resistance)
        saveDataIfNeeded()
        checkAndNotifyLowStock()
    }
    
    func updateResistance(_ resistance: Resistance) {
        if let index = resistances.firstIndex(where: { $0.id == resistance.id }) {
            resistances[index] = resistance
            saveDataIfNeeded()
        }
    }
    
    func deleteResistance(_ resistance: Resistance) {
        resistances.removeAll { $0.id == resistance.id }
        saveDataIfNeeded()
    }
    
    // MARK: - Gestion des cotons
    
    func addCotton(_ cotton: Cotton) {
        cottons.append(cotton)
        saveDataIfNeeded()
    }
    
    func updateCotton(_ cotton: Cotton) {
        if let index = cottons.firstIndex(where: { $0.id == cotton.id }) {
            cottons[index] = cotton
            saveDataIfNeeded()
        }
    }
    
    func deleteCotton(_ cotton: Cotton) {
        cottons.removeAll { $0.id == cotton.id }
        saveDataIfNeeded()
    }
    
    func totalCotons() -> Int {
        cottons.reduce(0) { $0 + $1.totalCotons }
    }
    
    func totalCottonBoxes() -> Int {
        cottons.reduce(0) { $0 + $1.boxCount }
    }
    
    func useResistance(_ resistance: Resistance) {
        if let index = resistances.firstIndex(where: { $0.id == resistance.id }) {
            // Décrémenter le stock seulement s'il y en a
            if resistances[index].quantity > 0 {
                resistances[index].quantity -= 1
            }
            
            // Calculer la consommation depuis le dernier changement (ou depuis le début si c'est le premier)
            let lastChangeDate = lastResistanceChange()?.date
            let consumptionSinceLastChange: Double
            if let lastDate = lastChangeDate {
                consumptionSinceLastChange = totalConsumptionBetween(start: lastDate, end: Date())
            } else {
                // Si c'est le premier changement, calculer depuis le début des données
                if let firstConsumption = liquidConsumptions.first {
                    consumptionSinceLastChange = totalConsumptionBetween(start: firstConsumption.date, end: Date())
                } else {
                    consumptionSinceLastChange = 0
                }
            }
            
            // Enregistrer le changement dans tous les cas
                let change = ResistanceChange(
                    resistanceId: resistance.id,
                    resistanceModel: "\(resistance.brand) \(resistance.model)",
                    ohms: resistance.ohms,
                    mlConsumed: consumptionSinceLastChange
                )
                resistanceChanges.append(change)
            saveDataIfNeeded()
                
                checkAndNotifyLowStock()
            }
    }
    
    // Enregistrer un changement de résistance même sans résistance en stock
    func recordResistanceChange() {
        // Utiliser la première résistance disponible, ou créer une résistance par défaut
        if let firstResistance = resistances.first {
            useResistance(firstResistance)
        } else {
            // Créer une résistance par défaut si aucune n'existe
            let defaultResistance = Resistance(
                brand: "Résistance",
                model: "Générique",
                ohms: 0.0,
                quantity: 0
            )
            resistances.append(defaultResistance)
            useResistance(defaultResistance)
        }
    }
    
    func checkAndNotifyLowStock() {
        // Fonction conservée pour compatibilité, mais notifications supprimées
    }
    
    // MARK: - Gestion de la consommation
    
    func addLiquidConsumption(_ consumption: LiquidConsumption) {
        liquidConsumptions.append(consumption)
        saveDataIfNeeded()
        
    }
    
    func deleteLiquidConsumption(_ consumption: LiquidConsumption) {
        liquidConsumptions.removeAll { $0.id == consumption.id }
        saveDataIfNeeded()
    }
    
    // Ajouter une consommation manuelle avec une date personnalisée
    func addManualConsumption(date: Date, numberOfTanks: Int, liquidName: String? = nil) {
        let amount = Double(numberOfTanks) * settings.tankCapacity
        let consumption = LiquidConsumption(
            date: date,
            liquidId: UUID(), // ID générique pour les consommations manuelles
            amount: amount,
            liquidName: liquidName ?? "Liquide"
        )
        liquidConsumptions.append(consumption)
        saveDataIfNeeded()
        
        // Notifier les vues pour qu'elles se rafraîchissent
        NotificationCenter.default.post(name: NSNotification.Name("QuickActionPerformed"), object: nil)
        
        // Vérifier les badges et défis uniquement si activés
        if settings.enableChallenges {
            DispatchQueue.main.async { [weak self] in
                self?.checkAndUpdateBadges()
                self?.checkAndUpdateChallenges()
            }
        }
    }
    
    // Calcul de la consommation totale sur une période
    func totalConsumption(days: Int = 30) -> Double {
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        return liquidConsumptions
            .filter { $0.date >= cutoffDate }
            .reduce(0) { $0 + $1.amount }
    }
    
    // Consommation moyenne par jour
    // Pour les prédictions, on calcule la moyenne sur les jours calendaires de la période
    // Cela donne une estimation réaliste de la consommation moyenne par jour calendaire
    func averageDailyConsumption(days: Int = 30) -> Double {
        let total = totalConsumption(days: days)
        guard total > 0, days > 0 else { return 0 }
        
        // Pour les prédictions, on divise par le nombre de jours calendaires de la période
        // Cela prend en compte les jours sans consommation, ce qui est important pour estimer
        // combien de jours le stock durera (car tous les jours calendaires comptent)
        return total / Double(days)
    }
    
    // Dernière résistance utilisée (optimisé : max au lieu de trier)
    func lastResistanceChange() -> ResistanceChange? {
        resistanceChanges.max(by: { $0.date < $1.date })
    }
    
    // Nombre de jours depuis le dernier changement de résistance
    func daysSinceLastResistanceChange() -> Int? {
        guard let lastChange = lastResistanceChange() else { return nil }
        return Calendar.current.dateComponents([.day], from: lastChange.date, to: Date()).day
    }
    
    // Mettre à jour la date d'un changement de résistance
    func updateResistanceChangeDate(resistanceChangeId: UUID, newDate: Date) {
        if let index = resistanceChanges.firstIndex(where: { $0.id == resistanceChangeId }) {
            resistanceChanges[index].date = newDate
            saveDataIfNeeded()
        }
    }
    
    // MARK: - Gestion du tank
    
    func emptyTank(amount: Double? = nil) {
        let amountToRecord = amount ?? tankState.currentAmount
        if amountToRecord > 0 {
            // Enregistrer la consommation avec la date de vidage (date actuelle)
            let consumption = LiquidConsumption(
                date: Date(),
                liquidId: tankState.currentLiquidId ?? UUID(),
                amount: amountToRecord,
                liquidName: tankState.currentLiquidName ?? "Liquide"
            )
            liquidConsumptions.append(consumption)
            
        }
        
        if let amount = amount {
            // Vidage partiel
            tankState.currentAmount = max(0, tankState.currentAmount - amount)
            if tankState.currentAmount <= 0 {
                tankState.isEmpty = true
                tankState.currentLiquidId = nil
                tankState.currentLiquidName = nil
                tankState.fillDate = nil
                tankState.currentAmount = 0
            }
        } else {
            // Vidage complet
            tankState.isEmpty = true
            tankState.currentLiquidId = nil
            tankState.currentLiquidName = nil
            tankState.fillDate = nil
            tankState.currentAmount = 0
        }
        saveData()
        // Notifier les vues pour qu'elles se rafraîchissent immédiatement
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.objectWillChange.send()
            NotificationCenter.default.post(name: NSNotification.Name("TankStateChanged"), object: nil)
            // Vérifier les badges et défis uniquement si activés
            if self.settings.enableChallenges {
                self.checkAndUpdateBadges()
                self.checkAndUpdateChallenges()
            }
        }
    }
    
    func fillTank(with liquid: Liquid, amount: Double? = nil) {
        // Si le tank contient déjà du liquide, enregistrer sa consommation avant de remplir avec le nouveau
        if !tankState.isEmpty && tankState.currentAmount > 0 && tankState.currentLiquidId != liquid.id {
            let consumption = LiquidConsumption(
                date: Date(),
                liquidId: tankState.currentLiquidId ?? UUID(),
                amount: tankState.currentAmount,
                liquidName: tankState.currentLiquidName ?? "Liquide"
            )
            liquidConsumptions.append(consumption)
            
        }
        
        let fillAmount = amount ?? settings.tankCapacity
        tankState.isEmpty = false
        tankState.currentLiquidId = liquid.id
        tankState.currentLiquidName = "\(liquid.brand) - \(liquid.name)"
        tankState.fillDate = Date()
        tankState.currentAmount = fillAmount
        saveData()
        // Notifier les vues pour qu'elles se rafraîchissent immédiatement
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.objectWillChange.send()
            NotificationCenter.default.post(name: NSNotification.Name("TankStateChanged"), object: nil)
            // Vérifier les badges et défis uniquement si activés
            if self.settings.enableChallenges {
                self.checkAndUpdateBadges()
                self.checkAndUpdateChallenges()
            }
        }
    }
    
    func fillTankDirectly(amount: Double? = nil) {
        // Si le tank contient déjà du liquide, enregistrer sa consommation avant de remplir
        if !tankState.isEmpty && tankState.currentAmount > 0 {
            let consumption = LiquidConsumption(
                date: Date(),
                liquidId: tankState.currentLiquidId ?? UUID(),
                amount: tankState.currentAmount,
                liquidName: tankState.currentLiquidName ?? "Liquide"
            )
            liquidConsumptions.append(consumption)
            
        }
        
        let fillAmount = amount ?? settings.tankCapacity
        tankState.isEmpty = false
        tankState.currentLiquidId = nil
        tankState.fillDate = Date()
        tankState.currentAmount = fillAmount
        saveData()
        // Notifier les vues pour qu'elles se rafraîchissent immédiatement
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.objectWillChange.send()
            NotificationCenter.default.post(name: NSNotification.Name("TankStateChanged"), object: nil)
            // Vérifier les badges et défis uniquement si activés
            if self.settings.enableChallenges {
                self.checkAndUpdateBadges()
                self.checkAndUpdateChallenges()
            }
        }
    }
    
    // Ajouter une quantité au tank (pour le remplissage partiel)
    func addToTank(amount: Double) {
        // Ne jamais enregistrer de consommation lors du remplissage
        // La consommation n'est enregistrée que lors du vidage du tank (via emptyTank)
        let newAmount = min(tankState.currentAmount + amount, settings.tankCapacity)
        tankState.currentAmount = newAmount
        tankState.isEmpty = false
        if tankState.fillDate == nil {
            tankState.fillDate = Date()
        }
        saveData()
    }
    
    // MARK: - Utilitaires
    
    // Obtenir toutes les marques de liquides uniques
    func uniqueBrands() -> [String] {
        Array(Set(liquids.map { $0.brand })).sorted()
    }
    
    // Obtenir tous les taux de nicotine uniques (depuis les liquides + valeurs par défaut)
    func uniqueNicotineStrengths() -> [Double] {
        // Récupérer uniquement les taux uniques depuis les liquides existants
        let liquidStrengths = Set(liquids.compactMap { $0.nicotineStrength })
        
        // Trier et retourner uniquement les dosages présents dans le stock
        return Array(liquidStrengths).sorted()
    }
    
    // Retourne les types de nicotine présents dans le stock
    func availableNicotineTypes() -> (hasClassic: Bool, hasSalt: Bool) {
        let hasClassic = liquids.contains { !$0.isNicotineSalt }
        let hasSalt = liquids.contains { $0.isNicotineSalt }
        return (hasClassic, hasSalt)
    }
    
    // Statistiques supplémentaires
    func totalLiquidsInStock() -> Int {
        liquids.count
    }
    
    func totalResistancesInStock() -> Int {
        resistances.reduce(0) { $0 + $1.quantity }
    }
    
    // Total de fioles (volume contient le nombre de fioles)
    func totalVialsInStock() -> Int {
        liquids.reduce(0) { $0 + Int($1.volume) }
    }
    
    // Total de ml (utilise le volume réel si disponible, sinon 10ml par fiole par défaut)
    func totalMlInStock() -> Double {
        liquids.reduce(0) { $0 + $1.totalVolumeMl }
    }
    
    // MARK: - Gamification
    
    // Initialiser les badges par défaut
    func initializeDefaultBadges() -> [Badge] {
        return [
            Badge(id: "first_consumption", name: "Premier pas", description: "Enregistrez votre première consommation", icon: "drop.fill", colorName: "blue"),
            Badge(id: "goal_7_days", name: "Série de 7 jours", description: "Atteignez votre objectif 7 jours consécutifs", icon: "calendar", colorName: "green"),
            Badge(id: "goal_30_days", name: "Série de 30 jours", description: "Atteignez votre objectif 30 jours consécutifs", icon: "calendar.badge.clock", colorName: "gold"),
            Badge(id: "reduce_10_percent", name: "Réduction 10%", description: "Réduisez votre consommation de 10%", icon: "arrow.down.circle.fill", colorName: "green"),
            Badge(id: "reduce_25_percent", name: "Réduction 25%", description: "Réduisez votre consommation de 25%", icon: "arrow.down.circle.fill", colorName: "silver"),
            Badge(id: "reduce_50_percent", name: "Réduction 50%", description: "Réduisez votre consommation de 50%", icon: "arrow.down.circle.fill", colorName: "gold"),
            Badge(id: "perfect_week", name: "Semaine parfaite", description: "Atteignez votre objectif tous les jours pendant une semaine", icon: "star.fill", colorName: "gold"),
            Badge(id: "perfect_month", name: "Mois parfait", description: "Atteignez votre objectif tous les jours pendant un mois", icon: "star.circle.fill", colorName: "gold"),
            Badge(id: "consistency_7", name: "Régularité", description: "7 jours de suivi consécutifs", icon: "chart.line.uptrend.xyaxis", colorName: "blue"),
            Badge(id: "consistency_30", name: "Maître de la régularité", description: "30 jours de suivi consécutifs", icon: "chart.line.uptrend.xyaxis", colorName: "purple"),
            Badge(id: "first_challenge", name: "Défieur", description: "Complétez votre premier défi", icon: "target", colorName: "blue"),
            Badge(id: "challenge_master", name: "Maître des défis", description: "Complétez 10 défis", icon: "trophy.fill", colorName: "gold")
        ]
    }
    
    // Vérifier et mettre à jour les badges
    func checkAndUpdateBadges() {
        var updated = false
        
        // Badge: Première consommation
        if let firstBadge = badges.first(where: { $0.id == "first_consumption" }),
           !firstBadge.isUnlocked,
           !liquidConsumptions.isEmpty {
            unlockBadge(id: "first_consumption")
            updated = true
        }
        
        // Badge: Série de 7 jours
        if let badge = badges.first(where: { $0.id == "goal_7_days" }),
           !badge.isUnlocked,
           let goal = settings.dailyConsumptionGoal,
           goal > 0 {
            let streak = calculateGoalStreak()
            if streak >= 7 {
                unlockBadge(id: "goal_7_days")
                updated = true
            } else {
                updateBadgeProgress(id: "goal_7_days", progress: Double(streak) / 7.0)
            }
        }
        
        // Badge: Série de 30 jours
        if let badge = badges.first(where: { $0.id == "goal_30_days" }),
           !badge.isUnlocked,
           let goal = settings.dailyConsumptionGoal,
           goal > 0 {
            let streak = calculateGoalStreak()
            if streak >= 30 {
                unlockBadge(id: "goal_30_days")
                updated = true
            } else {
                updateBadgeProgress(id: "goal_30_days", progress: Double(streak) / 30.0)
            }
        }
        
        // Badge: Réduction de consommation
        checkReductionBadges()
        
        // Badge: Semaine parfaite
        if let badge = badges.first(where: { $0.id == "perfect_week" }),
           !badge.isUnlocked {
            if hasPerfectWeek() {
                unlockBadge(id: "perfect_week")
                updated = true
            }
        }
        
        // Badge: Mois parfait
        if let badge = badges.first(where: { $0.id == "perfect_month" }),
           !badge.isUnlocked {
            if hasPerfectMonth() {
                unlockBadge(id: "perfect_month")
                updated = true
            }
        }
        
        // Badge: Régularité
        let trackingStreak = calculateTrackingStreak()
        if let badge = badges.first(where: { $0.id == "consistency_7" }),
           !badge.isUnlocked {
            if trackingStreak >= 7 {
                unlockBadge(id: "consistency_7")
                updated = true
            } else {
                updateBadgeProgress(id: "consistency_7", progress: Double(trackingStreak) / 7.0)
            }
        }
        
        if let badge = badges.first(where: { $0.id == "consistency_30" }),
           !badge.isUnlocked {
            if trackingStreak >= 30 {
                unlockBadge(id: "consistency_30")
                updated = true
            } else {
                updateBadgeProgress(id: "consistency_30", progress: Double(trackingStreak) / 30.0)
            }
        }
        
        // Badge: Premier défi
        if let badge = badges.first(where: { $0.id == "first_challenge" }),
           !badge.isUnlocked,
           challenges.contains(where: { $0.isCompleted }) {
            unlockBadge(id: "first_challenge")
            updated = true
        }
        
        // Badge: Maître des défis
        let completedChallenges = challenges.filter { $0.isCompleted }.count
        if let badge = badges.first(where: { $0.id == "challenge_master" }),
           !badge.isUnlocked {
            if completedChallenges >= 10 {
                unlockBadge(id: "challenge_master")
                updated = true
            } else {
                updateBadgeProgress(id: "challenge_master", progress: Double(completedChallenges) / 10.0)
            }
        }
        
        if updated {
            saveDataIfNeeded()
        }
    }
    
    private func unlockBadge(id: String) {
        if let index = badges.firstIndex(where: { $0.id == id }) {
            badges[index].unlockedDate = Date()
            badges[index].progress = 1.0
        }
    }
    
    private func updateBadgeProgress(id: String, progress: Double) {
        if let index = badges.firstIndex(where: { $0.id == id }) {
            badges[index].progress = min(progress, 1.0)
        }
    }
    
    private func checkReductionBadges() {
        let last30Days = totalConsumption(days: 30)
        let previous30Days = totalConsumption(days: 60) - last30Days
        
        guard previous30Days > 0 else { return }
        
        let reduction = (previous30Days - last30Days) / previous30Days
        
        if reduction >= 0.5 {
            if let badge = badges.first(where: { $0.id == "reduce_50_percent" }),
               !badge.isUnlocked {
                unlockBadge(id: "reduce_50_percent")
            }
        } else if reduction >= 0.25 {
            if let badge = badges.first(where: { $0.id == "reduce_25_percent" }),
               !badge.isUnlocked {
                unlockBadge(id: "reduce_25_percent")
            }
        } else if reduction >= 0.1 {
            if let badge = badges.first(where: { $0.id == "reduce_10_percent" }),
               !badge.isUnlocked {
                unlockBadge(id: "reduce_10_percent")
            }
        }
    }
    
    private func calculateGoalStreak() -> Int {
        guard let goal = settings.dailyConsumptionGoal, goal > 0 else { return 0 }
        let calendar = Calendar.current
        var streak = 0
        var currentDate = Date()
        
        while true {
            let consumption = consumptionForDate(currentDate)
            if consumption <= goal {
                streak += 1
                guard let previousDay = calendar.date(byAdding: .day, value: -1, to: currentDate) else { break }
                currentDate = previousDay
            } else {
                break
            }
        }
        
        return streak
    }
    
    private func hasPerfectWeek() -> Bool {
        guard let goal = settings.dailyConsumptionGoal, goal > 0 else { return false }
        let calendar = Calendar.current
        
        for i in 0..<7 {
            guard let date = calendar.date(byAdding: .day, value: -i, to: Date()) else { return false }
            let consumption = consumptionForDate(date)
            if consumption > goal {
                return false
            }
        }
        return true
    }
    
    private func hasPerfectMonth() -> Bool {
        guard let goal = settings.dailyConsumptionGoal, goal > 0 else { return false }
        let calendar = Calendar.current
        
        for i in 0..<30 {
            guard let date = calendar.date(byAdding: .day, value: -i, to: Date()) else { return false }
            let consumption = consumptionForDate(date)
            if consumption > goal {
                return false
            }
        }
        return true
    }
    
    private func calculateTrackingStreak() -> Int {
        let calendar = Calendar.current
        var streak = 0
        var currentDate = Date()
        
        while true {
            let consumption = consumptionForDate(currentDate)
            if consumption > 0 {
                streak += 1
                guard let previousDay = calendar.date(byAdding: .day, value: -1, to: currentDate) else { break }
                currentDate = previousDay
            } else {
                break
            }
        }
        
        return streak
    }
    
    // Vérifier et mettre à jour les défis
    func checkAndUpdateChallenges() {
        // Protection : ne pas exécuter si les défis sont désactivés
        guard settings.enableChallenges else { return }
        
        let calendar = Calendar.current
        var updated = false
        
        // Protection : limiter le nombre de défis à traiter pour éviter les freezes
        let maxChallengesToProcess = min(challenges.count, 100)
        
        for index in 0..<maxChallengesToProcess {
            guard index < challenges.count else { break }
            guard challenges[index].isActive && !challenges[index].isCompleted else { continue }
            
            var challenge = challenges[index]
            var progressChanged = false
            
            switch challenge.type {
            case .reduceConsumption:
                // Protection : vérifier que la date de début est valide
                guard challenge.startDate <= Date() else {
                    challenges[index].isActive = false
                    updated = true
                    continue
                }
                
                // Comparer la consommation moyenne depuis le début du défi avec la période équivalente avant
                let daysSinceStart = max(1, min(365, calendar.dateComponents([.day], from: challenge.startDate, to: Date()).day ?? 1)) // Limiter à 365 jours max
                
                // Consommation depuis le début du défi
                let currentConsumption = totalConsumptionBetween(start: challenge.startDate, end: Date())
                let currentAverage = currentConsumption / Double(daysSinceStart)
                
                // Consommation moyenne de la période équivalente AVANT le début du défi
                guard let periodStart = calendar.date(byAdding: .day, value: -daysSinceStart, to: challenge.startDate) else {
                    break
                }
                let referenceConsumption = totalConsumptionBetween(start: periodStart, end: challenge.startDate)
                let referenceAverage = referenceConsumption / Double(daysSinceStart)
                
                if referenceAverage > 0 {
                    // Calculer le pourcentage de réduction
                    let reduction = ((referenceAverage - currentAverage) / referenceAverage) * 100
                    challenge.currentProgress = max(0, reduction) // Ne pas aller en négatif
                    progressChanged = true
                }
                
            case .streak:
                let streak = calculateGoalStreak()
                challenge.currentProgress = Double(streak)
                progressChanged = true
                
            case .goal:
                // Calculer la consommation totale depuis le début du défi
                let total = totalConsumptionBetween(start: challenge.startDate, end: Date())
                challenge.currentProgress = total
                progressChanged = true
                
            case .consistency:
                let trackingStreak = calculateTrackingStreak()
                challenge.currentProgress = Double(trackingStreak)
                progressChanged = true
            }
            
            // Vérifier si le défi est complété
            // Pour les défis de réduction, currentProgress est déjà en pourcentage
            let isTargetReached = challenge.currentProgress >= challenge.target
            
            if isTargetReached && !challenge.isCompleted {
                challenge.isCompleted = true
                challenge.completedDate = Date()
                challenge.isActive = false
                updated = true
                
                // Débloquer le badge "Premier défi" si c'est le premier (en arrière-plan pour éviter le freeze)
                if challenges.filter({ $0.isCompleted }).count == 1 {
                    DispatchQueue.global(qos: .utility).async { [weak self] in
                        self?.checkAndUpdateBadges()
                    }
                }
            }
            
            // Vérifier si le défi est expiré
            if let endDate = challenge.endDate, Date() > endDate && !challenge.isCompleted {
                challenge.isActive = false
                updated = true
            }
            
            if progressChanged || challenge.isCompleted {
                challenges[index] = challenge
                updated = true
            }
        }
        
        if updated {
            saveDataIfNeeded()
        }
    }
    
    private func totalConsumptionBetween(start: Date, end: Date) -> Double {
        return liquidConsumptions
            .filter { $0.date >= start && $0.date <= end }
            .reduce(0) { $0 + $1.amount }
    }
    
    // Ajouter un défi
    func addChallenge(_ challenge: Challenge) {
        challenges.append(challenge)
        saveDataIfNeeded()
        checkAndUpdateChallenges()
    }
    
    // Supprimer un défi
    func deleteChallenge(_ challenge: Challenge) {
        challenges.removeAll { $0.id == challenge.id }
        saveDataIfNeeded()
    }
    
    // Créer un défi depuis une suggestion
    func createChallenge(from suggestion: ChallengeSuggestion) {
        let endDate: Date?
        // Pour streak et consistency, pas de date de fin
        if suggestion.type == .streak || suggestion.type == .consistency {
            endDate = nil
        } else {
            endDate = Calendar.current.date(byAdding: .day, value: suggestion.durationDays, to: Date())
        }
        
        let challenge = Challenge(
            name: suggestion.name,
            description: suggestion.description,
            type: suggestion.type,
            target: suggestion.target,
            startDate: Date(),
            endDate: endDate
        )
        addChallenge(challenge)
    }
    
    // Obtenir les défis suggérés
    func getSuggestedChallenges() -> [ChallengeSuggestion] {
        var suggestions: [ChallengeSuggestion] = []
        
        let avgConsumption = averageDailyConsumption(days: 30)
        
        // Défi: Réduire de 10%
        if avgConsumption > 0 {
            suggestions.append(ChallengeSuggestion(
                name: "Réduire de 10%",
                description: "Réduire votre consommation moyenne de 10% sur 7 jours",
                type: .reduceConsumption,
                target: 10.0,
                durationDays: 7
            ))
        }
        
        // Défi: Réduire de 20%
        if avgConsumption > 0 {
            suggestions.append(ChallengeSuggestion(
                name: "Réduire de 20%",
                description: "Réduire votre consommation moyenne de 20% sur 14 jours",
                type: .reduceConsumption,
                target: 20.0,
                durationDays: 14
            ))
        }
        
        // Défi: Série de 7 jours
        if let goal = settings.dailyConsumptionGoal, goal > 0 {
            suggestions.append(ChallengeSuggestion(
                name: "7 jours consécutifs",
                description: "Atteignez votre objectif quotidien 7 jours de suite",
                type: .streak,
                target: 7.0,
                durationDays: 7
            ))
        }
        
        // Défi: Consistance
        suggestions.append(ChallengeSuggestion(
            name: "Suivi régulier",
            description: "Enregistrez votre consommation 7 jours consécutifs",
            type: .consistency,
            target: 7.0,
            durationDays: 7
        ))
        
        return suggestions
    }
    
    func mostUsedLiquid() -> (name: String, count: Int)? {
        let grouped = Dictionary(grouping: liquidConsumptions) { $0.liquidName }
        if let mostUsed = grouped.max(by: { $0.value.count < $1.value.count }) {
            return (mostUsed.key, mostUsed.value.count)
        }
        return nil
    }
}

