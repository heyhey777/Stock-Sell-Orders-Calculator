//
//  Stock_Sell_Orders_CalculatorTests.swift
//  Stock Sell Orders CalculatorTests
//
//  Created by Kate on 28/09/2024.
//

import XCTest
@testable import Stock_Sell_Orders_Calculator

final class Stock_Sell_Orders_CalculatorTests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testExample() throws {
        // This is an example of a functional test case.
        // Use XCTAssert and related functions to verify your tests produce the correct results.
        // Any test you write for XCTest can be annotated as throws and async.
        // Mark your test throws to produce an unexpected failure when your test encounters an uncaught error.
        // Mark your test async to allow awaiting for asynchronous code to complete. Check the results with assertions afterwards.
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        measure {
            // Put the code you want to measure the time of here.
        }
    }

    // MARK: - Fibonacci levels

    private func price(_ id: String, in fibonacci: FibonacciLevels) throws -> Double {
        try XCTUnwrap(fibonacci.levels.first { $0.id == id }).price
    }

    func testUptrendLevels() throws {
        let fibonacci = try XCTUnwrap(FibonacciLevels(low: 100, high: 200, trend: .up))
        XCTAssertEqual(try price("23.6% retracement", in: fibonacci), 176.4, accuracy: 0.001)
        XCTAssertEqual(try price("61.8% retracement", in: fibonacci), 138.2, accuracy: 0.001)
        XCTAssertEqual(try price("127.2% extension", in: fibonacci), 227.2, accuracy: 0.001)
        XCTAssertEqual(try price("261.8% extension", in: fibonacci), 361.8, accuracy: 0.001)
        XCTAssertEqual(fibonacci.levels.count, 10)
    }

    func testDowntrendLevelsDropNegativePrices() throws {
        let fibonacci = try XCTUnwrap(FibonacciLevels(low: 100, high: 200, trend: .down))
        XCTAssertEqual(try price("23.6% retracement", in: fibonacci), 123.6, accuracy: 0.001)
        XCTAssertEqual(try price("161.8% extension", in: fibonacci), 38.2, accuracy: 0.001)
        XCTAssertFalse(fibonacci.levels.contains { $0.id == "261.8% extension" })
    }

    func testInvalidRangeHasNoLevels() {
        XCTAssertNil(FibonacciLevels(low: 200, high: 100, trend: .up))
        XCTAssertNil(FibonacciLevels(low: 100, high: 100, trend: .up))
        XCTAssertNil(FibonacciLevels(low: 0, high: 100, trend: .up))
    }

    func testSuggestedStrategyUsesNearestLevels() throws {
        let fibonacci = try XCTUnwrap(FibonacciLevels(low: 100, high: 200, trend: .up))
        let selection = fibonacci.suggestedSelection(averagePrice: 160)
        let strategy = try XCTUnwrap(fibonacci.strategy(selection: selection, averagePrice: 160))
        // 161.80 and 176.40 above, 150 and 138.20 below
        XCTAssertEqual(strategy.profitTakingTargets.map(\.percentage), [1.125, 10.25])
        XCTAssertEqual(strategy.stopLossTargets.map(\.percentage), [6.25, 13.625])
        XCTAssertEqual((strategy.profitTakingTargets + strategy.stopLossTargets).map(\.allocation), [25, 25, 25, 25])
    }

    func testStrategyNeedsAveragePriceAndSelection() throws {
        let fibonacci = try XCTUnwrap(FibonacciLevels(low: 100, high: 200, trend: .up))
        XCTAssertTrue(fibonacci.suggestedSelection(averagePrice: 0).isEmpty)
        XCTAssertNil(fibonacci.strategy(selection: ["52-week high"], averagePrice: 0))
        XCTAssertNil(fibonacci.strategy(selection: [], averagePrice: 160))
    }

    func testAllocationsAddUpTo100() {
        XCTAssertEqual(FibonacciLevels.evenAllocations(count: 3), [34, 33, 33])
        for count in 1...6 {
            XCTAssertEqual(FibonacciLevels.evenAllocations(count: count).reduce(0, +), 100)
        }
    }

    func testPercentageGivesBackTheSamePrice() {
        for (average, target) in [(523.47, 611.39), (523.47, 401.18), (3.21, 4.07), (4812.55, 5120.03)] {
            let percentage = FibonacciLevels.percentage(from: average, to: target)
            let result = target > average ? average * (1 + percentage / 100) : average * (1 - percentage / 100)
            XCTAssertEqual(String(format: "%.2f", result), String(format: "%.2f", target))
        }
    }

}
