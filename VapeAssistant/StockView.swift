import SwiftUI

enum StockType: String, CaseIterable {
    case liquide = "Liquides"
    case resistance = "Résistances"
    case coton = "Cotons"
}

enum LiquidSortOption: String, CaseIterable {
    case none = "Aucun"
    case brandAZ = "Marque A-Z"
    case volumeAsc = "Quantités ↑"
    case volumeDesc = "Quantités ↓"
}

struct StockView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showingAddLiquid = false
    @State private var showingAddResistance = false
    @State private var showingAddCotton = false
    @State private var selectedTab: StockType = .liquide
    // Filtres pour les liquides
    @State private var selectedBrand: String? = nil
    @State private var selectedNicotineStrength: Double? = nil
    @State private var selectedNicotineSalt: Bool? = nil // nil = tous, true = sel uniquement, false = non-sel uniquement
    @State private var sortOption: LiquidSortOption = .none
    @State private var showingFilters = false
    
    // Liquides filtrés
    var filteredLiquids: [Liquid] {
        var liquids = dataManager.liquids
        
        // Filtre par marque
        if let brand = selectedBrand {
            liquids = liquids.filter { $0.brand == brand }
            }
        
        // Filtre par dosage
        if let strength = selectedNicotineStrength {
            liquids = liquids.filter { 
                if let liquidStrength = $0.nicotineStrength {
                    return abs(liquidStrength - strength) < 0.01 // Tolérance pour les comparaisons de Double
                }
                return false
                    }
                }
        
        // Filtre par sel de nicotine
        if let isSalt = selectedNicotineSalt {
            liquids = liquids.filter { $0.isNicotineSalt == isSalt }
        }
        
        // Trier : favoris en premier, puis appliquer le tri sélectionné
        liquids = liquids.sorted { liquid1, liquid2 in
            // D'abord par favoris (favoris en premier)
            if liquid1.isFavorite != liquid2.isFavorite {
                return liquid1.isFavorite
            }
            
            // Ensuite par le tri sélectionné
            switch sortOption {
            case .none:
                return false // Garder l'ordre d'origine si pas de tri
            case .brandAZ:
                let brandCompare = liquid1.brand.localizedCaseInsensitiveCompare(liquid2.brand)
                if brandCompare != .orderedSame {
                    return brandCompare == .orderedAscending
                }
                // Si les marques sont identiques, trier par nom
                return liquid1.name.localizedCaseInsensitiveCompare(liquid2.name) == .orderedAscending
            case .volumeAsc:
                // Trier par nombre de fioles (volume) et non par volume total
                let bottles1 = liquid1.volume
                let bottles2 = liquid2.volume
                if bottles1 != bottles2 {
                    return bottles1 < bottles2
                }
                // Si le nombre de fioles est identique, trier par marque
                return liquid1.brand.localizedCaseInsensitiveCompare(liquid2.brand) == .orderedAscending
            case .volumeDesc:
                // Trier par nombre de fioles (volume) et non par volume total
                let bottles1 = liquid1.volume
                let bottles2 = liquid2.volume
                if bottles1 != bottles2 {
                    return bottles1 > bottles2
                }
                // Si le nombre de fioles est identique, trier par marque
                return liquid1.brand.localizedCaseInsensitiveCompare(liquid2.brand) == .orderedAscending
            }
        }
        
        return liquids
    }
    
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                
                // --- 1. RÉSUMÉ DU STOCK (Header) ---
                HStack(spacing: 12) {
                    StockSummaryCard(
                        title: "Liquides",
                        count: "\(dataManager.totalVialsInStock())",
                        subtitle: {
                            dataManager.totalMlInStock().formattedVolume()
                        }(),
                        icon: "drop.fill",
                        color: .blue
                    )
                    StockSummaryCard(
                        title: "Résistances",
                        count: "\(dataManager.totalResistancesInStock())",
                        icon: "bolt.fill",
                        color: .orange
                    )
                    StockSummaryCard(
                        title: "Cotons",
                        count: "\(dataManager.totalCotons())",
                        icon: "square.grid.2x2.fill",
                        color: .gray
                    )
                }
                .padding(.horizontal)
                .padding(.bottom, 20)
                .padding(.top, 10)
                
                // --- 2. FILTRES (Segmented Control) ---
                Picker("Filtre", selection: $selectedTab) {
                    ForEach(StockType.allCases, id: \.self) { type in
                        Text(type.rawValue).tag(type)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
                .padding(.horizontal)
                .padding(.bottom, 10)
                
                // --- 3. LISTE DES ITEMS ---
        Group {
                    switch selectedTab {
                    case .liquide:
            if filteredLiquids.isEmpty {
                ContentUnavailableView {
                    Label("Aucun liquide", systemImage: "drop.fill")
                } description: {
                    Text("Ajoutez votre premier liquide pour commencer")
                } actions: {
                    Button("Ajouter un liquide") {
                                    showingAddLiquid = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    ForEach(filteredLiquids) { liquid in
                        NavigationLink {
                            LiquidDetailView(liquid: liquid)
                                .environmentObject(dataManager)
                        } label: {
                            StockItemRow(
                                title: "Liquide",
                                name: liquid.brand,
                                subInfo: {
                                    var info = liquid.name
                                    if let nicotine = liquid.nicotineStrength {
                                        let format = nicotine.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f" : "%.1f"
                                        info += " • \(String(format: format, nicotine))mg"
                                    }
                                    if liquid.isNicotineSalt {
                                        info += " • Sel"
                                    }
                                    return info
                                }(),
                                quantity: Int(liquid.volume),
                                type: .liquide,
                                color: liquid.iconColor,
                                totalMl: liquid.totalVolumeMl,
                                isFavorite: liquid.isFavorite
                            )
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Button {
                                var updatedLiquid = liquid
                                updatedLiquid.isFavorite.toggle()
                                dataManager.updateLiquid(updatedLiquid)
                            } label: {
                                Label(liquid.isFavorite ? "Retirer des favoris" : "Ajouter aux favoris", 
                                      systemImage: liquid.isFavorite ? "star.slash.fill" : "star.fill")
                            }
                            .tint(Color(red: 1.0, green: 0.85, blue: 0.3)) // Jaune plus doux
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                dataManager.deleteLiquid(liquid)
                            } label: {
                                Label("Supprimer", systemImage: "trash.fill")
                            }
                            .tint(.red)
                        }
                    }
                }
                            .listStyle(InsetGroupedListStyle())
                            .environment(\.locale, Locale(identifier: "fr_FR"))
                        }
                        
                    case .resistance:
                        if dataManager.resistances.isEmpty {
                            ContentUnavailableView {
                                Label("Aucune résistance", systemImage: "bolt.fill")
                            } description: {
                                Text("Ajoutez votre première résistance pour commencer")
                            } actions: {
                                Button("Ajouter une résistance") {
                                    showingAddResistance = true
                                }
                                .buttonStyle(.borderedProminent)
            }
                        } else {
                            List {
                                ForEach(dataManager.resistances) { resistance in
                                    NavigationLink {
                                        ResistanceDetailView(resistance: resistance)
                                            .environmentObject(dataManager)
                                    } label: {
                                        StockItemRow(
                                            title: "Résistance",
                                            name: "\(resistance.brand) \(resistance.model)",
                                            subInfo: "\(String(format: "%.1f", resistance.ohms))Ω",
                                            quantity: resistance.quantity,
                                            type: .resistance,
                                            color: .orange
                                        )
    }
}
                                .onDelete { indexSet in
                                    for index in indexSet {
                                        dataManager.deleteResistance(dataManager.resistances[index])
                                    }
                                }
                            }
                            .listStyle(InsetGroupedListStyle())
                            .environment(\.locale, Locale(identifier: "fr_FR"))
                        }
                        
                    case .coton:
                        if dataManager.cottons.isEmpty {
                ContentUnavailableView {
                                Label("Aucun coton", systemImage: "square.grid.2x2.fill")
                } description: {
                                Text("Ajoutez vos premières boîtes de cotons pour commencer")
                } actions: {
                                Button("Ajouter des cotons") {
                                    showingAddCotton = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                List {
                                ForEach(dataManager.cottons) { cotton in
                        NavigationLink {
                                        CottonDetailView(cotton: cotton)
                                .environmentObject(dataManager)
                        } label: {
                                        StockItemRow(
                                            title: "Coton",
                                            name: "Cotons",
                                            subInfo: "\(cotton.totalCotons) cotons • 20/boîte",
                                            quantity: cotton.boxCount,
                                            type: .coton,
                                            color: .gray
                                        )
                        }
                    }
                    .onDelete { indexSet in
                        for index in indexSet {
                                        dataManager.deleteCotton(dataManager.cottons[index])
                        }
                    }
                }
                            .listStyle(InsetGroupedListStyle())
                            .environment(\.locale, Locale(identifier: "fr_FR"))
            }
        }
    }
}
            .background(Color.customGroupedBackground)
            .navigationTitle("Stocks")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        // Bouton filtre (uniquement pour les liquides)
                        if selectedTab == .liquide {
                            Button {
                                showingFilters = true
                            } label: {
                                ZStack {
                                    Image(systemName: "line.3.horizontal.decrease.circle.fill")
                                        .font(.title3)
                                    if selectedBrand != nil || selectedNicotineStrength != nil || selectedNicotineSalt != nil {
                                        Circle()
                                            .fill(Color.red)
                                            .frame(width: 8, height: 8)
                                            .offset(x: 8, y: -8)
                                    }
                                }
                            }
                        }
                        
                        // Bouton ajouter
                        Button {
                            switch selectedTab {
                            case .liquide:
                                showingAddLiquid = true
                            case .resistance:
                                showingAddResistance = true
                            case .coton:
                                showingAddCotton = true
                            }
                        } label: {
                            Image(systemName: "plus.circle.fill")
                .font(.title3)
                        }
                    }
                }
            }
            .sheet(isPresented: Binding(
                get: { showingAddLiquid || showingAddResistance || showingAddCotton },
                set: { newValue in
                    if !newValue {
                        showingAddLiquid = false
                        showingAddResistance = false
                        showingAddCotton = false
                    }
                }
            )) {
                if showingAddLiquid {
                    AddLiquidView()
                        .environmentObject(dataManager)
                } else if showingAddResistance {
                    AddResistanceView()
                        .environmentObject(dataManager)
                } else if showingAddCotton {
                    AddCottonView()
                        .environmentObject(dataManager)
                }
            }
            .sheet(isPresented: $showingFilters) {
                FiltersView(
                    selectedBrand: $selectedBrand,
                    selectedNicotineStrength: $selectedNicotineStrength,
                    selectedNicotineSalt: $selectedNicotineSalt,
                    sortOption: $sortOption,
                    availableBrands: dataManager.uniqueBrands(),
                    availableStrengths: dataManager.uniqueNicotineStrengths(),
                    availableNicotineTypes: dataManager.availableNicotineTypes()
                )
            }
        }
    }
}

