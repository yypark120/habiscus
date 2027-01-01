import SwiftUI

/// Paste a plan or photograph it, check what was found, then save it.
struct ImportRoutines: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var before: String?
    @State private var camera = false
    @State private var busy: String?
    @State private var note: String?
    @State private var replace = true

    private var found: RoutineImport.Result { RoutineImport.read(text) }

    var body: some View {
        let found = found
        NavigationStack {
            Form {
                Section {
                    Button("Take or choose a photo", systemImage: "camera") { camera = true }.disabled(busy != nil)
                    PasteButton(payloadType: String.self) { s in Task { @MainActor in add(s.joined(separator: "\n")) } }
                    if let busy { HStack { Text(busy); Spacer(); ProgressView() } }
                    if let note { Text(note).font(.subheadline).foregroundStyle(Palette.soft) }
                } footer: { Text("Your plan is read on this iPhone. Nothing is uploaded.") }
                Section {
                    TextField("Monday: Push\nBench press 3x10\nShoulder press 3 sets of 8-12\n\nWednesday: Pull\nRow 3x10", text: $text, axis: .vertical).lineLimit(6...40)
                    if !text.isEmpty, RoutineTidy.ready {
                        Button("Tidy up with Apple Intelligence", systemImage: "sparkles") { Task { await tidy() } }.disabled(busy != nil)
                    }
                    if let before { Button("Undo tidy up", systemImage: "arrow.uturn.backward") { text = before; self.before = nil } }
                    if !text.isEmpty { Button("Clear", role: .destructive) { text = ""; before = nil; note = nil } }
                } header: { Text("Your plan") } footer: { Text("Fix anything that was misread here. Put each workout's name on its own line above its exercises.") }

                ForEach(Array(found.routines.enumerated()), id: \.offset) { _, r in
                    Section {
                        ForEach(Array(r.lines.enumerated()), id: \.offset) { _, line in
                            if RoutineImport.missingSets(line) {
                                LabeledContent(line) { Label("Check sets", systemImage: "exclamationmark.circle").foregroundStyle(Palette.clay) }
                            } else if let e = WorkoutPicker.parse(.init(name: "", text: line)).exercises.first { LabeledContent(e.name, value: e.detail) }
                        }
                    } header: { Text(r.weekday.map { "\(r.name) · \(Day.calendar.weekdaySymbols[$0 - 1])" } ?? r.name) }
                }
                if !found.skipped.isEmpty {
                    Section("Left out") { ForEach(Array(found.skipped.enumerated()), id: \.offset) { Text($0.element).font(.subheadline).foregroundStyle(Palette.soft) } }
                }
                if !found.routines.isEmpty {
                    Section {
                        Picker("Save as", selection: $replace) { Text("My whole plan").tag(true); Text("Extra routines").tag(false) }
                    } footer: {
                        Text(replace ? "Replaces your current routines and sets your week. Workouts you've already logged stay." : "Keeps your current routines and your week.")
                    }
                }
            }
            .scrollContentBackground(.hidden).background(Palette.page)
            .navigationTitle("Import a plan").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(found.routines.isEmpty || busy != nil) }
            }
        }
        .fullScreenCover(isPresented: $camera) { CaptureView(title: "Workout plan", rear: true) { i in Task { await scan(i) } } }
        #if DEBUG
        .task { if let f = Demo.value("-import"), let i = UIImage(contentsOfFile: f) { await scan(i) } }
        #endif
    }

    private func add(_ s: String) { text = text.isEmpty ? s : text + "\n\n" + s; before = nil; note = nil }

    private func scan(_ image: UIImage) async {
        busy = "Reading the photo"; note = nil
        defer { busy = nil }
        // Draw it upright first, because camera photos are often stored sideways.
        let k = min(1, 3000 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * k, height: image.size.height * k)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        let upright = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in image.draw(in: .init(origin: .zero, size: size)) }
        guard let cg = upright.cgImage, let s = try? await RoutineImport.text(in: cg), !s.isEmpty else {
            note = "No text found in that photo. Try again closer up, in good light."; return
        }
        add(s)
    }

    private func tidy() async {
        busy = "Tidying up"; note = nil
        defer { busy = nil }
        let old = text
        guard let s = try? await RoutineTidy.tidy(old), !RoutineImport.read(s).routines.isEmpty else {
            note = "That didn't work. Try one workout at a time, or edit the text yourself."; return
        }
        text = s; before = old
    }

    private func save() {
        let found = found.routines
        store.updateSettings { s in
            var used = replace ? [] : Set(s.routines.map(\.name))
            let new = found.map { f in let n = RoutineImport.unique(f.name, among: used); used.insert(n); return Routine(name: n, text: f.text) }
            if replace {
                s.routines = new
                s.schedule = RoutineImport.schedule(found, ids: new.map(\.id))
                s.mainPlan = .week
            } else { s.routines += new }
        }
        Feedback.play(.tap); dismiss()
    }
}
