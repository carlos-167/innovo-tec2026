//
//  CamaraView.swift
//  EcoCircular
//
//  Cámara del sistema para fotografiar el material, y reducción de la foto antes de subirla.
//

import SwiftUI
import UIKit

struct CamaraView: UIViewControllerRepresentable {
    var alTomar: (UIImage) -> Void
    var alCerrar: () -> Void

    static var disponible: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinador { Coordinador(self) }

    final class Coordinador: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let padre: CamaraView
        init(_ padre: CamaraView) { self.padre = padre }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let imagen = info[.originalImage] as? UIImage { padre.alTomar(imagen) }
            padre.alCerrar()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            padre.alCerrar()
        }
    }
}

extension UIImage {
    /// JPEG con el lado mayor a 1280 px: sube rápido y la IA la lee bien.
    func jpegParaSubir(ladoMaximo: CGFloat = 1280) -> Data? {
        let escala = min(1, ladoMaximo / max(size.width, size.height))
        let destino = CGSize(width: (size.width * escala).rounded(), height: (size.height * escala).rounded())
        let formato = UIGraphicsImageRendererFormat.default()
        formato.scale = 1
        let reducida = UIGraphicsImageRenderer(size: destino, format: formato).image { _ in
            draw(in: CGRect(origin: .zero, size: destino))
        }
        return reducida.jpegData(compressionQuality: 0.8)
    }
}
