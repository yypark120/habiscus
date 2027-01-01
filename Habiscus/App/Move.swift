import SwiftUI

struct MoveView: View {
    @State private var peek = Peek()
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        NavigationStack {
            ScrollView {
                header
                VStack(spacing: 8) {
                    Segments("Workout", selection: $router.workout, [(TaskKind.outdoor, "Outdoor"), (.main, "Main")])
                    ZStack(alignment: .top) { WorkoutView(task: router.workout, key: store.today).id(router.workout).transition(.opacity) }
                        .animation(.smooth(duration: 0.3), value: router.workout)
                }
                .padding(.horizontal, 14).padding(.bottom, 10)
            }
            .ignoresSafeArea(edges: .top).sharpHill(168, peek: peek).background(Palette.page)
            .navigationTitle("Move").toolbarVisibility(.hidden, for: .navigationBar)
        }
    }

    /// The creature for the workout you're looking at stands in front.
    private var header: some View {
        let log = store.log(store.today)
        return HillHeader(title: "Move", cast: [TaskKind.outdoor, .main].map { t in
            .init(kind: t, awake: log.isDone(t) || log[keyPath: Store.path(t)].runningSince != nil, size: router.workout == t ? 104 : 76)
        }, peek: peek)
    }
}

struct WorkoutView: View {
    var task: TaskKind
    var key: String
    @Environment(Store.self) private var store
    @State private var finishing = false
    @State private var minutes = 45
    @ScaledMetric(relativeTo: .title) private var clock = 32.0
    @Environment(\.dynamicTypeSize) private var type

    @State private var canceling = false

    private var path: WritableKeyPath<DayLog, Session> { Store.path(task) }

    var body: some View {
        let s = store.log(key)[keyPath: path]
        let plan = s.plan ?? store.makePlan(task, key: key, variant: s.variant)
        let started = s.runningSince != nil || s.bankedSeconds > 0 || s.minutes != nil

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(plan.title).crayon(.title3).lineLimit(2).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if !started {
                    Button("Swap workout", systemImage: "arrow.trianglehead.2.clockwise.rotate.90") {
                        Feedback.play(.rustle)
                        withAnimation(.snappy) { store.swapPlan(task, key: key) }
                    }
                }
                NavigationLink { RoutinesForm() } label: { Label("My workouts", systemImage: "slider.horizontal.3") }
            }
            .labelStyle(.iconOnly).buttonStyle(QuietButton(fill: Palette.card, round: true)).padding(.leading, 14)
            timer(s)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(plan.exercises) { e in
                    ExerciseRow(exercise: e, hint: task == .main ? store.lastWeight(e.name, before: key) : nil, lifts: task == .main && e.sets > 1) { new in
                        store.update(key) { d in
                            // Keep the plan on screen: the first tick locks it in.
                            var p = d[keyPath: path].plan ?? plan
                            if let i = p.exercises.firstIndex(where: { $0.id == e.id || $0.name == e.name }) { p.exercises[i] = new }
                            d[keyPath: path].plan = p
                        }
                    }
                }
            }
            .tile().fixedSize(horizontal: false, vertical: true)
            HealthNote("General guidelines, not medical advice. Stop if you get chest pain, dizziness or sharp joint pain.")
        }
        .foregroundStyle(Palette.ink)
        .sheet(isPresented: $finishing) { finishSheet(plan) }
    }

    private func timer(_ s: Session) -> some View {
        let goal = store.log(key).goals.length(task)
        return VStack(alignment: .leading, spacing: 10) {
            if let m = s.minutes {
                SideBySide(spacing: 8) {
                    Text("\(m) min").font(.title2.bold())
                    if m >= goal { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.moss).accessibilityLabel("Done") }
                    if !type.isAccessibilitySize { Spacer() }
                    Button("Edit") { Feedback.play(.tap); minutes = m; finishing = true }.buttonStyle(QuietButton())
                    Button("Undo") { Feedback.play(.rustle); store.update(key) { $0[keyPath: path].minutes = nil } }.buttonStyle(QuietButton())
                }
                if m < goal { Note("\(goal - m) more minutes to count today.").font(.subheadline).foregroundStyle(Palette.soft) }
            } else {
                SideBySide(spacing: 8) {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text(Duration.seconds(Int(s.elapsed(at: ctx.date))).formatted(.time(pattern: .minuteSecond))).font(.system(size: clock, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    }
                    if !type.isAccessibilitySize { Spacer(minLength: 0) }
                    Button { toggle() } label: {
                        Label(s.runningSince != nil ? "Pause" : s.bankedSeconds > 0 ? "Resume" : "Start", systemImage: s.runningSince != nil ? "pause.fill" : "play.fill").frame(minHeight: 30)
                    }
                    .buttonStyle(MainButton())
                    Button { Feedback.play(.tap); minutes = s.elapsed(at: Date()) >= 60 ? Int(s.elapsed(at: Date()) / 60) : goal; finishing = true } label: { Text("Finish") }.buttonStyle(QuietButton())
                }
                let going = s.runningSince != nil || s.bankedSeconds > 0
                HStack(spacing: 12) {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Meter(value: s.elapsed(at: ctx.date) / Double(goal * 60), tint: task.color, walker: going ? task : nil, walking: s.runningSince != nil)
                    }
                    if going {
                        Button("Cancel") { if s.elapsed(at: Date()) < 60 { cancel() } else { Feedback.play(.tap); canceling = true } }
                            .buttonStyle(.plain).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.clay).frame(minWidth: 44, minHeight: 44).contentShape(.rect).padding(.vertical, -8)
                            .confirmationDialog("Cancel this workout?", isPresented: $canceling, titleVisibility: .visible) {
                                Button("Cancel workout", role: .destructive, action: cancel)
                                Button("Keep going", role: .cancel) {}
                            } message: { Text("The time goes back to zero. Anything you ticked off stays.") }
                    }
                }
            }
        }
        .tile().fixedSize(horizontal: false, vertical: true)
    }

    private func cancel() {
        Feedback.play(.rustle)
        withAnimation(.snappy) { store.update(key) { $0[keyPath: path].runningSince = nil; $0[keyPath: path].bankedSeconds = 0 } }
    }

    private func toggle() {
        let now = Date()
        Feedback.play(store.log(key)[keyPath: path].runningSince == nil ? .wake : .drop) // start, pause
        let plan = store.log(key)[keyPath: path].plan ?? store.makePlan(task, key: key, variant: store.log(key)[keyPath: path].variant)
        store.update(key) { d in
            var s = d[keyPath: path]
            s.plan = plan
            if s.runningSince != nil { s.bankedSeconds = s.elapsed(at: now); s.runningSince = nil } else { s.runningSince = now }
            d[keyPath: path] = s
        }
    }

    private func finishSheet(_ plan: WorkoutPlan) -> some View {
        VStack(spacing: 22) {
            Text("How long did you go?").crayon(.title3)
            Stepper(value: $minutes, in: 1...240) { Dial("", "\(minutes)", minutes == 1 ? "minute" : "minutes") }.font(.title3)
            Button {
                Feedback.play(.tap)
                store.update(key) { d in
                    var s = d[keyPath: path]
                    s.plan = s.plan ?? plan
                    s.bankedSeconds = s.elapsed(at: Date())
                    s.runningSince = nil
                    s.minutes = minutes
                    d[keyPath: path] = s
                }
                finishing = false
            } label: { Text("Save workout").frame(maxWidth: .infinity).padding(.vertical, 6) }
            .buttonStyle(MainButton())
        }
        .padding(24).fontDesign(.rounded).tint(Palette.moss).pageSounds().presentationDetents([.height(240)])
    }
}

