//
//  Membresia.swift
//  LÜMA (EcoCircular)
//
//  Membresía mensual con pago SIMULADO: el pago queda pendiente hasta que
//  un administrador lo valida en el panel web (/panel/membresias/).
//

import Foundation

nonisolated struct Membresia: Hashable, Sendable {
    nonisolated enum Metodo: String, CaseIterable, Identifiable, Sendable {
        case tarjeta, transferencia, oxxo
        var id: String { rawValue }
        var nombre: String {
            switch self {
            case .tarjeta: "Tarjeta"
            case .transferencia: "Transferencia"
            case .oxxo: "OXXO"
            }
        }
        var icono: String {
            switch self {
            case .tarjeta: "creditcard"
            case .transferencia: "building.columns"
            case .oxxo: "storefront"
            }
        }
    }

    nonisolated struct PagoPendiente: Hashable, Sendable {
        var referencia: String
        var monto: Decimal
        var metodo: String
        var creado: Date?
    }

    nonisolated struct Rechazo: Hashable, Sendable {
        var referencia: String
        var motivo: String
    }

    var requerida: Bool
    var activa: Bool
    var vigenteHasta: Date?
    var diasRestantes: Int
    var precio: Decimal
    var moneda: String
    var diasPeriodo: Int
    var pendiente: PagoPendiente?
    var rechazo: Rechazo?

    /// Sin membresía activa la cuenta usa el plan gratuito (donaciones y mapa).
    var bloquea: Bool { requerida && !activa }
}

// MARK: - DTO

nonisolated struct MembresiaDTO: Decodable {
    struct PendienteDTO: Decodable {
        let referencia: String
        let monto: String
        let metodo: String
        let creado: String?
    }

    struct RechazoDTO: Decodable {
        let referencia: String
        let motivo: String
    }

    let requerida: Bool
    let activa: Bool
    let vigenteHasta: String?
    let diasRestantes: Int
    let precio: String
    let moneda: String
    let diasPeriodo: Int
    let pendiente: PendienteDTO?
    let rechazo: RechazoDTO?
}

extension MapeoAPI {
    nonisolated static func membresia(_ d: MembresiaDTO) -> Membresia {
        Membresia(
            requerida: d.requerida, activa: d.activa, vigenteHasta: FechaAPI.fecha(d.vigenteHasta),
            diasRestantes: d.diasRestantes, precio: decimal0(d.precio), moneda: d.moneda, diasPeriodo: d.diasPeriodo,
            pendiente: d.pendiente.map { .init(referencia: $0.referencia, monto: decimal0($0.monto), metodo: $0.metodo, creado: FechaAPI.fecha($0.creado)) },
            rechazo: d.rechazo.map { .init(referencia: $0.referencia, motivo: $0.motivo) }
        )
    }
}
