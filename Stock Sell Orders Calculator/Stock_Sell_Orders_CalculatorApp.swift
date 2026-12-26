import SwiftUI

@main
struct Stock_Sell_Orders_CalculatorApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var strategySettingsManager = StrategySettingsManager()
    @StateObject private var store = Store()
    
    var body: some Scene {
        WindowGroup {
            ContentView(strategySettingsManager: strategySettingsManager)
                .checkLaunchAge()
                                .background(Color.appBackground)
                                .environmentObject(store)
        }
    }
}

class AppState: ObservableObject {
    @Published var isFirstLaunch: Bool
    @Published var stock: Stock
    
    init() {
        self.isFirstLaunch = UserDefaults.standard.bool(forKey: "hasLaunchedBefore") == false
        self.stock = Stock(name: "", averagePrice: 0.0, sharesAmount: 0)
        
        if isFirstLaunch {
            UserDefaults.standard.set(true, forKey: "hasLaunchedBefore")
        }
    }
}

import DeclaredAgeRange
import os

// Session-only. Keep the signal out of analytics, logs, backups and ad requests.
@MainActor
enum LaunchAge {
    nonisolated enum Status: Sendable { case unknown, notRequired, under13, teen, adult }
    private nonisolated static let state = OSAllocatedUnfairLock(initialState: Status.unknown)
    nonisolated static var permitsAdSetup: Bool {
        state.withLock { $0 == .adult || $0 == .notRequired }
    }
    private static var status: Status {
        get { state.withLock { $0 } }
        set { state.withLock { $0 = newValue } }
    }
    private static var started = false
    private static var retryAvailable = true

    @available(iOS 26.2, *)
    private static func isTemporary(_ error: Error) -> Bool {
        if let urlError = error as? URLError {
            return [.notConnectedToInternet, .timedOut, .networkConnectionLost,
                    .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed].contains(urlError.code)
        }
        guard let serviceError = error as? AgeRangeService.Error else { return false }
        if #available(iOS 27.0, *), serviceError == .network { return true }
        return serviceError == .notAvailable
    }

    @available(iOS 26.2, *)
    static func start(_ request: DeclaredAgeRangeAction, _ completion: @MainActor () -> Void) async {
        guard !started else { return }
        started = true
        do {
            let service = AgeRangeService.shared
            guard try await service.isEligibleForAgeFeatures else {
                status = .notRequired
                completion()
                return
            }
            let response = try await request(ageGates: 13, 16, 18)
            if case .sharing(let range) = response {
                if let lower = range.lowerBound, let upper = range.upperBound, upper < lower {
                    status = .unknown
                } else if let lower = range.lowerBound, lower >= 18 {
                    status = .adult
                } else if let upper = range.upperBound, upper <= 13 {
                    status = .under13
                } else if let upper = range.upperBound, upper <= 18 {
                    status = .teen
                }
            }
        } catch {
            // Allow one later activation to retry a technical failure. Never retry a refusal.
            if retryAvailable && isTemporary(error) {
                retryAvailable = false
                started = false
            }
            return
        }
        if permitsAdSetup { completion() }
    }

    static func legacy(_ completion: @MainActor () -> Void) {
        guard !started else { return }
        started = true
        status = .notRequired
        completion()
    }
}

@available(iOS 26.2, *)
private struct LaunchAgeModifier: ViewModifier {
    @Environment(\.requestAgeRange) private var request
    @Environment(\.scenePhase) private var phase
    let onPermitted: @MainActor () -> Void

    func body(content: Content) -> some View {
        content.task(id: phase) {
            guard phase == .active else { return }
            // A system sheet can itself deactivate the scene.
            Task { @MainActor in await LaunchAge.start(request, onPermitted) }
        }
    }
}

private extension View {
    @ViewBuilder
    func checkLaunchAge(onPermitted: @escaping @MainActor () -> Void = {}) -> some View {
        if #available(iOS 26.2, *) {
            modifier(LaunchAgeModifier(onPermitted: onPermitted))
        } else {
            onAppear { LaunchAge.legacy(onPermitted) }
        }
    }
}