struct ExerciseRow: View {
    var exercise: PlannedExercise
    var hint: Double?
    var lifts: Bool
    var onChange: (PlannedExercise) -> Void
    @FocusState private var typing: Bool
    @Environment(Store.self) private var store
    private var unit: BodyUnit { store.settings.bodyUnit }
    @State private var open = false
    @Environment(\.dynamicTypeSize) private var type

    private func tick(_ i: Int) -> some View {
        let on = i < exercise.setsDone
        return Button {
            Feedback.play(.tap)
            var e = exercise; e.setsDone = on && i == exercise.setsDone - 1 ? i : i + 1
            withAnimation(.snappy) { onChange(e) }
        } label: {
            Image(systemName: on ? "leaf.circle.fill" : "circle").font(.title2.weight(on ? .regular : .ultraLight)).foregroundStyle(on ? Palette.moss : Palette.soft)
                .contentTransition(.symbolEffect(.replace)).frame(width: exercise.sets > 4 ? 28 : 32, height: 44).contentShape(.rect)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge).buttonStyle(.plain).accessibilityLabel(exercise.sets > 1 ? "Set \(i + 1)" : exercise.name).accessibilityValue(on ? "done" : "not done")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            (type.isAccessibilitySize || exercise.sets > 5 ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))) {
                Button { withAnimation(.snappy) { open.toggle() } } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(exercise.name).font(.subheadline.weight(.semibold))
                        HStack(spacing: 4) {
                            Note(exercise.detail)
                            if !exercise.cue.isEmpty { Image(systemName: "info.circle").font(.caption) }
                        }
                        .font(.footnote).foregroundStyle(Palette.soft)
                    }
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain).disabled(exercise.cue.isEmpty).accessibilityHint(exercise.cue.isEmpty ? "" : "Shows how to do it")
                HStack(spacing: 0) {
                    ForEach(0..<max(exercise.sets, 1), id: \.self) { i in tick(i) }
                    if lifts {
                        TextField(hint.map(unit.number) ?? unit.rawValue, value: .init(get: { exercise.weight.map(unit.shown) }, set: { var e = exercise; e.weight = $0.map(unit.stored); onChange(e) }), format: .number.precision(.fractionLength(0...1)))
                            .keyboardType(.decimalPad).focused($typing).multilineTextAlignment(.center).font(.subheadline).frame(width: type.isAccessibilitySize ? 80 : 46, height: 34).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                            .overlay(alignment: .bottom) { Capsule().fill(Palette.soft.opacity(typing ? 1 : 0.5)).frame(height: 1).padding(.horizontal, 4).offset(y: -4) }.padding(.leading, 8)
                            .accessibilityLabel("\(exercise.name), weight in \(unit.label.lowercased())").accessibilityHint(hint.map { "Last time \(unit.text($0))" } ?? "")
                    }
                }
            }
            if open { Text(exercise.cue).font(.footnote).foregroundStyle(Palette.soft).transition(.opacity) }
        }
        .toolbar { if typing { ToolbarItem(placement: .keyboard) { HStack { Spacer(); Button("Done") { typing = false } } } } }
    }
}
