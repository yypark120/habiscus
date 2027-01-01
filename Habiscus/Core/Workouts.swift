import Foundation

struct LibraryExercise {
    var name: String
    var focus: Focus
    /// Exercises sharing a slot do the same job, so one is picked per slot.
    var slot: Int
    var needs: Equipment
    var sets: Int
    var reps: String
    var cue: String
}

enum WorkoutPicker {
    /// A finished main workout from an earlier day.
    struct Past { var daysAgo: Int; var plan: WorkoutPlan }

    /// Every kind the app can pick.
    static let choices: [Focus] = [.fullBody, .push, .pull, .legs, .cardio, .core, .mobility]

    /// Ranked choices for the main workout. Index 0 is the pick; "Something else" steps through the rest.
    /// Rules: never the same strength focus as the last two days, no more than two strength days in a row,
    /// at most four in any seven days, and the second choice always has a different feel from the first.
    static func rankedFocuses(history: [Past]) -> [Focus] {
        let recent = history.filter { $0.daysAgo >= 1 }
        func last(_ f: Focus) -> Int { recent.filter { $0.plan.focus.covers(f) }.map(\.daysAgo).min() ?? 99 }
        let strengthDays = Set(recent.filter { $0.plan.focus.isStrength }.map(\.daysAgo))
        let needsEasyDay = (strengthDays.contains(1) && strengthDays.contains(2))
            || strengthDays.filter { $0 <= 6 }.count >= 4

        let order: [Focus] = [.fullBody, .push, .legs, .pull]
        var strength = order.filter { last($0) > 2 }
        // Full body overlaps everything, so it needs a rest day before it.
        if strengthDays.contains(1) { strength.removeAll { $0 == .fullBody } }
        if last(.fullBody) == 1 { strength = [] }
        strength = strength.enumerated().sorted { (last($0.element), -$0.offset) > (last($1.element), -$1.offset) }.map(\.element)
        let easy = ([.cardio, .mobility, .core] as [Focus]).enumerated()
            .sorted { (last($0.element), -$0.offset) > (last($1.element), -$1.offset) }.map(\.element)

        var out: [Focus] = []
        var a = needsEasyDay || strength.isEmpty ? easy : strength
        var b = needsEasyDay || strength.isEmpty ? [] : easy
        while !a.isEmpty || !b.isEmpty {
            if !a.isEmpty { out.append(a.removeFirst()) }
            if !b.isEmpty { out.append(b.removeFirst()) }
        }
        return out
    }

    /// `easyFirst` puts cardio, mobility and core ahead of strength, for days around your own routines.
    static func main(history: [Past], variant: Int, equipment: Equipment, easyFirst: Bool = false, skip: [Focus] = [], avoid: [String] = []) -> WorkoutPlan {
        let ranked = rankedFocuses(history: history), kept = ranked.filter { !skip.contains($0) }
        // If resting one kind leaves nothing you want, fall back to any kind you do want.
        var focuses = kept.isEmpty ? choices.filter { !skip.contains($0) } : kept
        if focuses.isEmpty { focuses = ranked }
        if easyFirst { focuses = focuses.filter { !$0.isStrength } + focuses.filter(\.isStrength) }
        let focus = focuses[variant % focuses.count]
        // Going around the list again picks different exercises for the same focus.
        return build(focus, history: history, equipment: equipment, shift: variant / focuses.count, avoid: avoid)
    }

    static func build(_ focus: Focus, history: [Past], equipment: Equipment, shift: Int, avoid: [String] = []) -> WorkoutPlan {
        let pool = library.filter { e in e.focus == focus && e.needs.rawValue <= equipment.rawValue && !avoid.contains { !$0.isEmpty && e.name.localizedCaseInsensitiveContains($0) } }
        func lastUsed(_ name: String) -> Int {
            history.filter { $0.plan.exercises.contains { $0.name == name } }.map(\.daysAgo).min() ?? 99
        }
        let chosen: [PlannedExercise] = Set(pool.map(\.slot)).sorted().map { slot in
            let options = pool.filter { $0.slot == slot }.enumerated().sorted {
                let (x, y) = (lastUsed($0.element.name), lastUsed($1.element.name))
                if x != y { return x > y }
                if $0.element.needs != $1.element.needs { return $0.element.needs.rawValue > $1.element.needs.rawValue }
                return $0.offset < $1.offset
            }.map(\.element)
            let e = options[shift % options.count]
            return PlannedExercise(name: e.name, detail: e.sets > 1 ? "\(e.sets) × \(e.reps)" : e.reps, cue: e.cue, sets: e.sets)
        }
        return WorkoutPlan(title: titles[focus] ?? focus.label, focus: focus, exercises: chosen)
    }

