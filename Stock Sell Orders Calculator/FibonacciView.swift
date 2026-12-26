import SwiftUI

struct FibonacciView: View {
    let stock: Stock
    @ObservedObject var settingsManager: StrategySettingsManager
    @Environment(\.dismiss) private var dismiss
    @State private var lowString: String
    @State private var highString: String
    @State private var trend: FibonacciLevels.Trend
    @State private var selection: Set<String>
    @FocusState private var focusedField: Field?
    
    enum Field: Hashable {
        case low, high
    }
    
    private static let stockNameKey = "fibonacciStockName"
    private static let lowKey = "fibonacciLow"
    private static let highKey = "fibonacciHigh"
    private static let trendKey = "fibonacciTrend"
    
    init(stock: Stock, settingsManager: StrategySettingsManager) {
        self.stock = stock
        self.settingsManager = settingsManager
        
        // The saved range belongs to one stock, don't show it for another one.
        let defaults = UserDefaults.standard
        let isSameStock = defaults.string(forKey: Self.stockNameKey) == stock.name
        let low = isSameStock ? defaults.string(forKey: Self.lowKey) ?? "" : ""
        let high = isSameStock ? defaults.string(forKey: Self.highKey) ?? "" : ""
        let trend = defaults.string(forKey: Self.trendKey).flatMap(FibonacciLevels.Trend.init) ?? .up
        let levels = Self.makeLevels(low: low, high: high, trend: trend)
        
        self._lowString = State(initialValue: low)
        self._highString = State(initialValue: high)
        self._trend = State(initialValue: trend)
        self._selection = State(initialValue: levels?.suggestedSelection(averagePrice: stock.averagePrice) ?? [])
    }
    
    private var levels: FibonacciLevels? {
        Self.makeLevels(low: lowString, high: highString, trend: trend)
    }
    
    private static func makeLevels(low: String, high: String, trend: FibonacciLevels.Trend) -> FibonacciLevels? {
        guard let low = parse(low), let high = parse(high) else { return nil }
        return FibonacciLevels(low: low, high: high, trend: trend)
    }
    
    /// The decimal pad types a comma in some regions.
    private static func parse(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: "."))
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.appBackground.edgesIgnoringSafeArea(.all)
                
                ScrollView {
                    VStack(spacing: 20) {
                        rangeCard
                        
                        if let levels {
                            levelsCard(levels)
                            
                            if stock.averagePrice > 0 {
                                useAsTargetsButton(levels)
                            }
                        } else if !lowString.isEmpty && !highString.isEmpty {
                            Text("Enter valid prices, with the 52-week high above the 52-week low.")
                                .font(.footnote)
                                .foregroundColor(.red)
                        }
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Fibonacci Levels")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundColor(.accentColor)
                }
            }
            .onChange(of: levels) {
                selection = levels?.suggestedSelection(averagePrice: stock.averagePrice) ?? []
                saveRange()
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
    
    private var rangeCard: some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                priceField(title: "52-Week Low", text: $lowString, field: .low)
                priceField(title: "52-Week High", text: $highString, field: .high)
            }
            
            Picker("Trend", selection: $trend) {
                ForEach(FibonacciLevels.Trend.allCases) { trend in
                    Text(trend.rawValue).tag(trend)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding()
        .background(cardBackground)
    }
    
    private func priceField(title: String, text: Binding<String>, field: Field) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            HStack {
                Image(systemName: "dollarsign")
                    .foregroundColor(.secondary)
                    .frame(width: 16, height: 16)
                TextField("0.00", text: text)
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: field)
                    .accessibilityLabel(title)
            }
            .padding()
            .background(Color.secondarySystemBackground)
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity)
    }
    
    private func levelsCard(_ levels: FibonacciLevels) -> some View {
        let above = Set(levels.levelsAbove(stock.averagePrice).map(\.id))
        let below = Set(levels.levelsBelow(stock.averagePrice).map(\.id))
        
        return VStack(alignment: .leading, spacing: 8) {
            if stock.averagePrice > 0 {
                Text("Your average price: $\(String(format: "%.2f", stock.averagePrice))")
                    .font(.headline)
                Text("Pick up to \(FibonacciLevels.maxTargetsPerSide) levels above it for profit taking and up to \(FibonacciLevels.maxTargetsPerSide) below it for stop loss.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                Text("Add your average price on the main screen to use these levels as targets.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            ForEach(levels.levels) { level in
                if stock.averagePrice > 0 {
                    let side = above.contains(level.id) ? above : below
                    let isSelected = selection.contains(level.id)
                    let isSideFull = selection.intersection(side).count >= FibonacciLevels.maxTargetsPerSide
                    
                    Button {
                        if isSelected {
                            selection.remove(level.id)
                        } else {
                            selection.insert(level.id)
                        }
                    } label: {
                        levelRow(level, isSelected: isSelected)
                    }
                    .buttonStyle(.plain)
                    .disabled(!side.contains(level.id) || (isSideFull && !isSelected))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                } else {
                    levelRow(level, isSelected: nil)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(cardBackground)
    }
    
    private func levelRow(_ level: FibonacciLevels.Level, isSelected: Bool?) -> some View {
        HStack(spacing: 12) {
            if let isSelected {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? .accentColor : .secondary)
            }
            
            Text(level.id)
                .font(.subheadline)
            
            Spacer()
            
            VStack(alignment: .trailing, spacing: 2) {
                Text("$\(String(format: "%.2f", level.price))")
                    .font(.body)
                    .fontWeight(.medium)
                if stock.averagePrice > 0 {
                    let distance = (level.price / stock.averagePrice - 1) * 100
                    Text("\(String(format: "%+.1f", distance))% from average")
                        .font(.caption)
                        .foregroundColor(distance < 0 ? .red : .green)
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.customRectangleFill)
        )
        .contentShape(Rectangle())
    }
    
    private func useAsTargetsButton(_ levels: FibonacciLevels) -> some View {
        VStack(spacing: 8) {
            Button {
                if let strategy = levels.strategy(selection: selection, averagePrice: stock.averagePrice) {
                    settingsManager.currentSettings = strategy
                    dismiss()
                }
            } label: {
                Text("Use as Targets")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.accentColor)
                    )
            }
            .disabled(selection.isEmpty)
            .opacity(selection.isEmpty ? 0.5 : 1)
            
            Text("Replaces your current targets and splits your shares evenly between the selected levels. You can adjust them in Strategy settings.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
    }
    
    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(Color.customBackground)
            .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 5)
    }
    
    private func saveRange() {
        guard levels != nil else { return }
        let defaults = UserDefaults.standard
        defaults.set(stock.name, forKey: Self.stockNameKey)
        defaults.set(lowString, forKey: Self.lowKey)
        defaults.set(highString, forKey: Self.highKey)
        defaults.set(trend.rawValue, forKey: Self.trendKey)
    }
}
