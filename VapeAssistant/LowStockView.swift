import SwiftUI

struct LowStockView: View {
    @EnvironmentObject var dataManager: DataManager
    
    var lowStockItems: (liquids: [Liquid], resistances: [Resistance], cottons: [Cotton]) {
        dataManager.checkLowStock()
    }
    
    var body: some View {
        NavigationStack {
            List {
                if lowStockItems.liquids.isEmpty && lowStockItems.resistances.isEmpty && lowStockItems.cottons.isEmpty {
                    ContentUnavailableView {
                        Label("Stock suffisant", systemImage: "checkmark.circle.fill")
                    } description: {
                        Text("Tous vos stocks sont suffisants")
                    }
                } else {
                    if !lowStockItems.liquids.isEmpty {
                        Section {
                            ForEach(lowStockItems.liquids) { liquid in
                                LowStockRow(
                                    icon: "drop.fill",
                                    name: liquid.name,
                                    brand: liquid.brand,
                                    quantity: "\(Int(liquid.volume)) fiole\(Int(liquid.volume) > 1 ? "s" : "")",
                                    color: .blue
                                )
                            }
                        } header: {
                            Text("Liquides en stock bas")
                        }
                    }
                    
                    if !lowStockItems.resistances.isEmpty {
                        Section {
                            ForEach(lowStockItems.resistances) { resistance in
                                LowStockRow(
                                    icon: "bolt.fill",
                                    name: resistance.model,
                                    brand: resistance.brand,
                                    quantity: "\(resistance.quantity) en stock",
                                    color: .orange
                                )
                            }
                        } header: {
                            Text("Résistances en stock bas")
                        }
                    }
                    
                    if !lowStockItems.cottons.isEmpty {
                        Section {
                            ForEach(lowStockItems.cottons) { cotton in
                                LowStockRow(
                                    icon: "square.grid.2x2.fill",
                                    name: "Cotons",
                                    brand: "Boîtes",
                                    quantity: "\(cotton.boxCount) boîte(s)",
                                    color: .gray
                                )
                            }
                        } header: {
                            Text("Cotons en stock bas")
                        }
                    }
                }
                
                Section {
                    Toggle("Activer les alertes", isOn: Binding(
                        get: { dataManager.settings.lowStockAlertEnabled },
                        set: { newValue in
                            dataManager.settings.lowStockAlertEnabled = newValue
                            dataManager.saveDataIfNeeded()
                        }
                    ))
                    
                    Stepper(
                        "Seuil d'alerte: \(dataManager.settings.lowStockThreshold)",
                        value: Binding(
                            get: { dataManager.settings.lowStockThreshold },
                            set: { newValue in
                                dataManager.settings.lowStockThreshold = newValue
                                dataManager.saveDataIfNeeded()
                            }
                        ),
                        in: 1...10
                    )
                } header: {
                    Text("Configuration")
                }
            }
            .navigationTitle("Stock bas")
        }
    }
}

struct LowStockRow: View {
    let icon: String
    let name: String
    let brand: String
    let quantity: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(color)
                .frame(width: 32)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.body)
                    .fontWeight(.medium)
                
                Text(brand)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Text(quantity)
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(.red)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    LowStockView()
        .environmentObject(DataManager.shared)
}

