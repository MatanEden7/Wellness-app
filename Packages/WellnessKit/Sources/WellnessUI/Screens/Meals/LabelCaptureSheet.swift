import SwiftUI
import CoreGraphics
import WellnessServices
#if os(iOS)
import UIKit
#endif

/// Takes the nutrition-label photo (Q5): the camera where there is one, else the
/// photo library (simulator, iPad without a camera). Calls `onImage` once with
/// the picture, then closes. The picture is only read on the device and never kept.
struct LabelCaptureSheet: View {
    let onImage: (CGImage) -> Void

    var body: some View {
        #if os(iOS)
        ImagePicker(onImage: onImage)
            .ignoresSafeArea()
        #else
        Text("labelScanButton", bundle: .module)
        #endif
    }
}

#if os(iOS)
private struct ImagePicker: UIViewControllerRepresentable {
    let onImage: (CGImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: ImagePicker
        init(_ parent: ImagePicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage, let cg = image.uprightCGImage {
                parent.onImage(cg)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

private extension UIImage {
    /// The photo turned the way it was taken, so text reads upright for Vision.
    var uprightCGImage: CGImage? {
        guard imageOrientation != .up else { return cgImage }
        let renderer = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
        return renderer.image { _ in draw(in: CGRect(origin: .zero, size: size)) }.cgImage
    }
}
#endif

// MARK: - Environment

private struct LabelTextReaderKey: EnvironmentKey {
    static let defaultValue: (any LabelTextReader)? = {
        #if DEBUG
        if DebugLabel.isOn { return DebugLabel.Reader() }
        #endif
        #if canImport(Vision)
        return VisionLabelTextReader()
        #else
        return nil
        #endif
    }()
}

extension EnvironmentValues {
    /// Reads a label photo's text on the device (Q5); nil where nothing can.
    var labelTextReader: (any LabelTextReader)? {
        get { self[LabelTextReaderKey.self] }
        set { self[LabelTextReaderKey.self] = newValue }
    }
}
