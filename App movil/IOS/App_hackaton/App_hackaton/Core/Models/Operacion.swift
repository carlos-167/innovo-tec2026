//
//  Operacion.swift
//  EcoCircular
//
//  Espejo de apps/operations/models.py
//
//  Reglas que protege:
//  - Aceptar es un COMPROMISO comercial, no una entrega: por eso se guardan
//    cantidad acordada, entregada y aceptada por separado.
//  - Los porcentajes de comisión se congelan al aceptar.
//  - Cada venta genera dos comisiones independientes (generador y comprador).
//  - Todo cambio de estado queda en el historial.
//

import Foundation

nonisolated struct Operacion: Identifiable, Hashable, Codable, Sendable {

    nonisolated enum Estado: String, Codable, CaseIterable, Sendable, EstadoMostrable {
        case solicitada
        case enNegociacion = "en_negociacion"
        case aceptada
        case pendientePago = "pendiente_pago"
        case programada
        case enTransito = "en_transito"
        case entregada
        case enConfirmacion = "en_confirmacion"
        case conciliada, finalizada, cancelada
        case enDisputa = "en_disputa"

        var etiqueta: String {
            switch self {
            case .solicitada: "Solicitada"
            case .enNegociacion: "En negociación"
            case .aceptada: "Aceptada"
            case .pendientePago: "Pendiente de pago"
            case .programada: "Programada"
            case .enTransito: "En tránsito"
            case .entregada: "Entregada"
            case .enConfirmacion: "En confirmación"
            case .conciliada: "Conciliada"
            case .finalizada: "Finalizada"
            case .cancelada: "Cancelada"
            case .enDisputa: "En disputa"
            }
        }

        var tono: Tono {
            switch self {
            case .solicitada, .enNegociacion, .pendientePago, .enConfirmacion: .aviso
            case .aceptada, .programada, .enTransito: .info
            case .entregada, .conciliada, .finalizada: .exito
            case .cancelada, .enDisputa: .peligro
            }
        }

        /// Transiciones permitidas. Django aún no define el grafo (solo
        /// `cambiar_estado`); esta tabla es la propuesta para alinearlo.
        var siguientes: [Estado] {
            switch self {
            case .solicitada, .enNegociacion: [.aceptada, .cancelada]
            case .aceptada: [.pendientePago, .programada, .entregada, .cancelada]
            case .pendientePago: [.programada, .cancelada]
            case .programada: [.enTransito, .entregada, .cancelada]
            case .enTransito: [.entregada, .enDisputa]
            case .entregada: [.enConfirmacion, .finalizada, .enDisputa]
            case .enConfirmacion: [.conciliada, .finalizada, .enDisputa]
            case .conciliada: [.finalizada]
            case .enDisputa: [.enConfirmacion, .cancelada]
            case .finalizada, .cancelada: []
            }
        }

        /// La entrega real solo se registra cuando el material ya puede moverse.
        var permiteConfirmarEntrega: Bool { [.aceptada, .programada, .enTransito].contains(self) }

        var esActiva: Bool { ![.finalizada, .cancelada, .conciliada].contains(self) }

        /// COMPLETADAS en apps/stats/services.py
        var esCompletada: Bool { self == .conciliada || self == .finalizada }
    }

    nonisolated enum ModalidadCobro: String, Codable, CaseIterable, Identifiable, Sendable {
        case directo, plataforma
        var id: String { rawValue }
        var etiqueta: String {
            switch self {
            case .directo: "Pago directo entre participantes"
            case .plataforma: "Pago mediante EcoCircular"
            }
        }
        var explicacion: String {
            switch self {
            case .directo:
                "El material se paga directamente al generador. EcoCircular solo cobra su comisión a cada parte."
            case .plataforma:
                "El comprador paga a EcoCircular; la plataforma liquida al generador descontando comisiones (simulado)."
            }
        }
    }

    nonisolated struct CambioEstado: Hashable, Codable, Sendable {
        var anterior: Estado?
        var nuevo: Estado
        var usuarioId: Int?
        var nota: String
        var fecha: Date
    }

    let id: Int
    var folio: String
    var publicacionId: Int
    var publicacionTitulo: String
    var solicitudId: Int?
    var modalidad: Modalidad
    var generadorId: Int
    var generadorNombre: String
    var compradorId: Int
    var compradorNombre: String
    var unidad: Unidad
    var precioUnitario: Decimal
    // Las tres cantidades de la operación (sección 8.1 del documento).
    var cantidadAcordada: Decimal
    var cantidadEntregada: Decimal?
    var cantidadAceptada: Decimal?
    // Tarifas congeladas en el momento de aceptar.
    var porcentajeGenerador: Decimal
    var porcentajeComprador: Decimal
    var modalidadCobro: ModalidadCobro
    var estado: Estado
    var historial: [CambioEstado]
    var pesos: [RegistroPeso]
    var comisiones: [Comision]
    var creadaEn: Date
    /// Siguientes pasos que indica la API («programar», «registrar_entrega»…). nil si el servidor no las envía.
    var accionesServidor: [String]? = nil

    /// El comprador puede registrar lo que recibió (peso real).
    var puedeRegistrarEntrega: Bool {
        if let acciones = accionesServidor {
            return acciones.contains("registrar_entrega") || acciones.contains("confirmar_recepcion")
        }
        return estado.permiteConfirmarEntrega
    }

    var puedeCancelar: Bool {
        if let acciones = accionesServidor { return acciones.contains("cancelar") }
        return estado.siguientes.contains(.cancelada)
    }

    /// V = Q × P con Q = cantidad ACEPTADA. `nil` mientras no haya aceptación o si no es venta.
    var valorComercial: Decimal? {
        guard modalidad == .venta, let aceptada = cantidadAceptada else { return nil }
        return Comisiones.valorComercial(cantidad: aceptada, precio: precioUnitario)
    }

    /// Valor estimado con la cantidad acordada (solo informativo, no se cobra sobre él).
    var valorEstimado: Decimal {
        Comisiones.valorComercial(cantidad: cantidadAcordada, precio: precioUnitario)
    }

    func participa(_ usuarioId: Int) -> Bool { generadorId == usuarioId || compradorId == usuarioId }

    func parte(de usuarioId: Int) -> Comision.Parte? {
        if generadorId == usuarioId { return .generador }
        if compradorId == usuarioId { return .comprador }
        return nil
    }

    func porcentaje(de parte: Comision.Parte) -> Decimal {
        parte == .generador ? porcentajeGenerador : porcentajeComprador
    }

    /// RNF-013: cada participante ve solo su propia comisión.
    func comisionVisible(para usuarioId: Int) -> Comision? {
        guard let parte = parte(de: usuarioId) else { return nil }
        return comisiones.first { $0.parte == parte }
    }

    /// Último registro de peso de una etapa.
    func cantidad(en etapa: RegistroPeso.Etapa) -> Decimal? {
        pesos.last { $0.etapa == etapa }?.cantidad
    }

    /// Único punto para cambiar de estado: valida la transición y deja rastro.
    mutating func cambiarEstado(a nuevo: Estado, por usuarioId: Int?, nota: String = "", fecha: Date = .now) throws {
        guard nuevo != estado else { return }
        guard estado.siguientes.contains(nuevo) else {
            throw DomainError.transicionInvalida(desde: estado, hacia: nuevo)
        }
        historial.append(CambioEstado(anterior: estado, nuevo: nuevo, usuarioId: usuarioId, nota: nota, fecha: fecha))
        estado = nuevo
    }

    /// "EC-2026-000001", igual que `Operacion.save()` en Django.
    static func folio(id: Int, fecha: Date) -> String {
        let anio = Calendar(identifier: .gregorian).component(.year, from: fecha)
        return "EC-\(anio)-\(String(format: "%06d", id))"
    }
}