// Composant Carte Résumé
struct StockSummaryCard: View {
    let title: String
    let count: String
    let subtitle: String?
    let icon: String
    let color: Color
    
    init(title: String, count: String, subtitle: String? = nil, icon: String, color: Color) {
        self.title = title
        self.count = count
        self.subtitle = subtitle
        self.icon = icon
        self.color = color
    }
    
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundColor(color)
                    .font(.caption)
            Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(count)
                        .fontWeight(.bold)
                    if let subtitle = subtitle {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    } else {
                        // Espace réservé pour maintenir la même hauteur
                        Text(" ")
                            .font(.caption2)
                            .opacity(0)
                    }
                }
            }
            Text(title)
                .font(.caption2)
                .foregroundColor(.gray)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 40) // Hauteur fixe pour toutes les cartes
        .padding(12)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
    }
}

// Composant Row pour les items
struct StockItemRow: View {
    let title: String
    let name: String
    let subInfo: String
    let quantity: Int
    let type: StockType
    let color: Color
    let totalMl: Double? // Nombre total de ml (uniquement pour les liquides)
    let isFavorite: Bool // Indique si c'est un favori (uniquement pour les liquides)
    
    init(title: String, name: String, subInfo: String, quantity: Int, type: StockType, color: Color, totalMl: Double? = nil, isFavorite: Bool = false) {
        self.title = title
        self.name = name
        self.subInfo = subInfo
        self.quantity = quantity
        self.type = type
        self.color = color
        self.totalMl = totalMl
        self.isFavorite = isFavorite
    }
    
