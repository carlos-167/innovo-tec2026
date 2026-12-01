//
//  DomainError.swift
//  EcoCircular
//
//  Errores de negocio. Los mensajes son los que verá la persona usuaria.
//

import Foundation

nonisolated enum DomainError: LocalizedError, Equatable, Sendable {
    case sesionRequerida
    case credencialesInvalidas
    case noEncontrado(String)
    case sinPermiso(String)
    case cantidadNoPositiva
    case excedeDisponible(disponible: Decimal, unidad: Unidad)
    case ventaSinPrecio
    case datosIncompletos([String])
    case publicacionNoVisible
    case propiaPublicacion
    case solicitudNoAbierta
    case transicionInvalida(desde: Operacion.Estado, hacia: Operacion.Estado)
    case entregaNoPermitida(Operacion.Estado)
    case entregaExcedeAcordado(acordado: Decimal, unidad: Unidad)
    case aceptadaExcedeEntregada
    case sinEntregaConfirmada
    case aprovechadaExcedeAceptada
    case alimentoNoDisponible
    case alimentoVencido

    var errorDescription: String? {
        switch self {
        case .sesionRequerida:
            "Inicia sesión para continuar."
        case .credencialesInvalidas:
            "Usuario o contraseña incorrectos."
        case .noEncontrado(let que):
            "No encontramos \(que)."
        case .sinPermiso(let accion):
            "Tu cuenta no tiene permiso para \(accion)."
        case .cantidadNoPositiva:
            "La cantidad debe ser mayor que cero."
        case .excedeDisponible(let disponible, let unidad):
            "Solo hay \(disponible.con(unidad)) disponibles."
        case .ventaSinPrecio:
            "Una venta requiere un precio mayor que cero."
        case .datosIncompletos(let errores):
            errores.joined(separator: "\n")
        case .publicacionNoVisible:
            "Esta publicación ya no está disponible para solicitudes."
        case .propiaPublicacion:
            "No puedes solicitar tu propia publicación."
        case .solicitudNoAbierta:
            "La solicitud ya fue atendida."
        case .transicionInvalida(let desde, let hacia):
            "Una operación «\(desde.etiqueta)» no puede pasar a «\(hacia.etiqueta)»."
        case .entregaNoPermitida(let estado):
            "No se puede confirmar la entrega de una operación «\(estado.etiqueta)»."
        case .entregaExcedeAcordado(let acordado, let unidad):
            "La cantidad entregada no puede superar lo acordado (\(acordado.con(unidad)))."
        case .aceptadaExcedeEntregada:
            "La cantidad aceptada no puede ser mayor que la entregada."
        case .sinEntregaConfirmada:
            "Primero confirma la entrega y la cantidad aceptada."
        case .aprovechadaExcedeAceptada:
            "Lo aprovechado no puede superar la cantidad aceptada."
        case .alimentoNoDisponible:
            "Este alimento ya no está disponible."
        case .alimentoVencido:
            "Un alimento vencido no puede publicarse ni entregarse como apto para consumo."
        }
    }
}