    /// The routine after the last one finished, going around the list.
    static func next(_ routines: [Routine], history: [Past]) -> Routine? {
        let last = history.sorted { $0.daysAgo < $1.daysAgo }.lazy.compactMap { p in routines.firstIndex { $0.name == p.plan.title } }.first
        return routines.isEmpty ? nil : routines[last.map { ($0 + 1) % routines.count } ?? 0]
    }

    /// The outdoor workout you start with: some running or riding, with enough easy movement around it to fill the goal.
    static func outdoorStart(_ kind: OutdoorKind, active: Int, goal: Int, morning: Bool) -> WorkoutPlan {
        let am = morning ? "Morning " : "", title = am + (morning ? kind.rawValue : kind.rawValue.capitalized)
        if kind == .walk { return .init(title: title, focus: .outdoor, exercises: [.init(name: "Walk", detail: "\(goal) min", cue: "A pace where you can still talk.")]) }
        let rest = max(0, goal - active), before = (rest + 1) / 2, after = rest - before, easy = kind == .ride ? "Easy ride" : "Brisk walk"
        var out: [PlannedExercise] = []
        if before > 0 { out.append(.init(name: easy, detail: "\(before) min", cue: "Warm up first.")) }
        out.append(.init(name: kind == .ride ? "Ride" : "Run", detail: "\(active) min", cue: kind == .ride ? "A steady pace you can hold." : "Walking breaks are fine. Run 4 minutes, walk 1, and stretch the runs as it gets easier."))
        if after > 0 { out.append(.init(name: kind == .ride ? "Ride home" : "Walk home", detail: "\(after) min", cue: "Brings you to \(goal) minutes.")) }
        return .init(title: title, focus: .outdoor, exercises: out)
    }

