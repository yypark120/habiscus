import AVFoundation
import PhotosUI
import SwiftUI

/// Camera with a faint overlay of the last photo, a flip button and a self-timer.
/// Falls back to the photo library when there's no camera.
struct CaptureView: View {
    var title: String
    var ghost: UIImage?
    /// Starts on the back camera, whatever was used last.
    var rear = false
    /// A few words above the shutter button.
    var note: String?
    var onImage: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage("frontCamera") private var front = false
    @AppStorage("selfTimer") private var timer = 0
    @AppStorage("ghost") private var showGhost = true
    @State private var model = CameraModel()
    @State private var count: Int?
    @State private var taken: UIImage?
    @State private var picked: PhotosPickerItem?
    @State private var denied = false
    private let available = UIImagePickerController.isSourceTypeAvailable(.camera)

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let taken {
                    Image(uiImage: taken).resizable().scaledToFit()
                } else if available && !denied {
                    CameraBox(model: model, front: front) { taken = $0 }
                        .aspectRatio(3 / 4, contentMode: .fit)
                        .overlay {
                            if showGhost, let ghost {
                                Image(uiImage: ghost).resizable().scaledToFill().opacity(0.3)
                                    .scaleEffect(x: front ? -1 : 1) // the front preview is mirrored
                                    .allowsHitTesting(false)
                            }
                        }
                        .clipped()
                        .frame(maxHeight: .infinity, alignment: note == nil ? .center : .bottom) // the note sits right under the picture
                } else {
                    ContentUnavailableView {
                        Label(denied ? "Camera access is off" : "No camera here", systemImage: "camera")
                    } description: {
                        Text(denied ? "Turn it on in Settings, or choose a photo from your library." : "Choose a photo from your library.")
                    } actions: {
                        if denied { Button("Open Settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) } }
                    }
                }
                if let count {
                    Text("\(count)").font(.system(size: 120, weight: .semibold, design: .rounded))
                        .contentTransition(.numericText(countsDown: true)).shadow(radius: 12)
                }
            }
            .foregroundStyle(.white)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 20) {
                    if let note, !denied { Text(note).crayon(.title3).multilineTextAlignment(.center).padding(.horizontal, 24) }
                    controls
                }
                .padding(.top, note == nil ? 0 : 8).padding(.bottom, 12)
            }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
                if ghost != nil, available, taken == nil {
                    ToolbarItem(placement: .primaryAction) {
                        Toggle("Line up with last photo", systemImage: "person.and.background.dotted", isOn: $showGhost)
                    }
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .task {
            if rear { front = false }
            guard available else { return }
            denied = !(await AVCaptureDevice.requestAccess(for: .video))
        }
        .task(id: count) {
            guard let n = count else { return }
            Feedback.play(.tap)
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            if n > 1 { withAnimation { count = n - 1 } } else { count = nil; model.shoot() }
        }
        .onChange(of: picked) { _, item in
            Task { if let d = try? await item?.loadTransferable(type: Data.self), let i = UIImage(data: d) { taken = i } }
        }
    }

    @ViewBuilder private var controls: some View {
        GlassEffectContainer(spacing: 24) {
            if let taken {
                HStack(spacing: 16) {
                    Button("Retake") { self.taken = nil; picked = nil }.buttonStyle(.glass)
                    Button("Use photo") { onImage(taken); dismiss() }.buttonStyle(.glassProminent).tint(Color(0x3F7A45, 0x3F7A45))
                }
                .controlSize(.extraLarge)
            } else {
                HStack(spacing: 28) {
                    PhotosPicker(selection: $picked, matching: .images) { Image(systemName: "photo.on.rectangle").frame(width: 30, height: 30) }
                        .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Choose from library")
                    if available && !denied {
                        Button { if timer > 0 { count = count == nil ? timer : nil } else { model.shoot() } } label: {
                            Image(systemName: count == nil ? "camera.fill" : "stop.fill").font(.title).frame(width: 60, height: 60)
                        }
                        .buttonStyle(.glassProminent).tint(Color(0x3F7A45, 0x3F7A45)).buttonBorderShape(.circle)
                        .accessibilityLabel(count == nil ? "Take photo" : "Cancel timer")
                        Menu {
                            Picker("Self-timer", selection: $timer) { Text("No timer").tag(0); Text("3 seconds").tag(3); Text("10 seconds").tag(10) }
                            Button("Flip camera", systemImage: "arrow.triangle.2.circlepath.camera") { front.toggle() }
                        } label: {
                            Group { if timer > 0 { Text("\(timer)s").font(.subheadline.bold()) } else { Image(systemName: "ellipsis") } }.frame(width: 30, height: 30)
                        }
                        .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Camera options")
                    }
                }
            }
        }
    }
}

@MainActor @Observable
final class CameraModel {
    @ObservationIgnored weak var picker: UIImagePickerController?
    func shoot() { Feedback.play(.tap); picker?.takePicture() }
}

private struct CameraBox: UIViewControllerRepresentable {
    var model: CameraModel
    var front: Bool
    var onImage: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { .init(onImage) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.showsCameraControls = false
        p.cameraDevice = front && UIImagePickerController.isCameraDeviceAvailable(.front) ? .front : .rear
        p.delegate = context.coordinator
        model.picker = p
        return p
    }
    func updateUIViewController(_ p: UIImagePickerController, context: Context) {
        let want: UIImagePickerController.CameraDevice = front ? .front : .rear
        if p.cameraDevice != want, UIImagePickerController.isCameraDeviceAvailable(want) { p.cameraDevice = want }
    }
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImage: (UIImage) -> Void
        init(_ f: @escaping (UIImage) -> Void) { onImage = f }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo i: [UIImagePickerController.InfoKey: Any]) {
            if let img = i[.originalImage] as? UIImage { onImage(img) }
        }
    }
}

/// A saved photo, decoded to fit.
struct StoredPhoto: View {
    var name: String?
    var maxPixels = 700
    @Environment(Store.self) private var store
    var body: some View {
        if let name, let img = store.image(name, maxPixels: maxPixels) {
            Image(uiImage: img).resizable().scaledToFill()
        } else {
            ZStack { Palette.well; Image(systemName: "photo").foregroundStyle(Palette.soft) }
        }
    }
}
