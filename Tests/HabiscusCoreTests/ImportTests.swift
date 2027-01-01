import CoreText
import XCTest
@testable import HabiscusCore

final class ImportTests: XCTestCase {
    func testReadsCommonWaysToWriteSets() {
        let same = ["Bench press 3x10", "Bench press: 3 x 10 reps", "Bench press – 3 sets of 10", "Bench press 3 sets x 10", "Bench press 3 10", "Bench press (3×10)"]
        for s in same { XCTAssertEqual(RoutineImport.exercise(s), "Bench press 3x10", s) }
        XCTAssertEqual(RoutineImport.exercise("Row, 4 sets of 8 to 12 reps"), "Row 4x8-12")
        XCTAssertEqual(RoutineImport.exercise("Plank 3 x 30 sec"), "Plank 3x30sec")
        XCTAssertEqual(RoutineImport.exercise("Dips 2x15-F"), "Dips 2x15-F")
        XCTAssertEqual(RoutineImport.exercise("Treadmill 20 min"), "Treadmill 20 min")
        XCTAssertNil(RoutineImport.exercise("Rest 90 as needed"))
        XCTAssertNil(RoutineImport.exercise("Upper A"))
    }

    func testSplitsAPlanByDay() {
        let r = RoutineImport.read("""
            # My Workout Plan
            **Monday – Push**
            Exercise | Sets | Reps
            1. Bench press | 3 | 8-12
            2. Push-ups
            Rest about two minutes between sets and drink plenty of water.
            Wednesday: Pull
            - Lat pulldown 3x10
            Friday: Rest
            Sat
            Leg press 3x10
            """)
        XCTAssertEqual(r.routines.map(\.name), ["Push", "Pull", "Saturday"])
        XCTAssertEqual(r.routines.map(\.weekday), [2, 4, 7])
        XCTAssertEqual(r.routines[0].lines, ["Bench press 3x8-12", "Push-ups"])
        XCTAssertEqual(r.skipped.count, 2)
        let ids = r.routines.map { _ in UUID() }
        XCTAssertEqual(RoutineImport.schedule(r.routines, ids: ids), [nil, ids[0], nil, ids[1], nil, nil, ids[2]])
    }

    func testPlansWithoutDaysOrNames() {
        let r = RoutineImport.read("Squat 5x5\nRow 5x5")
        XCTAssertEqual(r.routines, [.init(name: "Imported routine", lines: ["Squat 5x5", "Row 5x5"])])
        let two = RoutineImport.read("Upper\nRow 3x10\nLower\nSquat 3x10\nUpper\nPress 3x10")
        XCTAssertEqual(two.routines.map(\.name), ["Upper", "Lower", "Upper 2"])
        let ids = two.routines.map { _ in UUID() }
        XCTAssertEqual(RoutineImport.schedule(two.routines, ids: ids), [nil, ids[0], nil, ids[1], nil, ids[2], nil])
        XCTAssertEqual(RoutineImport.read("").routines, [])
        XCTAssertEqual(RoutineImport.read("Push-ups\nDips").routines.first?.lines, ["Push-ups", "Dips"])
        XCTAssertTrue(RoutineImport.missingSets("Bench press 10")); XCTAssertFalse(RoutineImport.missingSets("Bench press 3x10")); XCTAssertFalse(RoutineImport.missingSets("Push-ups"))
    }

    /// Everything the importer writes has to come back out of the app's own parser.
    func testImportedLinesParse() {
        let r = RoutineImport.read("Legs\nLeg press, 3 sets of 10 to 12\nPlank 3 x 30 sec\nBike 10 min").routines[0]
        let p = WorkoutPicker.parse(.init(name: r.name, text: r.text))
        XCTAssertEqual(p.exercises.map(\.detail), ["3 × 10-12", "3 × 30sec", "10 min"]); XCTAssertEqual(p.focus, .legs)
    }

    func testReadsAPhotoOfATable() async throws {
        let text = try await RoutineImport.text(in: draw([("Monday: Upper", 60, 60), ("Exercise", 60, 130), ("Sets", 560, 130), ("Reps", 760, 130),
            ("Bench Press", 60, 200), ("3", 575, 200), ("10", 775, 200), ("Lat Pulldown", 60, 270), ("4", 575, 270), ("8-12", 775, 270)]))
        let r = RoutineImport.read(text).routines
        XCTAssertEqual(r.count, 1); XCTAssertEqual(r.first?.weekday, 2); XCTAssertEqual(r.first?.lines.count, 2, text)
        // Vision misses some lone digits. Each row has to be right or be marked for checking, never quietly wrong.
        for (line, want) in zip(r.first?.lines ?? [], ["Bench Press 3x10", "Lat Pulldown 4x8-12"]) { XCTAssertTrue(line == want || RoutineImport.missingSets(line), line) }
    }

    func testReadsPlansSideBySide() async throws {
        let text = try await RoutineImport.text(in: draw([("Upper A", 60, 60), ("Lower A", 620, 60), ("Bench Press 3x10", 60, 140), ("Leg Press 3x10", 620, 140),
            ("Cable Row 3x12", 60, 220), ("Calf Raise 2x15", 620, 220)]))
        let r = RoutineImport.read(text).routines
        XCTAssertEqual(r.map(\.name), ["Upper A", "Lower A"], text)
        XCTAssertEqual(r.map(\.lines), [["Bench Press 3x10", "Cable Row 3x12"], ["Leg Press 3x10", "Calf Raise 2x15"]], text)
    }

    @available(macOS 26.0, *)
    func testTidyKeepsOnlyWhatWasWritten() {
        let out = RoutineTidy.check([("Push day", [("Bench press", 3, "10"), ("Burpees", 3, "10"), ("Dips", 9, "12")])], against: "push day: bench press for 3 rounds of 10, then dips")
        XCTAssertEqual(out, "Push day:\nBench press 3x10\nDips")
    }

    private func draw(_ items: [(String, CGFloat, CGFloat)]) -> CGImage {
        let c = CGContext(data: nil, width: 1100, height: 400, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.setFillColor(.init(red: 1, green: 1, blue: 1, alpha: 1)); c.fill(.init(x: 0, y: 0, width: 1100, height: 400))
        for (s, x, y) in items {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.init(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 36, nil)]))
            c.textPosition = .init(x: x, y: 400 - y); CTLineDraw(line, c)
        }
        return c.makeImage()!
    }
}
