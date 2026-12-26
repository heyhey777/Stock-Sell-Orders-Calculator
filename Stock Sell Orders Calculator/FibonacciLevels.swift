import Foundation

struct FibonacciLevels: Equatable {
    enum Trend: String, CaseIterable, Identifiable {
        case up = "Uptrend"
        case down = "Downtrend"
        
        var id: String { rawValue }
    }
    
    struct Level: Identifiable, Equatable {
        let id: String
        let price: Double
    }
    
    static let retracementRatios = [0.236, 0.382, 0.5, 0.618, 0.786]
    static let extensionRatios = [1.272, 1.618, 2.618]
    /// Same limit as the "Add Target" button in the strategy settings.
    static let maxTargetsPerSide = 3
    
    /// Sorted from the highest price to the lowest.
    let levels: [Level]
    
    /// Returns nil unless 0 < low < high.
    init?(low: Double, high: Double, trend: Trend) {
        guard low > 0, high > low, high.isFinite else { return nil }
        let range = high - low
        
        // An uptrend pulls back from the high and extends above it, a downtrend is the mirror image.
        func retracement(_ ratio: Double) -> Double {
            trend == .up ? high - range * ratio : low + range * ratio
        }
        func projection(_ ratio: Double) -> Double {
            trend == .up ? low + range * ratio : high - range * ratio
        }
        
        var levels = [
            Level(id: "52-week high", price: high),
            Level(id: "52-week low", price: low)
        ]
        levels += Self.retracementRatios.map {
            Level(id: "\(Self.percent($0)) retracement", price: retracement($0))
        }
        levels += Self.extensionRatios.map {
            Level(id: "\(Self.percent($0)) extension", price: projection($0))
        }
        // Downtrend extensions can fall below zero when the range is wide.
        self.levels = levels
            .filter { Self.cents($0.price) > 0 }
            .sorted { $0.price > $1.price }
    }
    
    func levelsAbove(_ averagePrice: Double) -> [Level] {
        levels.filter { Self.cents($0.price) > Self.cents(averagePrice) }
    }
    
    func levelsBelow(_ averagePrice: Double) -> [Level] {
        levels.filter { Self.cents($0.price) < Self.cents(averagePrice) }
    }
    
    /// The two levels closest to the average price on each side.
    func suggestedSelection(averagePrice: Double) -> Set<String> {
        guard averagePrice > 0 else { return [] }
        let nearest = levelsAbove(averagePrice).suffix(2) + levelsBelow(averagePrice).prefix(2)
        return Set(nearest.map(\.id))
    }
    
    /// Turns the selected levels into a strategy, nearest target first, splitting 100% of the shares between them.
    func strategy(selection: Set<String>, averagePrice: Double) -> StrategySettings? {
        guard averagePrice > 0 else { return nil }
        let above = levelsAbove(averagePrice).reversed().filter { selection.contains($0.id) }
        let below = levelsBelow(averagePrice).filter { selection.contains($0.id) }
        let allocations = Self.evenAllocations(count: above.count + below.count)
        guard !allocations.isEmpty else { return nil }
        
        let targets = zip(above + below, allocations).map { level, allocation in
            StrategySettings.Target(
                percentage: Self.percentage(from: averagePrice, to: level.price),
                allocation: allocation
            )
        }
        return StrategySettings(
            name: "Fibonacci",
            stopLossTargets: Array(targets.dropFirst(above.count)),
            profitTakingTargets: Array(targets.prefix(above.count))
        )
    }
    
    /// Whole percentages that add up to exactly 100.
    static func evenAllocations(count: Int) -> [Double] {
        guard count > 0 else { return [] }
        return (0..<count).map { Double(100 / count + ($0 < 100 % count ? 1 : 0)) }
    }
    
    /// Distance between the prices, with just enough decimals to get back to the same price in cents.
    static func percentage(from averagePrice: Double, to price: Double) -> Double {
        let exact = abs(price / averagePrice - 1) * 100
        let sign: Double = price < averagePrice ? -1 : 1
        for decimals in 2...6 {
            let scale = pow(10, Double(decimals))
            let rounded = (exact * scale).rounded() / scale
            if cents(averagePrice * (1 + sign * rounded / 100)) == cents(price) {
                return rounded
            }
        }
        return exact
    }
    
    private static func cents(_ price: Double) -> Double {
        (price * 100).rounded()
    }
    
    private static func percent(_ ratio: Double) -> String {
        String(format: "%g%%", ratio * 100)
    }
}