    func getIcon(for type: StockType) -> String {
        switch type {
        case .liquide: return "drop.fill"
        case .resistance: return "bolt.fill"
        case .coton: return "square.fill"
        }
    }
    
    var body: some View {
        HStack(spacing: 15) {
            // Icône / Avatar coloré - CORRECTION : ROND PARFAIT GARANTI
            // On force la taille du cercle ici pour qu'il ne s'écrase jamais
            ZStack {
                Circle()
                    .fill(color.opacity(0.15))
                    .frame(width: 45, height: 45)
                
                Image(systemName: getIcon(for: type))
                    .foregroundColor(color)
                    .font(.system(size: 20))
                    .frame(width: 45, height: 45)
                    .contentShape(Rectangle())
                    .clipped()
            }
            .frame(width: 45, height: 45)
            .clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 6) {
                // Afficher le titre uniquement pour les résistances et cotons
                if type != .liquide {
                    Text(title)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.primary.opacity(0.6))
                        .textCase(.uppercase)
                        .tracking(1)
                }
                HStack(spacing: 4) {
                    Text(name)
                        .font(.headline)
                    if type == .liquide && isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Color(red: 1.0, green: 0.85, blue: 0.3)) // Jaune plus doux
                    }
                }
                Text(subInfo)
                    .font(.caption)
                    .foregroundColor(.gray)
                
                // Affichage du nombre de ml (uniquement pour les liquides)
                if type == .liquide, let totalMl = totalMl {
                    Text(totalMl.formattedVolume())
                        .font(.caption2)
                    .foregroundColor(.secondary)
            }
            }
            
            Spacer()
            
            // Quantité restante
            Text(type == .liquide ? "\(quantity) fiole\(quantity > 1 ? "s" : "")" : "x\(quantity)")
                .font(.subheadline)
                .fontWeight(.bold)
                    .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Vues de détail (conservées telles quelles)

struct LiquidDetailView: View {
    let liquid: Liquid
    @EnvironmentObject var dataManager: DataManager
    @State private var brand: String
    @State private var flavor: String
    @State private var bottlesText: String
    @State private var volumePerBottleText: String
    @State private var nicotineStrengthText: String
    @State private var selectedColorName: String?
    @State private var isNicotineSalt: Bool
    @State private var isEditing = false
    @FocusState private var focusedField: Field?
    
    enum Field {
        case brand, flavor, bottles, volumePerBottle, nicotineStrength
    }
    
    var availableBrands: [String] {
        dataManager.uniqueBrands().filter { $0.localizedCaseInsensitiveContains(brand) && $0 != brand }
    }
    
