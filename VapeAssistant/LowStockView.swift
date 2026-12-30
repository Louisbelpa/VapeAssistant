import SwiftUI

struct LowStockView: View {
    @EnvironmentObject var dataManager: DataManager
    
    var lowStockItems: (liquids: [Liquid], resistances: [Resistance], cottons: [Cotton]) {
        dataManager.checkLowStock()
    }
    
    var body: some View {
        Group {
            ThemedList {
                if lowStockItems.liquids.isEmpty && lowStockItems.resistances.isEmpty && lowStockItems.cottons.isEmpty {
                    ContentUnavailableView {
                        Label("Stock suffisant", systemImage: "checkmark.circle.fill")
                    } description: {
                        Text("Rien à racheter pour le moment.")
                    }
                } else {
                    if !lowStockItems.liquids.isEmpty {
                        Section {
                            ForEach(lowStockItems.liquids) { liquid in
                                LowStockRow(
                                    icon: "drop.fill",
                                    name: liquid.name,
                                    brand: liquid.detail,
                                    quantity: liquid.stockText,
                                    color: Theme.accent
                                )
                            }
                        } header: {
                            Text("Liquides")
                        }
                    }
                    
                    if !lowStockItems.resistances.isEmpty {
                        Section {
                            ForEach(lowStockItems.resistances) { resistance in
                                LowStockRow(
                                    icon: "bolt.fill",
                                    name: resistance.displayName,
                                    brand: resistance.ohms > 0 ? "\(resistance.ohms.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))) Ω" : "Valeur non précisée",
                                    quantity: "\(resistance.quantity) en stock",
                                    color: Theme.accent
                                )
                            }
                        } header: {
                            Text("Résistances")
                        }
                    }
                    
                    if !lowStockItems.cottons.isEmpty {
                        Section {
                            ForEach(lowStockItems.cottons) { cotton in
                                LowStockRow(
                                    icon: "square.grid.2x2.fill",
                                    name: "Coton",
                                    brand: "20 par boîte",
                                    quantity: "\(cotton.boxCount) boîte\(cotton.boxCount > 1 ? "s" : "")",
                                    color: Theme.accent
                                )
                            }
                        } header: {
                            Text("Cotons")
                        }
                    }
                }
                
                Section {
                    Stepper(
                        "Alerter à partir de \(dataManager.settings.lowStockThreshold)",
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
                    Text("Seuil")
                } footer: {
                    Text("Vos fioles sont signalées en dessous de ce nombre.")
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
                    .foregroundColor(Theme.muted)
            }
            
            Spacer()
            
            Text(quantity)
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(Theme.warning)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    LowStockView()
        .environmentObject(DataManager.shared)
}

