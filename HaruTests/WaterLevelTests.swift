import XCTest
@testable import Haru

/// The water surface sits where the droplet holds the right volume, however the phone is turned.
final class WaterLevelTests: XCTestCase {
    func testLevelRisesWithFillAndStaysInsideTheVessel() {
        let bottom = Drop.center - Drop.belly * Drop.inner, top = Drop.center + Drop.rise * Drop.inner
        var last = -Double.infinity
        for i in 0...20 {
            let level = FluidSim.level(Double(i) / 20)
            XCTAssertGreaterThanOrEqual(level, last)
            XCTAssertGreaterThan(level, bottom)
            XCTAssertLessThan(level, top)
            last = level
        }
    }

    func testHalfTheVolumeSitsBelowTheMiddleOfTheDroplet() {
        // The belly holds most of the water, so half full is well under half the height.
        let bottom = Drop.center - Drop.belly * Drop.inner, top = Drop.center + Drop.rise * Drop.inner
        XCTAssertLessThan(FluidSim.level(0.5), (bottom + top) / 2)
    }

    func testUpsideDownTheWaterRunsIntoTheTip() {
        // Upside down, `up` points at the belly, so the surface is measured from the tip: the same
        // water reaches much further from the tip than it does from the belly's floor.
        let tip = Drop.center + Drop.rise * Drop.inner, floor = Drop.center - Drop.belly * Drop.inner
        let depthUpright = FluidSim.level(0.3) - floor
        let depthFlipped = FluidSim.level(0.3, upY: -1) + tip
        XCTAssertGreaterThan(depthFlipped, depthUpright * 1.5)
    }

    func testTurningOverMovesTheLevelSmoothly() {
        var last = FluidSim.level(0.4, upY: 1)
        for i in 1...100 {
            let level = FluidSim.level(0.4, upY: cos(Double(i) / 100 * .pi))
            XCTAssertLessThan(abs(level - last), 0.08)
            last = level
        }
    }
}
