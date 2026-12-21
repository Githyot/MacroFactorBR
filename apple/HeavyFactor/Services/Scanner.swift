import HeavyFactorCore
import SwiftUI
import Vision
import VisionKit

// MARK: - Código de barras ao vivo (VisionKit)

/// Câmera que lê EAN-13/EAN-8/UPC e devolve o primeiro código válido.
struct BarcodeScannerView: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    static var isSupported: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128, .itf14])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) {
        vc.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var done = false

        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for item in items {
                if case let .barcode(code) = item, let value = code.payloadStringValue {
                    let digits = value.filter(\.isNumber)
                    // UPC-A chega como EAN-13 com zero na frente; aceitamos os dois.
                    if isValidGtin(digits) || digits.count >= 8 {
                        done = true
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onCode(digits)
                        return
                    }
                }
            }
        }
    }
}

// MARK: - Foto da tabela nutricional

/// Câmera do sistema para fotografar a tabela.
struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

enum LabelOCR {
    /// Lê o texto da foto em português e refaz as linhas da tabela antes de interpretar.
    static func read(_ image: UIImage) async throws -> ParsedLabel {
        guard let cg = image.cgImage else { throw CocoaError(.fileReadCorruptFile) }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        let words: [LabelParser.OcrWord] = try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["pt-BR"]
            request.usesLanguageCorrection = false // números não podem ser "corrigidos"
            try VNImageRequestHandler(cgImage: cg, orientation: orientation).perform([request])
            return (request.results ?? []).compactMap { o -> LabelParser.OcrWord? in
                guard let text = o.topCandidates(1).first?.string else { return nil }
                let b = o.boundingBox // normalizado, origem embaixo à esquerda
                // Cantos do texto dão a inclinação da foto (y invertido para ficar de cima para baixo).
                let slope = LabelParser.slope(from: (x: Double(o.topLeft.x), y: Double(1 - o.topLeft.y)),
                                               to: (x: Double(o.topRight.x), y: Double(1 - o.topRight.y)))
                return .init(text: text, left: b.minX, top: 1 - b.maxY, width: b.width, height: b.height, slope: slope)
            }
        }.value
        return LabelParser.parse(LabelParser.lines(from: words))
    }
}

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
