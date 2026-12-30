import SwiftUI

// MARK: - Liquide : ajout et modification

struct LiquidFormView: View {
    /// Liquide à modifier, ou nil pour un ajout.
    let editing: Liquid?
    
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var flavor = ""
    @State private var brand = ""
    @State private var strength: Double?
    @State private var isSalt = false
    @State private var bottles = 1
    @State private var volumePerBottle: Double? = 10
    @State private var boosters = 0
    @State private var colorName = "blue"
    @State private var isReady = false
    @FocusState private var focus: Field?
    
    private enum Field { case flavor, brand }
    
    init(editing: Liquid? = nil) {
        self.editing = editing
    }
    
    private var trimmedFlavor: String { flavor.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedBrand: String { brand.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isValid: Bool { !trimmedFlavor.isEmpty }
    
    // Grand format : des boosters de 10 ml à 20 mg versés dans une base sans nicotine
    private var canBoost: Bool { editing == nil && (volumePerBottle ?? 0) > 10 }
    private var finalVolume: Double? {
        volumePerBottle.map { $0 + Double(boosters) * 10 }
    }
    private var finalStrength: Double? {
        guard boosters > 0, let finalVolume else { return strength }
        return (Double(boosters) * 200 / finalVolume * 10).rounded() / 10
    }
    
    /// Les sels ont leurs propres dosages : on oublie celui choisi pour l'autre type.
    private var saltChoice: Binding<Bool> {
        Binding(get: { isSalt }, set: { newValue in
            guard newValue != isSalt else { return }
            if let strength, (isSalt ? Self.saltStrengths : Self.classicStrengths).contains(strength) { self.strength = nil }
            isSalt = newValue
        })
    }
    private static let classicStrengths: [Double] = [0, 3, 6, 12]
    private static let saltStrengths: [Double] = [5, 10, 20]
    
    private var brandSuggestions: [String] {
        dataManager.uniqueBrands().filter {
            $0 != trimmedBrand && (trimmedBrand.isEmpty || $0.localizedCaseInsensitiveContains(trimmedBrand))
        }
    }
    
    /// Uniquement des saveurs que l'utilisateur a déjà écrites lui-même.
    private var flavorSuggestions: [String] {
        guard editing == nil else { return [] }
        return Array(dataManager.knownFlavors().filter {
            $0 != trimmedFlavor && (trimmedFlavor.isEmpty || $0.localizedCaseInsensitiveContains(trimmedFlavor))
        }.prefix(8))
    }
    
    private var previewDetail: String {
        var parts = [trimmedBrand]
        if let finalStrength { parts.append("\(finalStrength.formattedNumber()) mg") }
        if isSalt { parts.append("sel") }
        let text = parts.filter { !$0.isEmpty }.joined(separator: ", ")
        return text.isEmpty ? "Marque, dosage" : text
    }
    
    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    preview
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                
                Section {
                    LabeledContent("Saveur") {
                        TextField("Écrivez la vôtre", text: $flavor)
                            .multilineTextAlignment(.trailing)
                            .focused($focus, equals: .flavor)
                            .submitLabel(.next)
                            .onSubmit { focus = .brand }
                    }
                    if focus == .flavor && !flavorSuggestions.isEmpty {
                        suggestions(flavorSuggestions) {
                            flavor = $0
                            focus = .brand
                        }
                    }
                    LabeledContent("Marque") {
                        TextField("Facultatif", text: $brand)
                            .multilineTextAlignment(.trailing)
                            .focused($focus, equals: .brand)
                            .submitLabel(.done)
                    }
                    if focus == .brand && !brandSuggestions.isEmpty {
                        suggestions(brandSuggestions) {
                            brand = $0
                            focus = nil
                        }
                    }
                    Stepper(value: $bottles, in: (editing == nil ? 1 : 0)...999) {
                        Text("\(bottles) fiole\(bottles > 1 ? "s" : "")")
                    }
                }
                
                Section {
                    if isReady {
                        ChoiceRow(options: [10, 50, 100], unit: "ml", value: $volumePerBottle)
                    }
                } header: {
                    Text("Contenance d’une fiole (ml)")
                } footer: {
                    if let finalVolume, bottles > 1 {
                        Text("Soit \((finalVolume * Double(bottles)).formattedVolume()) au total.")
                    }
                }
                
                Section {
                    if isReady {
                        Picker("Type de nicotine", selection: saltChoice) {
                            Text("Classique").tag(false)
                            Text("Sels").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        if boosters > 0 {
                            LabeledContent("Une fois mélangé", value: "\((finalStrength ?? 0).formattedNumber()) mg/ml, \((finalVolume ?? 0).formattedVolume())")
                        } else if isSalt {
                            ChoiceRow(options: Self.saltStrengths, unit: "mg/ml", value: $strength)
                        } else {
                            ChoiceRow(options: Self.classicStrengths, unit: "mg/ml", value: $strength)
                        }
                        if canBoost {
                            Stepper(value: $boosters, in: 0...20) {
                                Text(boosters == 0 ? "Sans booster" : "\(boosters) booster\(boosters > 1 ? "s" : "")")
                            }
                        }
                    }
                } header: {
                    Text("Nicotine (mg/ml)")
                } footer: {
                    if canBoost {
                        Text("Boosters de 10 ml à 20 mg, versés dans un liquide sans nicotine.")
                    }
                }
            }
            .contentMargins(.top, 4, for: .scrollContent)
            .listSectionSpacing(.compact)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(editing == nil ? "Nouveau liquide" : "Modifier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editing == nil ? "Ajouter" : "Enregistrer", action: save)
                        .disabled(!isValid)
                }
            }
            .onAppear(perform: load)
            .onChange(of: canBoost) { _, canBoost in
                if !canBoost { boosters = 0 }
            }
        }
    }
    
    // MARK: Aperçu et couleur
    
    private var preview: some View {
        VStack(spacing: 10) {
            VialShape()
                .fill(LiquidColorHelper.color(from: colorName))
                .frame(width: 26, height: 60)
                .animation(.snappy, value: colorName)
                .accessibilityHidden(true)
            
            VStack(spacing: 2) {
                Text(trimmedFlavor.isEmpty ? "Saveur" : trimmedFlavor)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(trimmedFlavor.isEmpty ? Theme.muted : Theme.ink)
                Text(previewDetail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            .multilineTextAlignment(.center)
            .accessibilityHidden(true)
            
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 6), spacing: 0) {
                ForEach(LiquidColorHelper.availableColors, id: \.name) { option in
                    let isSelected = option.name == colorName
                    Button { colorName = option.name } label: {
                        Circle()
                            .fill(option.color)
                            .frame(width: 28, height: 28)
                            .padding(4)
                            .overlay {
                                if isSelected { Circle().strokeBorder(Theme.ink, lineWidth: 2) }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Couleur \(LiquidColorHelper.frenchName(option.name))")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
    
    private func suggestions(_ names: [String], choose: @escaping (String) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(names, id: \.self) { name in
                    Button(name) { choose(name) }
                    .buttonStyle(.bordered)
                }
            }
        }
    }
    
    // MARK: Données
    
    private func load() {
        guard !isReady else { return }
        if let editing {
            flavor = editing.name
            brand = editing.brand
            strength = editing.nicotineStrength
            isSalt = editing.isNicotineSalt
            bottles = Int(editing.volume)
            volumePerBottle = editing.volumePerBottle
            colorName = editing.colorName ?? "blue"
        } else {
            // Une couleur encore libre, pour distinguer les fioles d'un coup d'œil
            let used = Set(dataManager.liquids.compactMap(\.colorName))
            colorName = LiquidColorHelper.availableColors.first { !used.contains($0.name) }?.name ?? "blue"
        }
        isReady = true
    }
    
    private func save() {
        if var liquid = editing {
            liquid.name = trimmedFlavor
            liquid.brand = trimmedBrand
            liquid.volume = Double(bottles)
            liquid.volumePerBottle = finalVolume
            liquid.nicotineStrength = finalStrength
            liquid.colorName = colorName
            liquid.isNicotineSalt = isSalt
            dataManager.updateLiquid(liquid)
        } else {
            dataManager.addLiquid(Liquid(
                name: trimmedFlavor,
                brand: trimmedBrand,
                volume: Double(bottles),
                volumePerBottle: finalVolume,
                nicotineStrength: finalStrength,
                colorName: colorName,
                isNicotineSalt: isSalt
            ))
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

/// Valeurs courantes en un toucher, et « Autre » pour saisir la sienne.
struct ChoiceRow: View {
    let options: [Double]
    let unit: String
    @Binding var value: Double?
    @State private var isCustom: Bool
    @State private var customText: String
    @FocusState private var isFocused: Bool
    
    init(options: [Double], unit: String, value: Binding<Double?>) {
        self.options = options
        self.unit = unit
        _value = value
        let custom = value.wrappedValue.flatMap { options.contains($0) ? nil : $0 }
        _isCustom = State(initialValue: custom != nil)
        _customText = State(initialValue: custom?.formattedNumber() ?? "")
    }
    
    var body: some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.self) { option in
                chip(option.formattedNumber(), isSelected: !isCustom && value == option) {
                    isCustom = false
                    isFocused = false
                    value = option
                }
                .accessibilityLabel("\(option.formattedNumber()) \(unit)")
            }
            chip("Autre", isSelected: isCustom) {
                guard !isCustom else { return }
                isCustom = true
                value = customText.toDouble()
                isFocused = true
            }
        }
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        
        if isCustom {
            LabeledContent("Autre valeur") {
                HStack(spacing: 6) {
                    TextField("0", text: $customText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .focused($isFocused)
                        .onChange(of: customText) { _, text in
                            value = text.toDouble().flatMap { $0 >= 0 ? $0 : nil }
                        }
                    Text(unit)
                }
            }
        }
    }
    
    private func chip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isSelected ? Theme.onInk : Theme.ink)
                .background(isSelected ? Theme.ink : Theme.ground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Quantité

/// Grand compteur, pour les ajouts qui ne demandent qu'un nombre.
struct QuantityCounter: View {
    @Binding var quantity: Int
    let unit: (Int) -> String
    
    var body: some View {
        HStack {
            button("minus", label: "Retirer un") { quantity -= 1 }
                .disabled(quantity <= 1)
                .opacity(quantity <= 1 ? 0.35 : 1)
            VStack(spacing: 0) {
                Text("\(quantity)")
                    .font(.largeTitle.weight(.bold))
                    .contentTransition(.numericText(value: Double(quantity)))
                    .foregroundStyle(Theme.ink)
                Text(unit(quantity))
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            button("plus", label: "Ajouter un") { quantity += 1 }
                .disabled(quantity >= 999)
        }
        .padding(.vertical, 8)
        .animation(.snappy, value: quantity)
        .sensoryFeedback(.selection, trigger: quantity)
    }
    
    private func button(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 52, height: 52)
                .background(Theme.ground, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Résistances

/// Champs facultatifs d'une résistance.
struct ResistanceDraft: Equatable {
    var brand = ""
    var model = ""
    var ohmsText = ""
    
    init() { }
    
    init(_ resistance: Resistance) {
        brand = resistance.brand
        model = resistance.model
        ohmsText = resistance.ohms > 0
            ? resistance.ohms.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))
            : ""
    }
    
    func apply(to resistance: inout Resistance) {
        let brand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        // Sans aucun nom, la ligne de stock doit rester lisible
        resistance.brand = brand.isEmpty && model.isEmpty ? "Résistance" : brand
        resistance.model = brand.isEmpty && model.isEmpty ? "Standard" : model
        resistance.ohms = max(ohmsText.toDouble() ?? 0, 0)
    }
}

struct ResistanceFields: View {
    @Binding var draft: ResistanceDraft
    
    var body: some View {
        LabeledContent("Marque") {
            TextField("Facultatif", text: $draft.brand).multilineTextAlignment(.trailing)
        }
        LabeledContent("Modèle") {
            TextField("Facultatif", text: $draft.model).multilineTextAlignment(.trailing)
        }
        LabeledContent("Valeur") {
            HStack(spacing: 6) {
                TextField("Facultatif", text: $draft.ohmsText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                Text("Ω")
            }
        }
    }
}

struct AddResistanceView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var quantity = 1
    @State private var targetId: UUID?
    @State private var draft = ResistanceDraft()
    @State private var isReady = false
    
    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    QuantityCounter(quantity: $quantity) { "résistance\($0 > 1 ? "s" : "")" }
                }
                Section {
                    if !dataManager.resistances.isEmpty {
                        Picker("Modèle", selection: $targetId) {
                            ForEach(dataManager.resistances) { resistance in
                                Text(resistance.displayName).tag(UUID?.some(resistance.id))
                            }
                            Text("Nouveau modèle").tag(UUID?.none)
                        }
                    }
                    if targetId == nil {
                        ResistanceFields(draft: $draft)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Résistances")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter", action: save)
                }
            }
            .onAppear {
                guard !isReady else { return }
                targetId = dataManager.resistances.first?.id
                isReady = true
            }
        }
        .presentationDetents([.medium, .large])
    }
    
    private func save() {
        if var existing = dataManager.resistances.first(where: { $0.id == targetId }) {
            existing.quantity += quantity
            dataManager.updateResistance(existing)
        } else {
            var resistance = Resistance(brand: "", model: "", ohms: 0, quantity: quantity)
            draft.apply(to: &resistance)
            dataManager.addResistance(resistance)
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

extension Resistance {
    var displayName: String {
        [brand, model].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

// MARK: - Cotons

struct AddCottonView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var boxes = 1
    
    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    QuantityCounter(quantity: $boxes) { "boîte\($0 > 1 ? "s" : "")" }
                } footer: {
                    Text("20 cotons par boîte, soit \(boxes * 20) cotons.")
                }
            }
            .navigationTitle("Cotons")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter", action: save)
                }
            }
        }
        .presentationDetents([.medium])
    }
    
    private func save() {
        // Les boîtes sont toutes identiques : on complète la ligne existante
        if var existing = dataManager.cottons.first {
            existing.boxCount += boxes
            dataManager.updateCotton(existing)
        } else {
            dataManager.addCotton(Cotton(boxCount: boxes))
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
