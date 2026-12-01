//
//  ReglasOperacion.swift
//  EcoCircular
//
//  Ciclo de vida de una operación. Mismas reglas que `aceptar_solicitud`
//  y el flujo de entrega del backend. Funciones puras sobre valores `inout`:
//  el repositorio (hoy en memoria, mañana la API) solo las orquesta.
//

import Foundation

nonisolated enum ReglasOperacion {

    /// Convierte una solicitud en operación: reserva la cantidad (sin superar lo
    /// disponible), congela las tarifas y genera el folio. Es un COMPROMISO
    /// comercial; lo entregado y aceptado se registra después.
    static func aceptar(
        solicitud: inout Solicitud,
        publicacion: inout Publicacion,
        nuevoId: Int,
        modalidadCobro: Operacion.ModalidadCobro,
        por usuarioId: Int,
        fecha: Date = .now
    ) throws -> Operacion {
        guard publicacion.usuarioId == usuarioId else {
            throw DomainError.sinPermiso("aceptar solicitudes de una publicación ajena")
        }
        guard solicitud.estaAbierta else { throw DomainError.solicitudNoAbierta }

        try publicacion.reservar(solicitud.cantidadSolicitada)

        let esVenta = publicacion.modalidad == .venta
        let precio: Decimal = esVenta
            ? (solicitud.precioPropuesto > 0 ? solicitud.precioPropuesto : publicacion.precioUnitario)
            : 0

        solicitud.estado = .aceptada

        return Operacion(
            id: nuevoId,
            folio: Operacion.folio(id: nuevoId, fecha: fecha),
            publicacionId: publicacion.id,
            publicacionTitulo: publicacion.titulo,
            solicitudId: solicitud.id,
            modalidad: publicacion.modalidad,
            generadorId: publicacion.usuarioId,
            generadorNombre: publicacion.oferente,
            compradorId: solicitud.solicitanteId,
            compradorNombre: solicitud.solicitanteNombre,
            unidad: publicacion.unidad,
            precioUnitario: precio,
            cantidadAcordada: solicitud.cantidadSolicitada,
            cantidadEntregada: nil,
            cantidadAceptada: nil,
            porcentajeGenerador: esVenta ? Tarifas.generador : 0,
            porcentajeComprador: esVenta ? Tarifas.comprador : 0,
            modalidadCobro: modalidadCobro,
            estado: .aceptada,
            historial: [.init(anterior: nil, nuevo: .aceptada, usuarioId: usuarioId, nota: "", fecha: fecha)],
            pesos: [.init(etapa: .acordada, cantidad: solicitud.cantidadSolicitada,
                          unidad: publicacion.unidad, registradoPor: usuarioId, fecha: fecha)],
            comisiones: [],
            creadaEn: fecha
        )
    }

    /// El comprador registra lo que realmente llegó y lo que acepta.
    /// Las comisiones se calculan aquí, sobre la cantidad ACEPTADA.
    static func confirmarEntrega(
        _ operacion: inout Operacion,
        entregada: Decimal,
        aceptada: Decimal,
        por usuarioId: Int,
        fecha: Date = .now
    ) throws {
        guard operacion.compradorId == usuarioId else {
            throw DomainError.sinPermiso("confirmar esta entrega (solo quien recibe)")
        }
        guard operacion.estado.permiteConfirmarEntrega else {
            throw DomainError.entregaNoPermitida(operacion.estado)
        }
        guard entregada > 0, aceptada > 0 else { throw DomainError.cantidadNoPositiva }
        guard entregada <= operacion.cantidadAcordada else {
            throw DomainError.entregaExcedeAcordado(acordado: operacion.cantidadAcordada, unidad: operacion.unidad)
        }
        guard aceptada <= entregada else { throw DomainError.aceptadaExcedeEntregada }

        let nota = aceptada < entregada
            ? "Se aceptaron \(aceptada.con(operacion.unidad)) de \(entregada.con(operacion.unidad)) entregados."
            : ""
        try operacion.cambiarEstado(a: .entregada, por: usuarioId, nota: nota, fecha: fecha)

        operacion.cantidadEntregada = entregada
        operacion.cantidadAceptada = aceptada
        operacion.pesos.append(.init(etapa: .entregada, cantidad: entregada, unidad: operacion.unidad,
                                     registradoPor: usuarioId, fecha: fecha))
        operacion.pesos.append(.init(etapa: .aceptada, cantidad: aceptada, unidad: operacion.unidad,
                                     registradoPor: usuarioId, fecha: fecha))
        operacion.comisiones = Comisiones.calcular(para: operacion)
    }

    /// Lo aprovechado es la última etapa y nunca supera lo aceptado.
    static func registrarAprovechamiento(
        _ operacion: inout Operacion,
        cantidad: Decimal,
        por usuarioId: Int,
        fecha: Date = .now
    ) throws {
        guard operacion.participa(usuarioId) else {
            throw DomainError.sinPermiso("modificar esta operación")
        }
        guard let aceptada = operacion.cantidadAceptada else { throw DomainError.sinEntregaConfirmada }
        guard cantidad > 0 else { throw DomainError.cantidadNoPositiva }
        guard cantidad <= aceptada else { throw DomainError.aprovechadaExcedeAceptada }

        operacion.pesos.append(.init(etapa: .aprovechada, cantidad: cantidad, unidad: operacion.unidad,
                                     registradoPor: usuarioId, fecha: fecha))
    }

    /// Cancela, libera la reserva y anula las comisiones (RN-008).
    static func cancelar(
        _ operacion: inout Operacion,
        publicacion: inout Publicacion,
        por usuarioId: Int,
        motivo: String,
        fecha: Date = .now
    ) throws {
        guard operacion.participa(usuarioId) else {
            throw DomainError.sinPermiso("cancelar esta operación")
        }
        try operacion.cambiarEstado(a: .cancelada, por: usuarioId, nota: motivo, fecha: fecha)
        publicacion.liberar(operacion.cantidadAcordada)
        operacion.comisiones = operacion.comisiones.map { comision in
            var anulada = comision
            anulada.estado = .cancelada
            return anulada
        }
    }

    /// Estados a los que una persona puede avanzar manualmente desde la app.
    /// "Entregada" requiere el formulario de pesos y "Cancelada" su propia confirmación.
    static func avancesManuales(de operacion: Operacion) -> [Operacion.Estado] {
        // Con la API, el servidor dice qué pasos aplican.
        if let acciones = operacion.accionesServidor {
            var pasos: [Operacion.Estado] = []
            if acciones.contains("programar") { pasos.append(.programada) }
            if acciones.contains("en_transito") { pasos.append(.enTransito) }
            return pasos
        }
        return operacion.estado.siguientes.filter { $0 != .entregada && $0 != .cancelada }
    }
}