    init(liquid: Liquid) {
        self.liquid = liquid
        _brand = State(initialValue: liquid.brand)
        _flavor = State(initialValue: liquid.name) // name contient la saveur
        _bottlesText = State(initialValue: String(format: "%.0f", liquid.volume)) // volume contient le nombre de fioles
        _volumePerBottleText = State(initialValue: liquid.volumePerBottle.map { String(format: "%.0f", $0) } ?? "10")
        _nicotineStrengthText = State(initialValue: liquid.nicotineStrength.map { String(format: liquid.nicotineStrength!.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f" : "%.1f", $0) } ?? "")
        _selectedColorName = State(initialValue: liquid.colorName ?? "blue")
        _isNicotineSalt = State(initialValue: liquid.isNicotineSalt)
    }
    
    var body: some View {
        Form {
            Section {
                if isEditing {
                    // Marque avec auto-complétion
                    VStack(alignment: .leading, spacing: 8) {
                    TextField("Marque", text: $brand)
                            .focused($focusedField, equals: .brand)
                        
                        if !availableBrands.isEmpty && !brand.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(availableBrands, id: \.self) { suggestedBrand in
                                        Button {
                                            brand = suggestedBrand
                                        } label: {
                                            Text(suggestedBrand)
                                                .font(.system(size: 13))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                                .background(Color.blue.opacity(0.1))
                                                .foregroundColor(.blue)
                                                .cornerRadius(8)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    // Saveur
                    TextField("Saveur", text: $flavor)
                        .focused($focusedField, equals: .flavor)
                    
                    // Nombre de fioles
                    TextField("Nombre de fioles", text: $bottlesText)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .bottles)
                    
                    // Boutons rapides
                    HStack(spacing: 8) {
                        Button("1") {
                            bottlesText = "1"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("2") {
                            bottlesText = "2"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("3") {
                            bottlesText = "3"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("5") {
                            bottlesText = "5"
                        }
                        .buttonStyle(.bordered)
                    }
                    
                    // Volume par fiole
                    TextField("Volume par fiole (ml)", text: $volumePerBottleText)
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .volumePerBottle)
                    
                    // Boutons rapides pour le volume par fiole
                    HStack(spacing: 8) {
                        Button("10") {
                            volumePerBottleText = "10"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("50") {
                            volumePerBottleText = "50"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("100") {
                            volumePerBottleText = "100"
                        }
                        .buttonStyle(.bordered)
                    }
                    
                    // Dosage en nicotine
                    TextField("Dosage en nicotine (mg/ml)", text: $nicotineStrengthText)
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .nicotineStrength)
                    
                    // Boutons rapides pour le dosage
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(dataManager.uniqueNicotineStrengths(), id: \.self) { strength in
                                Button {
                                    let format = strength.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f" : "%.1f"
                                    nicotineStrengthText = String(format: format, strength)
                                } label: {
                                    Text(String(format: strength.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f" : "%.1f", strength))
                                }
                                .buttonStyle(.bordered)
                    }
                        }
                    }
                    
                    // Sélecteur de couleur
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Couleur de l'icône")
                            .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(LiquidColorHelper.availableColors, id: \.name) { colorOption in
                                    let isSelected = selectedColorName == colorOption.name
                                    Button {
                                        selectedColorName = colorOption.name
                                    } label: {
                                        ZStack {
                                            // Cercle de fond pour le stroke (plus grand)
                                            if isSelected {
                                                Circle()
                                                    .stroke(Color.primary, lineWidth: 3)
                                                    .frame(width: 46, height: 46)
                                            }
                                            
                                            // Cercle de couleur
                                            Circle()
                                                .fill(colorOption.color)
                                                .frame(width: 40, height: 40)
                                            
                                            // Checkmark
                                            if isSelected {
                                                Image(systemName: "checkmark")
                                                    .foregroundColor(.white)
                                                    .font(.system(size: 16, weight: .bold))
                        }
                    }
                                        .frame(width: 52, height: 52)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                    .padding(.vertical, 8)
                    
                    // Sel de nicotine
                    Toggle("Sel de nicotine", isOn: $isNicotineSalt)
            } else {
                    LabeledContent("Marque", value: brand)
                    LabeledContent("Saveur", value: flavor)
                            HStack {
                        Text("Nombre de fioles")
                            .font(.system(size: 16))
                        Spacer()
                        HStack(spacing: 12) {
                            HStack(spacing: 4) {
                                Text("\(bottlesText)")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(Int(bottlesText).map { $0 > 0 ? .green : .red } ?? .primary)
                                Text("fiole\(Int(bottlesText).map { $0 > 1 ? "s" : "" } ?? "")")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                }
                            Stepper("", value: Binding(
                                get: { Int(bottlesText) ?? 0 },
                                set: { newValue in
                                    bottlesText = "\(newValue)"
                                    // Mettre à jour immédiatement le liquide
                                    var updatedLiquid = liquid
                                    updatedLiquid.volume = Double(newValue)
                                    dataManager.updateLiquid(updatedLiquid)
                        }
                            ), in: 0...999)
                        }
                    }
                    
                    if let volumePerBottle = liquid.volumePerBottle {
                        LabeledContent("Volume par fiole", value: String(format: "%.0f ml", volumePerBottle))
                    }
                    
                    if let nicotineStrength = liquid.nicotineStrength {
                        LabeledContent("Dosage en nicotine", value: String(format: nicotineStrength.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f mg/ml" : "%.1f mg/ml", nicotineStrength))
                    }
                    
                    LabeledContent("Type", value: liquid.isNicotineSalt ? "Sel de nicotine" : "Classique")
                    
                    // Affichage de la couleur
                    HStack {
                        Text("Couleur de l'icône")
                            .font(.system(size: 16))
                        Spacer()
                        Circle()
                            .fill(liquid.iconColor)
                            .frame(width: 30, height: 30)
                    }
                }
                } header: {
                Text("Informations")
            }
        }
        .navigationTitle(brand)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if isEditing {
                    Button("Enregistrer") {
                        var updatedLiquid = liquid
                        updatedLiquid.brand = brand
                        updatedLiquid.name = flavor // Saveur dans name
                        updatedLiquid.volume = Double(bottlesText) ?? liquid.volume // Nombre de fioles dans volume
                        updatedLiquid.volumePerBottle = volumePerBottleText.isEmpty ? nil : volumePerBottleText.toDouble()
                        updatedLiquid.nicotineStrength = nicotineStrengthText.isEmpty ? nil : nicotineStrengthText.toDouble()
                        updatedLiquid.colorName = selectedColorName
                        updatedLiquid.isNicotineSalt = isNicotineSalt
                        dataManager.updateLiquid(updatedLiquid)
                        isEditing = false
                    }
                    .disabled(brand.isEmpty || flavor.isEmpty || Int(bottlesText) == nil || (Int(bottlesText) ?? 0) < 0)
                } else {
                    Button("Modifier") {
                        isEditing = true
                    }
                }
            }
        }
        .onChange(of: isEditing) { _, newValue in
            if newValue {
                focusedField = .brand
            }
        }
        .onAppear {
            // Synchroniser avec le liquide actuel dans le dataManager
            if let currentLiquid = dataManager.liquids.first(where: { $0.id == liquid.id }) {
                bottlesText = String(format: "%.0f", currentLiquid.volume)
            }
        }
    }
}

struct ResistanceDetailView: View {
    let resistance: Resistance
    @EnvironmentObject var dataManager: DataManager
    @State private var quantity: Int
    
    init(resistance: Resistance) {
        self.resistance = resistance
        _quantity = State(initialValue: resistance.quantity)
    }
    
    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Quantité en stock")
                        .font(.system(size: 16))
                    Spacer()
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Text("\(quantity)")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(quantity > 0 ? .green : .red)
                            Text("unité\(quantity > 1 ? "s" : "")")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                        Stepper("", value: $quantity, in: 0...1000)
                            .onChange(of: quantity) { _, newValue in
                                var updatedResistance = resistance
                                updatedResistance.quantity = newValue
                                dataManager.updateResistance(updatedResistance)
                            }
                    }
                }
            } header: {
                Text("Stock")
            }
        }
        .navigationTitle("Résistances")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let updated = dataManager.resistances.first(where: { $0.id == resistance.id }) {
                quantity = updated.quantity
            }
        }
    }
}

struct AddLiquidView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    
    @State private var brand = ""
    @State private var flavor = ""
    @State private var bottlesText = ""
    @State private var volumePerBottleText = ""
    @State private var nicotineStrengthText = ""
    @State private var selectedColorName = "blue"
    @State private var isNicotineSalt = false
    @FocusState private var focusedField: Field?
    
    enum Field {
        case brand, flavor, bottles, volumePerBottle, nicotineStrength
    }
    
    var availableBrands: [String] {
        dataManager.uniqueBrands().filter { $0.localizedCaseInsensitiveContains(brand) && $0 != brand }
    }
    
    var isValid: Bool {
        !brand.isEmpty && !flavor.isEmpty && Int(bottlesText) != nil && (Int(bottlesText) ?? 0) > 0
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    // Marque avec auto-complétion
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Marque", text: $brand)
                            .focused($focusedField, equals: .brand)
                        
                        if !availableBrands.isEmpty && !brand.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(availableBrands, id: \.self) { suggestedBrand in
                                        Button {
                                            brand = suggestedBrand
                                            focusedField = .flavor
                                        } label: {
                                            Text(suggestedBrand)
                                                .font(.caption)
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                                .background(Color.blue.opacity(0.1))
                                                .foregroundColor(.blue)
                                                .cornerRadius(8)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    // Saveur/Type
                    TextField("Saveur", text: $flavor)
                        .focused($focusedField, equals: .flavor)
                    
                    // Nombre de fioles
                    TextField("Nombre de fioles", text: $bottlesText)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .bottles)
                    
                    // Boutons rapides pour le nombre de fioles
                    HStack(spacing: 8) {
                        Button("1") {
                            bottlesText = "1"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("2") {
                            bottlesText = "2"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("3") {
                            bottlesText = "3"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("5") {
                            bottlesText = "5"
                        }
                        .buttonStyle(.bordered)
                    }
                    
                    // Volume par fiole
                    TextField("Volume par fiole (ml)", text: $volumePerBottleText)
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .volumePerBottle)
                    
                    // Boutons rapides pour le volume par fiole
                    HStack(spacing: 8) {
                        Button("10") {
                            volumePerBottleText = "10"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("50") {
                            volumePerBottleText = "50"
                        }
                        .buttonStyle(.bordered)
                        
                        Button("100") {
                            volumePerBottleText = "100"
                        }
                        .buttonStyle(.bordered)
                    }
                    
                    // Dosage en nicotine
                    TextField("Dosage en nicotine (mg/ml)", text: $nicotineStrengthText)
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .nicotineStrength)
                    
                    // Boutons rapides pour le dosage
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(dataManager.uniqueNicotineStrengths(), id: \.self) { strength in
                                Button {
                                    let format = strength.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f" : "%.1f"
                                    nicotineStrengthText = String(format: format, strength)
                                } label: {
                                    Text(String(format: strength.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f" : "%.1f", strength))
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    
                    // Sel de nicotine
                    Toggle("Sel de nicotine", isOn: $isNicotineSalt)
                    
                    // Sélecteur de couleur
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Couleur de l'icône")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(LiquidColorHelper.availableColors, id: \.name) { colorOption in
                                    let isSelected = selectedColorName == colorOption.name
                                    Button {
                                        selectedColorName = colorOption.name
                                    } label: {
                                        ZStack {
                                            // Cercle de fond pour le stroke (plus grand)
                                            if isSelected {
                                                Circle()
                                                    .stroke(Color.primary, lineWidth: 3)
                                                    .frame(width: 46, height: 46)
                                            }
                                            
                                            // Cercle de couleur
                                            Circle()
                                                .fill(colorOption.color)
                                                .frame(width: 40, height: 40)
                                            
                                            // Checkmark
                                            if isSelected {
                                                Image(systemName: "checkmark")
                                                    .foregroundColor(.white)
                                                    .font(.system(size: 16, weight: .bold))
                                            }
                                        }
                                        .frame(width: 52, height: 52)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                    .padding(.vertical, 8)
                } header: {
                    Text("Informations")
                } footer: {
                    Text("Sélectionnez une marque existante ou saisissez une nouvelle. Le volume par fiole est optionnel.")
                }
            }
            .navigationTitle("Nouveau liquide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        let bottles = Int(bottlesText) ?? 1
                        let volumePerBottle = volumePerBottleText.isEmpty ? nil : volumePerBottleText.toDouble()
                        let nicotineStrength = nicotineStrengthText.isEmpty ? nil : nicotineStrengthText.toDouble()
                        
                        // Utiliser volume pour stocker le nombre de fioles
                        let liquid = Liquid(
                            name: flavor, // Saveur dans name
                            brand: brand,
                            volume: Double(bottles), // Nombre de fioles dans volume
                            volumePerBottle: volumePerBottle,
                            nicotineStrength: nicotineStrength,
                            colorName: selectedColorName,
                            isNicotineSalt: isNicotineSalt
                        )
                        dataManager.addLiquid(liquid)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
            .onAppear {
                focusedField = .brand
            }
        }
    }
}

struct AddResistanceView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    
    @State private var quantityText = "1"
    @FocusState private var isFocused: Bool
    
    var isValid: Bool {
        Int(quantityText) != nil && (Int(quantityText) ?? 0) > 0
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Quantité", text: $quantityText)
                        .keyboardType(.numberPad)
                        .focused($isFocused)
                    
                    // Boutons rapides
                    HStack(spacing: 8) {
                        Button("+1") {
                            if let current = Int(quantityText) {
                                quantityText = "\(current + 1)"
                            } else {
                                quantityText = "1"
                            }
                        }
                        .buttonStyle(.bordered)
                        
                        Button("+5") {
                            if let current = Int(quantityText) {
                                quantityText = "\(current + 5)"
                            } else {
                                quantityText = "5"
                            }
                        }
                        .buttonStyle(.bordered)
                        
                        Button("+10") {
                            if let current = Int(quantityText) {
                                quantityText = "\(current + 10)"
                            } else {
                                quantityText = "10"
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                } header: {
                    Text("Quantité")
                } footer: {
                    Text("Ajoutez simplement le nombre de résistances en stock")
                }
            }
            .navigationTitle("Ajouter des résistances")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        let quantity = Int(quantityText) ?? 1
                        
                        // Utiliser des valeurs par défaut pour les champs non nécessaires
                        let resistance = Resistance(
                            brand: "Résistance",
                            model: "Standard",
                            ohms: 1.0,
                            quantity: quantity
                        )
                        dataManager.addResistance(resistance)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
            .onAppear {
                isFocused = true
            }
        }
    }
}

// MARK: - Vues pour les Cotons

struct CottonsListView: View {
    @EnvironmentObject var dataManager: DataManager
    @Binding var showingAdd: Bool
    
    var body: some View {
        Group {
            if dataManager.cottons.isEmpty {
                ContentUnavailableView {
                    Label("Aucun coton", systemImage: "square.grid.3x3.fill")
                } description: {
                    Text("Ajoutez vos premières boîtes de cotons pour commencer")
                } actions: {
                    Button("Ajouter des cotons") {
                        showingAdd = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    ForEach(dataManager.cottons) { cotton in
                        NavigationLink {
                            CottonDetailView(cotton: cotton)
                                .environmentObject(dataManager)
                        } label: {
                            CottonRow(cotton: cotton)
                        }
                    }
                    .onDelete { indexSet in
                        for index in indexSet {
                            dataManager.deleteCotton(dataManager.cottons[index])
                        }
                    }
                }
            }
        }
    }
}

struct CottonRow: View {
    let cotton: Cotton
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.grid.3x3.fill")
                .font(.system(size: 20))
                .foregroundColor(.purple)
                .frame(width: 32, height: 32)
            
            Text("Cotons")
                .font(.system(size: 16, weight: .medium))
            
            Spacer()
            
            HStack(spacing: 4) {
                Text("\(cotton.boxCount)")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(cotton.boxCount > 0 ? .green : .red)
                
                Text("boîte\(cotton.boxCount > 1 ? "s" : "")")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                
                Text("(\(cotton.totalCotons) cotons)")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 6)
    }
}

struct AddCottonView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    
    @State private var boxCountText = "1"
    @FocusState private var isFocused: Bool
    
    var isValid: Bool {
        Int(boxCountText) != nil && (Int(boxCountText) ?? 0) > 0
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre de boîtes", text: $boxCountText)
                        .keyboardType(.numberPad)
                        .focused($isFocused)
                    
                    // Boutons rapides
                    HStack(spacing: 8) {
                        Button("+1") {
                            if let current = Int(boxCountText) {
                                boxCountText = "\(current + 1)"
                            } else {
                                boxCountText = "1"
                            }
                        }
                        .buttonStyle(.bordered)
                        
                        Button("+2") {
                            if let current = Int(boxCountText) {
                                boxCountText = "\(current + 2)"
                            } else {
                                boxCountText = "2"
                            }
                        }
                        .buttonStyle(.bordered)
                        
                        Button("+5") {
                            if let current = Int(boxCountText) {
                                boxCountText = "\(current + 5)"
                            } else {
                                boxCountText = "5"
                            }
                        }
                        .buttonStyle(.bordered)
                        
                        Button("+10") {
                            if let current = Int(boxCountText) {
                                boxCountText = "\(current + 10)"
                            } else {
                                boxCountText = "10"
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                } header: {
                    Text("Quantité")
                } footer: {
                    Text("Chaque boîte contient 20 cotons")
                }
            }
            .navigationTitle("Ajouter des cotons")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        let boxCount = Int(boxCountText) ?? 1
                        let cotton = Cotton(boxCount: boxCount)
                        dataManager.addCotton(cotton)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
            .onAppear {
                isFocused = true
            }
        }
    }
}

struct CottonDetailView: View {
    let cotton: Cotton
    @EnvironmentObject var dataManager: DataManager
    @State private var boxCount: Int
    
    init(cotton: Cotton) {
        self.cotton = cotton
        _boxCount = State(initialValue: cotton.boxCount)
    }
    
    var totalCotons: Int {
        boxCount * 20
    }
    
    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Nombre de boîtes")
                        .font(.system(size: 16))
                    Spacer()
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Text("\(boxCount)")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(boxCount > 0 ? .green : .red)
                            Text("boîte\(boxCount > 1 ? "s" : "")")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                        Stepper("", value: $boxCount, in: 0...1000)
                            .onChange(of: boxCount) { _, newValue in
                                var updatedCotton = cotton
                                updatedCotton.boxCount = newValue
                                dataManager.updateCotton(updatedCotton)
                            }
                    }
                }
                
                LabeledContent("Total cotons", value: "\(totalCotons)")
            } header: {
                Text("Informations")
            } footer: {
                Text("Chaque boîte contient 20 cotons")
            }
        }
        .navigationTitle("Cotons")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let updated = dataManager.cottons.first(where: { $0.id == cotton.id }) {
                boxCount = updated.boxCount
            }
        }
    }
}

// MARK: - Vue des filtres
struct FiltersView: View {
    @Environment(\.dismiss) var dismiss
    @Binding var selectedBrand: String?
    @Binding var selectedNicotineStrength: Double?
    @Binding var selectedNicotineSalt: Bool?
    @Binding var sortOption: LiquidSortOption
    let availableBrands: [String]
    let availableStrengths: [Double]
    let availableNicotineTypes: (hasClassic: Bool, hasSalt: Bool)
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    // Options de tri
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Trier par")
                            .font(.headline)
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Button {
                                    sortOption = .none
                                } label: {
                                    Text("Aucun")
                                        .font(.subheadline)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(sortOption == .none ? Color.blue : Color.gray.opacity(0.2))
                                        .foregroundColor(sortOption == .none ? .white : .primary)
                                        .cornerRadius(10)
                                }
                                .buttonStyle(.plain)
                                