    /// Stretches or trims the longest part so the whole thing takes this long.
    static func fit(_ p: WorkoutPlan, to goal: Int) -> WorkoutPlan {
        let mins = p.exercises.map { e in e.detail.wholeMatch(of: #/(\d+) min/#).flatMap { Int($0.1) } ?? 0 }
        guard let most = mins.max(), most > 0, let i = mins.firstIndex(of: most) else { return p }
        var q = p
        q.exercises[i].detail = "\(max(5, most + goal - mins.reduce(0, +))) min"
        return q
    }

    /// Walks by default. Intervals need an easy day on either side and stay off the day after legs.
    static func outdoor(history: [Past], mainHistory: [Past], variant: Int) -> WorkoutPlan {
        func last(_ t: String) -> Int { history.filter { $0.plan.title == t }.map(\.daysAgo).min() ?? 99 }
        let legsYesterday = mainHistory.contains { $0.daysAgo == 1 && [.legs, .lower, .fullBody].contains($0.plan.focus) }
        let hardYesterday = last(outdoorPlans[1].title) == 1 || last(outdoorPlans[2].title) == 1
        let easyOnly = legsYesterday || hardYesterday
        let usable = outdoorPlans.enumerated().filter { !(easyOnly && [1, 2].contains($0.offset)) }
        let ranked = usable.sorted { (last($0.element.title), -$0.offset) > (last($1.element.title), -$1.offset) }.map(\.element)
        return ranked[variant % ranked.count]
    }

    /// Turns a pasted routine into exercises. Understands "Bench press 3x10", "Plank 3 x 30s", "Row – 20 min".
    static func parse(_ routine: Routine) -> WorkoutPlan {
        let sets = #/^(.*?)[\s:,\-–]*(\d+)\s*[x×X]\s*(\d+(?:\s*[-–]\s*\d+)?\s*(?:s|sec|secs|seconds|min|mins|minutes)?)\b.*$/#
        let time = #/^(.*?)[\s:,\-–]*(\d+\s*(?:s|sec|secs|seconds|min|mins|minutes))\b.*$/#
        let items = routine.text.split(whereSeparator: \.isNewline).compactMap { raw -> PlannedExercise? in
            let line = raw.trimmingCharacters(in: .whitespaces).replacing(#/^(?:[-•*]|\d+[.)])\s+/#, with: "")
            guard !line.isEmpty else { return nil }
            if let m = line.wholeMatch(of: sets), !m.1.isEmpty, let n = Int(m.2), (1...20).contains(n) {
                let hard = line.contains(#/\d\s*-\s*F\b/#) ? ", to failure" : ""
                return .init(name: String(m.1), detail: "\(n) × \(m.3)\(hard)", cue: cue(String(m.1)), sets: n)
            }
            if let m = line.wholeMatch(of: time), !m.1.isEmpty { return .init(name: String(m.1), detail: String(m.2), cue: cue(String(m.1))) }
            return .init(name: line, detail: "")
        }
        let f = focus(of: routine.name)
        return WorkoutPlan(title: routine.name, focus: f, exercises: items)
    }

    /// A routine named for what it trains counts as that kind of day.
    static func focus(of name: String) -> Focus {
        let n = name.lowercased()
        let words: [(String, Focus)] = [("upper", .upper), ("lower", .lower), ("leg", .legs), ("push", .push), ("pull", .pull), ("full", .fullBody), ("cardio", .cardio), ("stretch", .mobility), ("core", .core)]
        return words.first { n.contains($0.0) }?.1 ?? .custom
    }

    private static func cue(_ name: String) -> String {
        cues[name.lowercased()] ?? library.first { $0.name.lowercased() == name.lowercased() }?.cue ?? ""
    }
    private static let cues: [String: String] = [
        "warm-up": "Easy bike or walk, then a light first set of the first lift.",
        "easy bike or incline walk": "Fills the rest of your time. Keep a pace where you can talk.",
        "dumbbell bench press": "Feet flat, shoulder blades pulled back, elbows about 45°.",
        "incline dumbbell press": "Bench at about 30°.",
        "tricep pushdown": "Elbows pinned to your sides.",
        "tricep extension": "Keep your ribs down and your elbows still.",
        "twist bar curl": "Elbows stay still, no swinging.",
        "lat raise": "Light weight, lift to shoulder height.",
        "dumbbell rear-delt fly": "Hinge forward, light weight.",
        "side plank": "Each side. Knees down if your hips drop. Add 5 seconds when it feels easy.",
        "hamstring curl": "Slow on the way back.",
        "reverse lunge": "Each leg. Hold a rail if you wobble.",
        "calf raise": "Full stretch at the bottom, pause at the top.",
    ]

    static let titles: [Focus: String] = [
        .push: "Chest and shoulders", .pull: "Back and arms", .legs: "Legs and hips", .fullBody: "Full body",
        .core: "Core and carries", .cardio: "Easy cardio", .mobility: "Stretch and recover",
    ]

    static let outdoorPlans: [WorkoutPlan] = [
        plan("Brisk walk", [("Easy start", "5 min"), ("Brisk pace", "35 min"), ("Slow finish", "5 min")]),
        plan("Hill walk", [("Flat warm-up", "10 min"), ("Uphill brisk, downhill easy", "28 min"), ("Flat cool-down", "7 min")]),
        plan("Walk and jog", [("Walk", "10 min"), ("Jog 1 min, walk 2 min", "27 min"), ("Walk", "8 min")]),
        plan("Easy wander", [("Walk at any pace", "45 min")]),
    ]
    private static func plan(_ t: String, _ e: [(String, String)]) -> WorkoutPlan {
        .init(title: t, focus: .outdoor, exercises: e.map { .init(name: $0.0, detail: $0.1) })
    }

    private static func x(_ f: Focus, _ slot: Int, _ n: Equipment, _ name: String, _ sets: Int, _ reps: String, _ cue: String) -> LibraryExercise {
        .init(name: name, focus: f, slot: slot, needs: n, sets: sets, reps: reps, cue: cue)
    }

    static let library: [LibraryExercise] = [
        // Push
        x(.push, 0, .bodyweight, "Arm circles and wall slides", 1, "5 min", "Warm up until your shoulders feel loose."),
        x(.push, 1, .gym, "Machine chest press", 3, "10", "Handles level with mid-chest."),
        x(.push, 1, .gym, "Barbell bench press", 3, "8", "Feet flat, shoulder blades pulled back. Use a spotter or safeties."),
        x(.push, 1, .dumbbells, "Dumbbell floor press", 3, "10", "Elbows about 45° from your sides."),
        x(.push, 1, .bodyweight, "Incline push-up", 3, "8–12", "Hands on a bench or counter. Lower is harder."),
        x(.push, 1, .bodyweight, "Knee push-up", 3, "8–12", "Straight line from knees to head."),
        x(.push, 2, .dumbbells, "Seated dumbbell shoulder press", 3, "10", "Ribs down, don't arch."),
        x(.push, 2, .gym, "Machine shoulder press", 3, "10", "Stop just short of locking out."),
        x(.push, 2, .bodyweight, "Pike hold", 3, "20 s", "Hips high, push the floor away."),
        x(.push, 2, .bodyweight, "Wall push-up, slow", 3, "12", "Three seconds down, one up."),
        x(.push, 3, .gym, "Cable fly", 3, "12", "Slight bend in the elbows throughout."),
        x(.push, 3, .dumbbells, "Lateral raise", 3, "12", "Light weight, lift to shoulder height."),
        x(.push, 3, .bodyweight, "Plank shoulder taps", 3, "16", "Widen your feet to keep hips still."),
        x(.push, 4, .gym, "Rope triceps pushdown", 3, "12", "Elbows pinned to your sides."),
        x(.push, 4, .dumbbells, "Overhead triceps extension", 3, "12", "One dumbbell, both hands."),
        x(.push, 4, .bodyweight, "Close-hand incline push-up", 3, "10", "Elbows brush your ribs."),
        x(.push, 5, .bodyweight, "Chest and shoulder stretch", 1, "5 min", "Doorway stretch, 30 seconds a side."),
        // Pull
        x(.pull, 0, .bodyweight, "Cat-cow and band pull-aparts", 1, "5 min", "No band? Squeeze your shoulder blades together."),
        x(.pull, 1, .gym, "Lat pulldown", 3, "10", "Pull to your collarbone, chest tall."),
        x(.pull, 1, .gym, "Assisted pull-up", 3, "8", "Enough help to control the way down."),
        x(.pull, 1, .dumbbells, "Dumbbell pullover", 3, "10", "Keep your lower back on the floor."),
        x(.pull, 1, .bodyweight, "Prone Y-T-W raise", 3, "8", "Face down, thumbs up, move slowly."),
        x(.pull, 2, .gym, "Seated cable row", 3, "10", "Squeeze for a second at the end."),
        x(.pull, 2, .dumbbells, "One-arm dumbbell row", 3, "10 per side", "Pull toward your hip."),
        x(.pull, 2, .bodyweight, "Towel row, doorframe", 3, "12", "Lean back from a sturdy frame."),
        x(.pull, 3, .gym, "Face pull", 3, "15", "Pull toward your forehead, elbows high."),
        x(.pull, 3, .dumbbells, "Rear delt fly", 3, "12", "Hinge forward, light weight."),
        x(.pull, 3, .bodyweight, "Superman hold", 3, "20 s", "Reach long rather than high."),
        x(.pull, 4, .dumbbells, "Hammer curl", 3, "10", "No swinging."),
        x(.pull, 4, .gym, "Cable curl", 3, "12", "Elbows stay still."),
        x(.pull, 4, .bodyweight, "Reverse plank", 3, "20 s", "Squeeze your glutes."),
        x(.pull, 5, .bodyweight, "Lat and upper-back stretch", 1, "5 min", "Child's pose, reaching to each side."),
        // Legs
        x(.legs, 0, .bodyweight, "Leg swings and hip circles", 1, "5 min", "Hold something for balance."),
        x(.legs, 1, .gym, "Leg press", 3, "10", "Feet shoulder width, don't lock your knees."),
        x(.legs, 1, .dumbbells, "Goblet squat", 3, "10", "Elbows inside your knees at the bottom."),
        x(.legs, 1, .bodyweight, "Squat to chair", 3, "12", "Touch the seat, then stand."),
        x(.legs, 1, .bodyweight, "Wall sit", 3, "30 s", "Slide higher if your knees complain."),
        x(.legs, 2, .dumbbells, "Dumbbell Romanian deadlift", 3, "10", "Push your hips back, flat back."),
        x(.legs, 2, .gym, "Seated leg curl", 3, "12", "Slow on the way back."),
        x(.legs, 2, .bodyweight, "Glute bridge", 3, "15", "Pause at the top."),
        x(.legs, 3, .dumbbells, "Dumbbell step-up", 3, "8 per side", "Low step, whole foot on it."),
        x(.legs, 3, .gym, "Cable hip abduction", 3, "12 per side", "Stand tall, small range."),
        x(.legs, 3, .bodyweight, "Reverse lunge, supported", 3, "8 per side", "Hold a wall for balance."),
        x(.legs, 4, .gym, "Calf raise machine", 3, "15", "Full stretch at the bottom."),
        x(.legs, 4, .bodyweight, "Standing calf raise", 3, "15", "Two seconds up, two down."),
        x(.legs, 5, .bodyweight, "Hip and hamstring stretch", 1, "5 min", "30 seconds a side."),
        // Full body
        x(.fullBody, 0, .bodyweight, "March in place and arm swings", 1, "5 min", "Get warm before you lift."),
        x(.fullBody, 1, .dumbbells, "Goblet squat", 3, "10", "Elbows inside your knees at the bottom."),
        x(.fullBody, 1, .gym, "Leg press", 3, "10", "Feet shoulder width, don't lock your knees."),
        x(.fullBody, 1, .bodyweight, "Squat to chair", 3, "12", "Touch the seat, then stand."),
        x(.fullBody, 2, .gym, "Machine chest press", 3, "10", "Handles level with mid-chest."),
        x(.fullBody, 2, .dumbbells, "Dumbbell floor press", 3, "10", "Elbows about 45° from your sides."),
        x(.fullBody, 2, .bodyweight, "Incline push-up", 3, "8–12", "Hands on a bench or counter."),
        x(.fullBody, 3, .gym, "Seated cable row", 3, "10", "Squeeze for a second at the end."),
        x(.fullBody, 3, .dumbbells, "One-arm dumbbell row", 3, "10 per side", "Pull toward your hip."),
        x(.fullBody, 3, .bodyweight, "Towel row, doorframe", 3, "12", "Lean back from a sturdy frame."),
        x(.fullBody, 4, .dumbbells, "Dumbbell Romanian deadlift", 3, "10", "Push your hips back, flat back."),
        x(.fullBody, 4, .bodyweight, "Glute bridge", 3, "15", "Pause at the top."),
        x(.fullBody, 5, .bodyweight, "Full-body stretch", 1, "5 min", "Hips, chest, back."),
        // Core
        x(.core, 0, .bodyweight, "Easy march and torso turns", 1, "5 min", "Loosen up first."),
        x(.core, 1, .bodyweight, "Dead bug", 3, "8 per side", "Lower back stays on the floor."),
        x(.core, 1, .bodyweight, "Bird dog", 3, "8 per side", "Reach long, hips level."),
        x(.core, 2, .bodyweight, "Plank", 3, "20–40 s", "Drop to your knees if your back sags."),
        x(.core, 2, .bodyweight, "Side plank, knees down", 3, "20 s per side", "Straight line from knee to shoulder."),
        x(.core, 3, .gym, "Pallof press", 3, "10 per side", "Don't let the cable turn you."),
        x(.core, 3, .dumbbells, "Farmer carry", 4, "40 s", "Tall posture, heavy but steady."),
        x(.core, 3, .bodyweight, "Slow mountain climber", 3, "16", "Step, don't jump."),
        x(.core, 4, .bodyweight, "Easy bike, march or walk", 1, "15 min", "Comfortable pace."),
        x(.core, 5, .bodyweight, "Lower-back stretch", 1, "5 min", "Knees to chest, then side to side."),
        // Cardio
        x(.cardio, 0, .bodyweight, "Gentle warm-up", 1, "5 min", "Start slower than you want to."),
        x(.cardio, 1, .gym, "Stationary bike", 1, "35 min", "Light resistance, steady pace."),
        x(.cardio, 1, .gym, "Elliptical", 1, "35 min", "Easy on knees and ankles."),
        x(.cardio, 1, .gym, "Incline treadmill walk", 1, "35 min", "Try 4–6% and don't hold the rails."),
        x(.cardio, 1, .gym, "Swim or pool walk", 1, "35 min", "Rest at the wall as needed."),
        x(.cardio, 1, .bodyweight, "Low-impact cardio video", 1, "35 min", "Pick one marked no-jump."),
        x(.cardio, 1, .bodyweight, "Dance to a playlist", 1, "35 min", "Keep moving between songs."),
        x(.cardio, 2, .bodyweight, "Calf and quad stretch", 1, "5 min", "30 seconds a side."),
        // Mobility
        x(.mobility, 0, .bodyweight, "Breathing on your back", 1, "5 min", "In for four, out for six."),
        x(.mobility, 1, .bodyweight, "Gentle yoga video", 1, "30 min", "Anything labeled beginner or restorative."),
        x(.mobility, 1, .bodyweight, "Hip, back and shoulder stretches", 1, "30 min", "A minute each, two rounds."),
        x(.mobility, 1, .gym, "Foam roll and stretch", 1, "30 min", "Calves, quads, upper back. Not the lower back."),
        x(.mobility, 2, .bodyweight, "Slow walk around the room", 1, "10 min", "Finish loose."),
    ]
}

extension Routine {
    /// A common beginner plan: the whole body three times a week, with a warm-up and easy cardio so each one fills 45 minutes.
    static let fullBody: [Routine] = [
        .init(id: id(5), name: "Full Body A", text: """
            Warm-up 5 min
            Goblet squat 3x10
            Machine chest press 3x10
            Seated cable row 3x10
            Glute bridge 3x12
            Plank 3x30s
            Easy bike or incline walk 10 min
            """),
        .init(id: id(6), name: "Full Body B", text: """
            Warm-up 5 min
            Leg press 3x10
            Seated dumbbell shoulder press 3x10
            Lat pulldown 3x10
            Dumbbell Romanian deadlift 3x10
            Dead bug 3x10
            Easy bike or incline walk 10 min
            """),
        .init(id: id(7), name: "Full Body C", text: """
            Warm-up 5 min
            Dumbbell step-up 3x10
            Incline dumbbell press 3x10
            One-arm dumbbell row 3x10
            Seated leg curl 3x12
            Side plank 3x20s
            Easy bike or incline walk 10 min
            """),
    ]
    /// Monday, Wednesday and Friday.
    static let fullBodyWeek: [UUID?] = [nil, id(5), nil, id(6), nil, id(7), nil]
    // Fixed, so the schedule still points at the right routine after a restart.
    private static func id(_ n: Int) -> UUID { UUID(uuidString: "75000000-0000-4000-8000-00000000000\(n)")! }
}

extension AppSettings {
    /// The outdoor workout to start with, or nil to let the app pick.
    var outdoorStart: WorkoutPlan? {
        guard morningRun else { return nil }
        if outdoorKind == .routine { return routines.first { $0.id == outdoorRoutine && !$0.text.isEmpty }.map { WorkoutPicker.parse($0) } }
        return WorkoutPicker.outdoorStart(outdoorKind, active: outdoorActive, goal: goals.length(.outdoor), morning: outdoorIsMorning)
    }
}
