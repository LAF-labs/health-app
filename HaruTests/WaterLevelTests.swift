import XCTest
@testable import Haru

/// The water surface sits where the droplet holds the right volume, however the phone is turned.
final class WaterLevelTests: XCTestCase {
    func testLevelRisesWithFillAndStaysInsideTheVessel() {
        let bottom = Drop.bottom, top = Drop.top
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
        let bottom = Drop.bottom, top = Drop.top
        XCTAssertLessThan(FluidSim.level(0.5), (bottom + top) / 2)
    }

    func testUpsideDownTheWaterRunsIntoTheTip() {
        // Upside down, `up` points at the belly, so the surface is measured from the tip: the same
        // water reaches much further from the tip than it does from the belly's floor.
        let tip = Drop.top, floor = Drop.bottom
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

    /// The watch stops redrawing water that lies still, so it must notice both the rest and its end.
    func testWaterComesToRestAndWakesAgain() {
        let sim = FluidSim(fill: 0.4)
        var time = 1000.0
        func run(_ seconds: Double, tilt: Double) {
            for _ in 0..<Int(seconds * 30) {
                time += 1.0 / 30
                _ = sim.step(at: time, pull: (sin(tilt), -cos(tilt)), lean: nil)
            }
        }
        run(10, tilt: 0)
        XCTAssertTrue(sim.calm)
        run(0.1, tilt: 0.3)
        XCTAssertFalse(sim.calm, "a turn of the wrist")
        run(10, tilt: 0.3)
        XCTAssertTrue(sim.calm)
        sim.setFill(0.6)
        run(0.1, tilt: 0.3)
        XCTAssertFalse(sim.calm, "a glass poured in")
        run(10, tilt: 0.3)
        XCTAssertTrue(sim.calm)
        XCTAssertEqual(sim.fill, 0.6, accuracy: 0.002)
    }

    /// The iPhone halves its frames once the water is quiet, and must be back at full speed for a touch.
    func testQuietComesAfterTheRingsAndEndsWithATouch() {
        let sim = FluidSim(fill: 0.4)
        var time = 1000.0
        func run(_ seconds: Double, lean: Double = 0) {
            for _ in 0..<Int(seconds * 60) {
                time += 1.0 / 60
                _ = sim.step(at: time, pull: (0, -1), lean: lean)
            }
        }
        run(1)
        XCTAssertFalse(sim.quiet, "just appeared")
        run(10)
        XCTAssertTrue(sim.quiet)
        sim.touch(x: 0, y: 0, began: true)
        sim.release()
        XCTAssertFalse(sim.quiet, "rings run across the water")
        run(12)
        XCTAssertTrue(sim.quiet)
        run(0.1, lean: 0.4)
        XCTAssertFalse(sim.quiet, "tipped away from the eye")
        run(12, lean: 0.4)
        XCTAssertTrue(sim.quiet)
    }
}
