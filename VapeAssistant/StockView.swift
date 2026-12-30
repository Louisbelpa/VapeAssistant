import SwiftUI

enum StockType: String, CaseIterable, Identifiable {
    case liquide = "Liquides"
    case resistance = "Résistances"
    case coton = "Cotons"
    
    var id: String { rawValue }
}

enum LiquidSortOption: String, CaseIterable {
    case none = "Aucun"
    case brandAZ = "Marque A-Z"
    case volumeAsc = "Quantités ↑"
    case volumeDesc = "Quantités ↓"
}

struct StockView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var addingType: StockType?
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
    
    
    private var hasActiveFilter: Bool {
        selectedBrand != nil || selectedNicotineStrength != nil || selectedNicotineSalt != nil
    }
    
    var body: some View {
        NavigationStack {
            List {
                Group {
                    liquidSection
                    resistanceSection
                    cottonSection
                }
                .listRowBackground(Theme.surface)
                .listRowSeparatorTint(Theme.line)
                .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.surface.ignoresSafeArea())
            .environment(\.locale, Locale(identifier: "fr_FR"))
            .navigationTitle("Stocks")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showingFilters = true } label: {
                        Image(systemName: hasActiveFilter ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                    }
                    .accessibilityLabel(hasActiveFilter ? "Filtrer et trier, filtre actif" : "Filtrer et trier")
                    
                    Menu {
                        Button("Liquide", systemImage: "drop") { addingType = .liquide }
                        Button("Résistances", systemImage: "bolt") { addingType = .resistance }
                        Button("Cotons", systemImage: "shippingbox") { addingType = .coton }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Ajouter au stock")
                }
            }
            .sheet(item: $addingType) { type in
                switch type {
                case .liquide: LiquidFormView().environmentObject(dataManager)
                case .resistance: AddResistanceView().environmentObject(dataManager)
                case .coton: AddCottonView().environmentObject(dataManager)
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
        .coachMarks(ScreenCoachMarks.stock)
    }
    
    // MARK: Liquides
    
    private var liquidSection: some View {
        Section {
            if dataManager.liquids.isEmpty {
                addRow("Ajouter un premier liquide", type: .liquide)
            } else if filteredLiquids.isEmpty {
                Button("Aucun résultat. Effacer les filtres") {
                    selectedBrand = nil
                    selectedNicotineStrength = nil
                    selectedNicotineSalt = nil
                }
                .foregroundStyle(Theme.accent)
            }
            ForEach(filteredLiquids) { liquid in
                NavigationLink {
                    LiquidDetailView(liquid: liquid)
                        .environmentObject(dataManager)
                } label: {
                    StockItemRow(
                        name: liquid.name,
                        detail: liquid.detail,
                        quantity: liquid.stockText,
                        isLow: liquid.volume < Double(dataManager.settings.lowStockThreshold),
                        isFavorite: liquid.isFavorite
                    ) {
                        StockGlyphs(count: Int(liquid.volume)) {
                            VialShape().fill(liquid.iconColor).frame(width: 11, height: 26)
                        }
                    }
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
                    .tint(Theme.bar)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        dataManager.deleteLiquid(liquid)
                    } label: {
                        Label("Supprimer", systemImage: "trash.fill")
                    }
                }
                .spotlightTag(liquid.id == filteredLiquids.first?.id ? "stock_swipe_fav" : "")
            }
            if !dataManager.liquids.isEmpty {
                addRow("Ajouter un liquide", type: .liquide)
            }
        } header: {
            let vials = dataManager.totalVialsInStock()
            StockSectionHeader(
                title: "Liquides",
                detail: "\(vials) fiole\(vials > 1 ? "s" : ""), \(dataManager.totalMlInStock().formattedVolume())"
            )
        }
    }
    
    // MARK: Résistances
    
    private var resistanceSection: some View {
        Section {
            ForEach(dataManager.resistances) { resistance in
                NavigationLink {
                    ResistanceDetailView(resistance: resistance)
                        .environmentObject(dataManager)
                } label: {
                    StockItemRow(
                        name: resistance.displayName,
                        detail: resistance.ohms > 0 ? "\(ohms(resistance.ohms)) Ω" : "Valeur non précisée",
                        quantity: resistance.quantity == 0 ? "Épuisé" : "\(resistance.quantity) pièce\(resistance.quantity > 1 ? "s" : "")",
                        isLow: resistance.quantity <= (resistance.lowStockThreshold ?? dataManager.settings.lowStockThreshold)
                    ) {
                        StockGlyphs(count: resistance.quantity) { CoilGlyph() }
                    }
                }
            }
            .onDelete { indexSet in
                let items = indexSet.map { dataManager.resistances[$0] }
                items.forEach(dataManager.deleteResistance)
            }
            addRow("Ajouter des résistances", type: .resistance)
        } header: {
            StockSectionHeader(title: "Résistances", detail: "\(dataManager.totalResistancesInStock()) en stock")
        }
    }
    
    private func ohms(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))
    }
    
    // MARK: Cotons
    
    private var cottonSection: some View {
        Section {
            ForEach(dataManager.cottons) { cotton in
                NavigationLink {
                    CottonDetailView(cotton: cotton)
                        .environmentObject(dataManager)
                } label: {
                    StockItemRow(
                        name: "Coton",
                        detail: "20 cotons par boîte",
                        quantity: cotton.boxCount == 0 ? "Épuisé" : "\(cotton.boxCount) boîte\(cotton.boxCount > 1 ? "s" : "")",
                        isLow: cotton.boxCount <= dataManager.settings.lowStockThreshold
                    ) {
                        StockGlyphs(count: cotton.boxCount) { BoxGlyph() }
                    }
                }
            }
            .onDelete { indexSet in
                let items = indexSet.map { dataManager.cottons[$0] }
                items.forEach(dataManager.deleteCotton)
            }
            addRow("Ajouter des cotons", type: .coton)
        } header: {
            StockSectionHeader(title: "Cotons", detail: "\(dataManager.totalCotons()) coton\(dataManager.totalCotons() > 1 ? "s" : "")")
        }
    }
    
    private func addRow(_ title: String, type: StockType) -> some View {
        Button { addingType = type } label: {
            Label(title, systemImage: "plus")
                .font(.body.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        }
        .foregroundStyle(Theme.accent)
    }
}