                                Button {
                                    sortOption = .brandAZ
                                } label: {
                                    Text("Marque A-Z")
                                        .font(.subheadline)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(sortOption == .brandAZ ? Color.blue : Color.gray.opacity(0.2))
                                        .foregroundColor(sortOption == .brandAZ ? .white : .primary)
                                        .cornerRadius(10)
                                }
                                .buttonStyle(.plain)
                                
                                Button {
                                    sortOption = .volumeAsc
                                } label: {
                                    Text("Quantités ↑")
                                        .font(.subheadline)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(sortOption == .volumeAsc ? Color.blue : Color.gray.opacity(0.2))
                                        .foregroundColor(sortOption == .volumeAsc ? .white : .primary)
                                        .cornerRadius(10)
                                }
                                .buttonStyle(.plain)
                                
                                Button {
                                    sortOption = .volumeDesc
                                } label: {
                                    Text("Quantités ↓")
                                        .font(.subheadline)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(sortOption == .volumeDesc ? Color.blue : Color.gray.opacity(0.2))
                                        .foregroundColor(sortOption == .volumeDesc ? .white : .primary)
                                        .cornerRadius(10)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                    .padding(.vertical, 8)
                } header: {
                    Text("Trier")
                }
                
                Section {
                    // Filtre par marque
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Marque")
                            .font(.headline)
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Button {
                                    selectedBrand = nil
                                } label: {
                                    Text("Toutes")
                                        .font(.subheadline)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(selectedBrand == nil ? Color.blue : Color.gray.opacity(0.2))
                                        .foregroundColor(selectedBrand == nil ? .white : .primary)
                                        .cornerRadius(10)
                                }
                                
                                ForEach(availableBrands, id: \.self) { brand in
                                    Button {
                                        selectedBrand = selectedBrand == brand ? nil : brand
                                    } label: {
                                        Text(brand)
                                            .font(.subheadline)
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 10)
                                            .background(selectedBrand == brand ? Color.blue : Color.gray.opacity(0.2))
                                            .foregroundColor(selectedBrand == brand ? .white : .primary)
                                            .cornerRadius(10)
                                    }
                                }
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                    .padding(.vertical, 8)
                } header: {
                    Text("Filtrer par marque")
                }
                
