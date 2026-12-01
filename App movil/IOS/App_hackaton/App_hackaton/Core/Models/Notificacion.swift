//
//  Notificacion.swift
//  EcoCircular
//
//  Avisos de GET /api/v1/notificaciones/ (solicitudes, operaciones y moderación).
//

import Foundation

nonisolated struct Notificacion: Identifiable, Hashable, Codable, Sendable {

    nonisolated enum Tipo: String, Codable, CaseIterable, Sendable {
        case nuevaSolicitud = "nueva_solicitud"
        case contraoferta
        case ofertaResuelta = "oferta_resuelta"
        case comisionPendiente = "comision_pendiente"
        case pagoRecibido = "pago_recibido"
        case recoleccion
        case entregaConfirmada = "entrega_confirmada"
        case facturaEmitida = "factura_emitida"
        case publicacionRevisada = "publicacion_revisada"
        case alimentoDisponible = "alimento_disponible"

        var icono: String {
            switch self {
            case .nuevaSolicitud: "tray.and.arrow.down"
            case .contraoferta: "arrow.left.arrow.right"
            case .ofertaResuelta: "checkmark.seal"
            case .comisionPendiente: "percent"
            case .pagoRecibido: "banknote"
            case .recoleccion: "truck.box"
            case .entregaConfirmada: "shippingbox"
            case .facturaEmitida: "doc.text"
            case .publicacionRevisada: "eye"
            case .alimentoDisponible: "fork.knife"
            }
        }
    }

    let id: Int
    var usuarioId: Int
    var tipo: Tipo
    var titulo: String
    var mensaje: String
    var operacionId: Int?
    var publicacionId: Int?
    var leida: Bool
    var creadaEn: Date
}