struct StockSectionHeader: View {
    let title: String
    let detail: String
    
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.ink)
            Spacer()
            Text(detail)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .textCase(nil)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Theme.surface)
        .listRowInsets(EdgeInsets())
    }
}

// Ligne de stock : le nom, puis une petite unité dessinée par pièce restante
struct StockItemRow<Glyphs: View>: View {
    let name: String
    let detail: String
    let quantity: String
    var isLow = false
    var isFavorite = false
    @ViewBuilder let glyphs: () -> Glyphs
    @Environment(\.dynamicTypeSize) private var typeSize
    
    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        
        layout {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    if isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.ink)
                            .accessibilityLabel("Favori")
                    }
                }
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: isLarge ? .leading : .trailing, spacing: 4) {
                glyphs()
                Text(quantity)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isLow ? Theme.warning : Theme.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Vues de détail

struct LiquidDetailView: View {
    let liquid: Liquid
    @EnvironmentObject var dataManager: DataManager
    @State private var showingEdit = false
    
    /// Version à jour, le stock pouvant changer pendant que la fiche est ouverte.
    private var current: Liquid {
        dataManager.liquids.first { $0.id == liquid.id } ?? liquid
    }
    
    private var bottles: Binding<Int> {
        Binding(
            get: { Int(current.volume) },
            set: { count in
                var updated = current
                updated.volume = Double(count)
                dataManager.updateLiquid(updated)
            }
        )
    }
    
    private var openBottle: Binding<Double> {
        Binding(
            get: { current.currentBottleMl },
            set: { amount in
                var updated = current
                updated.openBottleMl = amount
                dataManager.updateLiquid(updated)
            }
        )
    }
    
    var body: some View {
        ThemedForm {
            Section {
                VStack(spacing: 14) {
                    VialShape()
                        .fill(current.iconColor)
                        .frame(width: 34, height: 80)
                        .accessibilityHidden(true)
                    VStack(spacing: 2) {
                        Text(current.name)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Theme.ink)
                        if !current.detail.isEmpty {
                            Text(current.detail)
                                .font(.subheadline)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            
            Section {
                Stepper(value: bottles, in: 0...999) {
                    Text("\(bottles.wrappedValue) fiole\(bottles.wrappedValue > 1 ? "s" : "") en stock")
                        .foregroundStyle(bottles.wrappedValue == 0 ? Theme.warning : Theme.ink)
                }
                if current.volume >= 1 {
                    Stepper(value: openBottle, in: 1...max(1, current.bottleCapacity), step: 1) {
                        LabeledContent("Fiole en cours", value: current.currentBottleMl.formattedVolume())
                    }
                    Button(current.volume > 1 ? "Fiole finie, passer à la suivante" : "Fiole finie") {
                        var updated = current
                        _ = updated.pour(updated.currentBottleMl)
                        dataManager.updateLiquid(updated)
                    }
                    .foregroundStyle(Theme.accent)
                }
            } footer: {
                Text("Chaque remplissage du tank est retiré de la fiole en cours. Corrigez ici si elle ne correspond pas.")
            }
            
            Section {
                if let volume = current.volumePerBottle {
                    LabeledContent("Contenance", value: volume.formattedVolume())
                }
                if let strength = current.nicotineStrength {
                    LabeledContent("Nicotine", value: strength == 0 ? "Sans" : "\(strength.formattedNumber()) mg/ml")
                }
                if current.isNicotineSalt {
                    LabeledContent("Type", value: "Sel de nicotine")
                }
            }
        }
        .navigationTitle("Liquide")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Modifier") { showingEdit = true }
            }
        }
        .sheet(isPresented: $showingEdit) {
            LiquidFormView(editing: current)
                .environmentObject(dataManager)
        }
    }
}

struct ResistanceDetailView: View {
    let resistance: Resistance
    @EnvironmentObject var dataManager: DataManager
    @State private var draft: ResistanceDraft
    
    init(resistance: Resistance) {
        self.resistance = resistance
        _draft = State(initialValue: ResistanceDraft(resistance))
    }
    
    private var current: Resistance {
        dataManager.resistances.first { $0.id == resistance.id } ?? resistance
    }
    
    private var quantity: Binding<Int> {
        Binding(
            get: { current.quantity },
            set: { count in
                var updated = current
                updated.quantity = count
                dataManager.updateResistance(updated)
            }
        )
    }
    
    var body: some View {
        ThemedForm {
            Section {
                Stepper(value: quantity, in: 0...1000) {
                    Text("\(quantity.wrappedValue) en stock")
                        .foregroundStyle(quantity.wrappedValue == 0 ? Theme.warning : Theme.ink)
                }
            }
            Section {
                ResistanceFields(draft: $draft)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Résistance")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: draft) { _, newDraft in
            var updated = current
            newDraft.apply(to: &updated)
            dataManager.updateResistance(updated)
        }
    }
}

// MARK: - Vues pour les Cotons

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
        ThemedForm {
            Section {
                HStack {
                    Text("Nombre de boîtes")
                        .font(.callout)
                    Spacer()
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Text("\(boxCount)")
                                .font(.title3.weight(.bold))
                                .foregroundColor(boxCount > 0 ? Theme.ink : Theme.warning)
                            Text("boîte\(boxCount > 1 ? "s" : "")")
                                .font(.subheadline)
                                .foregroundColor(Theme.muted)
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
            ThemedForm {
                Section {
                    Picker("Trier par", selection: $sortOption) {
                        Text("Ordre d’ajout").tag(LiquidSortOption.none)
                        Text("Marque, de A à Z").tag(LiquidSortOption.brandAZ)
                        Text("Moins de stock d’abord").tag(LiquidSortOption.volumeAsc)
                        Text("Plus de stock d’abord").tag(LiquidSortOption.volumeDesc)
                    }
                }
                
                Section {
                    Picker("Marque", selection: $selectedBrand) {
                        Text("Toutes").tag(String?.none)
                        ForEach(availableBrands, id: \.self) { brand in
                            Text(brand).tag(String?.some(brand))
                        }
                    }
                    Picker("Nicotine", selection: $selectedNicotineStrength) {
                        Text("Toutes").tag(Double?.none)
                        ForEach(availableStrengths, id: \.self) { strength in
                            Text(strength == 0 ? "Sans" : "\(strength.formattedNumber()) mg").tag(Double?.some(strength))
                        }
                    }
                    if availableNicotineTypes.hasClassic && availableNicotineTypes.hasSalt {
                        Picker("Type", selection: $selectedNicotineSalt) {
                            Text("Tous").tag(Bool?.none)
                            Text("Classique").tag(Bool?.some(false))
                            Text("Sel de nicotine").tag(Bool?.some(true))
                        }
                    }
                } header: {
                    Text("Afficher")
                }
                
                Section {
                    Button {
                        selectedBrand = nil
                        selectedNicotineStrength = nil
                        selectedNicotineSalt = nil
                        sortOption = .none
                    } label: {
                        Text("Réinitialiser")
                            .foregroundStyle(Theme.warning)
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