                Section {
                    // Filtre par dosage
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Dosage en nicotine")
                            .font(.headline)
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Button {
                                    selectedNicotineStrength = nil
                                } label: {
                                    Text("Tous")
                                        .font(.subheadline)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(selectedNicotineStrength == nil ? Color.blue : Color.gray.opacity(0.2))
                                        .foregroundColor(selectedNicotineStrength == nil ? .white : .primary)
                                        .cornerRadius(10)
                                }
                                
                                ForEach(availableStrengths, id: \.self) { strength in
                                    Button {
                                        selectedNicotineStrength = selectedNicotineStrength == strength ? nil : strength
                                    } label: {
                                        Text(String(format: strength.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f mg" : "%.1f mg", strength))
                                            .font(.subheadline)
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 10)
                                            .background(selectedNicotineStrength == strength ? Color.blue : Color.gray.opacity(0.2))
                                            .foregroundColor(selectedNicotineStrength == strength ? .white : .primary)
                                            .cornerRadius(10)
                                    }
                                }
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                    .padding(.vertical, 8)
                } header: {
                    Text("Filtrer par dosage")
                }
                
                Section {
                    // Filtre par sel de nicotine
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Type de nicotine")
                            .font(.headline)
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                // Bouton "Tous" - toujours affiché si au moins un type est présent
                                if availableNicotineTypes.hasClassic || availableNicotineTypes.hasSalt {
                                    Button {
                                        selectedNicotineSalt = nil
                                    } label: {
                                        Text("Tous")
                                            .font(.subheadline)
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 10)
                                            .background(selectedNicotineSalt == nil ? Color.blue : Color.gray.opacity(0.2))
                                            .foregroundColor(selectedNicotineSalt == nil ? .white : .primary)
                                            .cornerRadius(10)
                                    }
                                    .buttonStyle(.plain)
                                }
                                
                                // Bouton "Classique" - affiché uniquement si présent dans le stock
                                if availableNicotineTypes.hasClassic {
                                    Button {
                                        // Toggle : si déjà sélectionné (false), désélectionner (nil), sinon sélectionner (false)
                                        if selectedNicotineSalt == false {
                                            selectedNicotineSalt = nil
                                        } else {
                                            selectedNicotineSalt = false
                                        }
                                    } label: {
                                        Text("Classique")
                                            .font(.subheadline)
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 10)
                                            .background(selectedNicotineSalt == false ? Color.blue : Color.gray.opacity(0.2))
                                            .foregroundColor(selectedNicotineSalt == false ? .white : .primary)
                                            .cornerRadius(10)
                                    }
                                    .buttonStyle(.plain)
                                }
                                
                                // Bouton "Sel de nicotine" - affiché uniquement si présent dans le stock
                                if availableNicotineTypes.hasSalt {
                                    Button {
                                        // Toggle : si déjà sélectionné (true), désélectionner (nil), sinon sélectionner (true)
                                        if selectedNicotineSalt == true {
                                            selectedNicotineSalt = nil
                                        } else {
                                            selectedNicotineSalt = true
                                        }
                                    } label: {
                                        Text("Sel de nicotine")
                                            .font(.subheadline)
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 10)
                                            .background(selectedNicotineSalt == true ? Color.blue : Color.gray.opacity(0.2))
                                            .foregroundColor(selectedNicotineSalt == true ? .white : .primary)
                                            .cornerRadius(10)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                    .padding(.vertical, 8)
                } header: {
                    Text("Filtrer par type")
                }
                
                Section {
                    Button {
                        selectedBrand = nil
                        selectedNicotineStrength = nil
                        selectedNicotineSalt = nil
                        sortOption = .none
                    } label: {
                        HStack {
                            Spacer()
                            Text("Réinitialiser les filtres")
                                .foregroundColor(.red)
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle("Filtres")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Terminé") {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    StockView()
        .environmentObject(DataManager.shared)
}
