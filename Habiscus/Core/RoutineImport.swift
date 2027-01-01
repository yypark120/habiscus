import CoreGraphics
import Foundation
import Vision
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Turns pasted text or a photo of a workout plan into routines. Everything here runs on the device.
enum RoutineImport {
    struct Found: Equatable {
        var name: String
        /// 1 is Sunday, as in `Calendar`. Nil when the plan doesn't name a day.
        var weekday: Int?
        var lines: [String]
        var text: String { lines.joined(separator: "\n") }
    }
    struct Result: Equatable {
        var routines: [Found] = []
        /// Lines left out because they read like notes.
        var skipped: [String] = []
    }

    // MARK: Text

    static func read(_ text: String) -> Result {
        var out = Result(), now = Found(name: "", lines: [])
        func close() {
            // Words above the first day, like "My workout plan", are a title and not a routine.
            if out.routines.isEmpty, now.name.isEmpty, now.lines.allSatisfy({ exercise($0) == nil }) { out.skipped += now.lines } else if !now.lines.isEmpty { out.routines.append(now) }
        }
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = tidy(String(raw))
            if line.isEmpty || isColumnTitles(line) { continue }
            if let e = exercise(line) { now.lines.append(e); continue }
            if let h = heading(line) { close(); now = Found(name: h.name, weekday: h.weekday, lines: []); continue }
            if line.split(separator: " ").count <= 5, !line.hasSuffix("."), line.contains(where: \.isLetter) { now.lines.append(line) } else { out.skipped.append(line) }
        }
        if out.routines.isEmpty, !now.lines.isEmpty { out.routines.append(now) } else { close() }
        // Names have to differ, because the app finds your last routine by name.
        var used: Set<String> = []
        for i in out.routines.indices {
            let base = out.routines[i].name.isEmpty ? "Imported routine" : out.routines[i].name
            out.routines[i].name = unique(base, among: used); used.insert(out.routines[i].name)
        }
        return out
    }

    static func unique(_ name: String, among used: Set<String>) -> String {
        guard used.contains(name) else { return name }
        return (2...).lazy.map { "\(name) \($0)" }.first { !used.contains($0) }!
    }

    private static func tidy(_ s: String) -> String {
        s.replacing(#/[|\t*_#•]+/#, with: " ").replacing(#/\s+/#, with: " ").trimmingCharacters(in: .whitespaces)
            .replacing(#/^(?:[-–—]|\d{1,2}[.)])\s+/#, with: "").trimmingCharacters(in: .whitespaces)
    }

    /// "Bench press, 3 sets of 8 to 12 reps" and "Bench press 3 8-12" both become "Bench press 3x8-12".
    static func exercise(_ line: String) -> String? {
        let unit = #"(s|secs?|seconds?|mins?|minutes?)?"#
        let count = #"(\d{1,3}(?:\s*(?:-|–|to)\s*\d{1,3})?)"#
        let forms = [
            #"^(.*?)[\s:,(\-–]*\b(\d{1,2})\s*(?:sets?)?\s*[x×]\s*"# + count + #"\s*"# + unit + #"(?![a-z\d])(.*)$"#,
            #"^(.*?)[\s:,(\-–]*\b(\d{1,2})\s*sets?\s*(?:of|,|/|-|–)?\s*"# + count + #"\s*"# + unit + #"(?![a-z\d])(.*)$"#,
            #"^(.*?[a-z)])\s+(\d{1,2})\s+"# + count + #"\s*"# + unit + #"(?![a-z\d])(.*)$"#,
        ]
        for f in forms {
            guard let m = try? Regex(f).ignoresCase().wholeMatch(in: line) else { continue }
            func part(_ i: Int) -> String { m[i].substring.map { $0.trimmingCharacters(in: .whitespaces) } ?? "" }
            guard part(1).contains(where: \.isLetter), let sets = Int(part(2)), (1...12).contains(sets) else { continue }
            let reps = part(3).replacing(#/\s*(?:-|–|to)\s*/#, with: "-")
            let fail = part(5).lowercased().contains("fail") || part(5).hasPrefix("-F") ? "-F" : ""
            return "\(part(1)) \(sets)x\(reps)\(part(4).lowercased())\(fail)"
        }
        // "Treadmill, 20 min"
        if line.contains(#/[A-Za-z].*?\d+\s*(?:s|secs?|seconds?|mins?|minutes?)\b/#.ignoresCase()), line.split(separator: " ").count <= 8 { return line }
        return nil
    }

    /// "Bench press 10" has one number where a plan usually has two, so one was probably misread.
    static func missingSets(_ line: String) -> Bool { line.wholeMatch(of: #/.*[A-Za-z)]\s+\d{1,3}(?:-\d{1,3})?/#) != nil && exercise(line) == nil }

    private static let days = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    private static let titleWords: Set<String> = ["upper", "lower", "body", "push", "pull", "leg", "legs", "full", "core", "abs", "arms", "chest", "back", "shoulders", "glutes", "biceps",
        "triceps", "cardio", "strength", "day", "workout", "session", "routine", "plan", "week", "split", "program", "and", "a", "b", "c", "d", "e"]

    private static func words(_ s: String) -> [String] { s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }

    private static func isColumnTitles(_ line: String) -> Bool {
        let w = words(line)
        return !w.isEmpty && w.allSatisfy { ["exercise", "exercises", "movement", "set", "sets", "rep", "reps", "weight", "rest", "notes", "time", "load"].contains($0) }
    }

    /// "Monday: Push", "Day 2" and "Upper A" start a new routine.
    private static func heading(_ line: String) -> (name: String, weekday: Int?)? {
        var w = words(line)
        guard !w.isEmpty, w.count <= 7 else { return nil }
        let day = days.firstIndex { $0 == w[0] || (w[0].count >= 3 && w[0].count <= 5 && $0.hasPrefix(w[0])) }
        if day != nil { w.removeFirst() }
        let titled = w.allSatisfy { titleWords.contains($0) || ($0.count == 1 && $0.first!.isNumber) }
        guard day != nil || titled || line.hasSuffix(":") else { return nil }
        var name = line
        if day != nil { name = name.replacing(#/^\w+[\s:,.\-–—(]*/#, with: "") }
        name = name.trimmingCharacters(in: .init(charactersIn: " :-–—()"))
        return (name.isEmpty ? day.map { days[$0].capitalized } ?? "" : name, day.map { $0 + 1 })
    }

    /// Weekdays for the routines: the plan's own if it names them all, otherwise spread over the week.
    static func schedule(_ found: [Found], ids: [UUID]) -> [UUID?] {
        var week = [UUID?](repeating: nil, count: 7)
        let named = found.compactMap(\.weekday)
        let spread = [[], [2], [2, 5], [2, 4, 6], [2, 3, 5, 6], [2, 3, 4, 5, 6], [2, 3, 4, 5, 6, 7], [2, 3, 4, 5, 6, 7, 1]][min(found.count, 7)]
        let use = named.count == found.count && Set(named).count == named.count ? named : spread
        for (d, id) in zip(use, ids) { week[d - 1] = id }
        return week
    }

    // MARK: Photo

    struct Cell { var text: String; var box: CGRect }

    /// Reads the words in a photo with Apple's on-device text recognition. One pass often misses a lone digit in a
    /// table, so this reads it at two sizes and as a document, and keeps anything an earlier pass didn't see.
    static func text(in image: CGImage) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let big = enlarged(image)
            var cells = try lines(in: image)
            func add(_ more: [Cell]) { cells += more.filter { m in !cells.contains { $0.box.insetBy(dx: -0.005, dy: 0).intersects(m.box) } } }
            if big.width != image.width { add(try lines(in: big)) }
            if #available(iOS 26.0, macOS 26.0, *), let pages = try? await RecognizeDocumentsRequest().perform(on: big) {
                add(pages.flatMap { $0.document.text.lines.map { Cell(text: $0.transcript, box: $0.boundingRegion.boundingBox.cgRect) } })
            }
            return layout(cells)
        }.value
    }

    private static func lines(in image: CGImage) throws -> [Cell] {
        let ask = VNRecognizeTextRequest()
        ask.recognitionLevel = .accurate
        // Correction turns "3x10" into words.
        ask.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([ask])
        return (ask.results ?? []).compactMap { o in o.topCandidates(1).first.map { Cell(text: $0.string, box: o.boundingBox) } }
    }

    private static func enlarged(_ image: CGImage) -> CGImage {
        let side = CGFloat(max(image.width, image.height)), k = min(2, 3000 / side)
        guard k > 1, let c = CGContext(data: nil, width: Int(CGFloat(image.width) * k), height: Int(CGFloat(image.height) * k), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return image }
        c.interpolationQuality = .high
        c.draw(image, in: .init(x: 0, y: 0, width: c.width, height: c.height))
        return c.makeImage() ?? image
    }

    /// Puts cells back into lines. Boxes measure from the bottom left, 0 to 1. A table's cells join into one
    /// line, while plans printed side by side are read one column at a time.
    static func layout(_ cells: [Cell]) -> String {
        func rows(_ cells: [Cell]) -> [[Cell]] {
            var out: [[Cell]] = []
            for c in cells.sorted(by: { $0.box.midY > $1.box.midY }) {
                if let first = out.last?.first, abs(first.box.midY - c.box.midY) < min(first.box.height, c.box.height) * 0.6 { out[out.count - 1].append(c) } else { out.append([c]) }
            }
            return out.map { $0.sorted { $0.box.minX < $1.box.minX } }
        }
        let side = rows(cells).map { $0.filter { exercise(tidy($0.text)) != nil } }.filter { $0.count > 1 }
        var starts: [CGFloat] = []
        if side.count > 1 {
            for x in side.flatMap({ $0 }).map(\.box.minX).sorted() where starts.isEmpty || x - starts.last! > 0.12 { starts.append(x) }
        }
        let columns = starts.count < 2 ? [cells] : starts.indices.map { i in
            cells.filter { c in (starts.lastIndex { $0 <= c.box.minX + 0.05 } ?? 0) == i }
        }
        return columns.map { rows($0).map { $0.map(\.text).joined(separator: " ") }.joined(separator: "\n") }.joined(separator: "\n")
    }
}

#if canImport(FoundationModels)
/// Rewrites a messy plan as one exercise per line with Apple's on-device model.
@available(iOS 26.0, macOS 26.0, *)
enum RoutineTidy {
    @Generable struct Plan { @Guide(description: "Each separate workout in the plan", .maximumCount(7)) var workouts: [Workout] }
    @Generable struct Workout {
        @Guide(description: "The workout's title exactly as written, with its weekday if it has one") var title: String
        @Guide(.maximumCount(16)) var exercises: [Exercise]
    }
    @Generable struct Exercise {
        @Guide(description: "Exercise name exactly as written, without numbers") var name: String
        @Guide(description: "Number of sets, or 0 if not written", .range(0...12)) var sets: Int
        @Guide(description: "Reps or time as written, like '8-12', '30s' or '20 min'. Empty if not written.") var reps: String
    }

    static var ready: Bool { SystemLanguageModel.default.isAvailable }

    static func tidy(_ text: String) async throws -> String {
        let session = LanguageModelSession(instructions: "You copy workout plans into a clean list. Use only exercises and numbers that are in the text. Never add, suggest or change any. Leave out notes and advice.")
        let plan = try await session.respond(to: text, generating: Plan.self, options: .init(samplingMode: .greedy)).content
        return check(plan.workouts.map { w in (w.title, w.exercises.map { ($0.name, $0.sets, $0.reps) }) }, against: text)
    }

    /// Drops anything the model wrote that isn't in the original.
    static func check(_ workouts: [(title: String, exercises: [(name: String, sets: Int, reps: String)])], against text: String) -> String {
        func words(_ s: String) -> [String] { s.lowercased().split { !$0.isLetter }.map(String.init) }
        func numbers(_ s: String) -> [String] { s.split { !$0.isNumber }.map(String.init) }
        let real = Set(words(text)), digits = Set(numbers(text))
        func known(_ s: String) -> Bool { let w = words(s); return !w.isEmpty && w.allSatisfy(real.contains) }
        return workouts.map { w in
            let lines = w.exercises.filter { known($0.name) }.map { e -> String in
                guard numbers(e.reps).allSatisfy(digits.contains), !numbers(e.reps).isEmpty else { return e.name }
                return e.sets > 0 && digits.contains(String(e.sets)) ? "\(e.name) \(e.sets)x\(e.reps)" : "\(e.name) \(e.reps)"
            }
            return ((known(w.title) ? ["\(w.title):"] : []) + lines).joined(separator: "\n")
        }.joined(separator: "\n\n")
    }
}
#endif