// MARK: - Comisión

nonisolated struct Comision: Hashable, Codable, Sendable {

    nonisolated enum Parte: String, Codable, CaseIterable, Sendable {
        case generador, comprador
        var etiqueta: String { self == .generador ? "Generador" : "Comprador" }
    }

    /// RN-010: calculada, exigible, cobrada y facturada son estados distintos.
    nonisolated enum Estado: String, Codable, CaseIterable, Sendable, EstadoMostrable {
        case calculada, exigible, cobrada, facturada, cancelada

        var etiqueta: String {
            switch self {
            case .calculada: "Calculada"
            case .exigible: "Exigible"
            case .cobrada: "Cobrada"
            case .facturada: "Facturada"
            case .cancelada: "Cancelada"
            }
        }

        var tono: Tono {
            switch self {
            case .calculada: .info
            case .exigible: .aviso
            case .cobrada, .facturada: .exito
            case .cancelada: .neutro
            }
        }
    }

    var parte: Parte
    var porcentaje: Decimal
    /// Valor comercial V sobre el que se calculó.
    var base: Decimal
    var monto: Decimal
    var estado: Estado
}

// MARK: - Registro de peso

/// Cantidad verificada en cada etapa. Es la fuente de los kg recuperados:
/// sin esto no se puede demostrar que 950 kg entregados ≠ 1,000 kg publicados.
nonisolated struct RegistroPeso: Hashable, Codable, Sendable {

    nonisolated enum Etapa: String, Codable, CaseIterable, Identifiable, Sendable {
        case publicada, solicitada, acordada, entregada, aceptada, aprovechada

        var id: String { rawValue }

        var etiqueta: String {
            switch self {
            case .publicada: "Publicada"
            case .solicitada: "Solicitada"
            case .acordada: "Acordada"
            case .entregada: "Entregada"
            case .aceptada: "Aceptada"
            case .aprovechada: "Aprovechada"
            }
        }
    }

    var etapa: Etapa
    var cantidad: Decimal
    var unidad: Unidad
    var registradoPor: Int?
    var fecha: Date
}
