//
//  Comisiones.swift
//  EcoCircular
//
//  Espejo de apps/operations/services.py (sección 3.2 del documento):
//
//      V  = Q × P          (Q = cantidad ACEPTADA, P = precio acordado)
//      Cg = V × Tg / 100
//      Cc = V × Tc / 100
//      I  = Cg + Cc
//
//  Son funciones puras: sin estado ni red, por eso se prueban fácilmente.
//

import Foundation

/// Tarifas vigentes (COMISION_*_DEFECTO en config/settings.py).
/// TODO RN-004: resolver por categoría de material, tipo de usuario o acuerdo.
nonisolated enum Tarifas {
    static let generador: Decimal = 5
    static let comprador: Decimal = 5
}

nonisolated enum Comisiones {

    static func valorComercial(cantidad: Decimal, precio: Decimal) -> Decimal {
        (cantidad * precio).redondeado()
    }

    static func comision(valor: Decimal, porcentaje: Decimal) -> Decimal {
        (valor * porcentaje / 100).redondeado()
    }

    /// Crea o recalcula las dos comisiones de una operación.
    ///
    /// - RN-005: la base es la cantidad aceptada; sin ella no se calcula.
    /// - RN-006/007: donación e intercambio no generan comisión.
    /// - RN-008: una operación cancelada no genera comisiones definitivas.
    /// - Si ya existían, se conserva su estado (calculada, exigible…).
    static func calcular(para operacion: Operacion) -> [Comision] {
        guard operacion.modalidad.generaComision,
              operacion.estado != .cancelada,
              let aceptada = operacion.cantidadAceptada
        else { return [] }

        let base = valorComercial(cantidad: aceptada, precio: operacion.precioUnitario)
        let partes: [(Comision.Parte, Decimal)] = [
            (.generador, operacion.porcentajeGenerador),
            (.comprador, operacion.porcentajeComprador),
        ]
        return partes.map { parte, porcentaje in
            let previa = operacion.comisiones.first { $0.parte == parte }
            return Comision(
                parte: parte,
                porcentaje: porcentaje,
                base: base,
                monto: comision(valor: base, porcentaje: porcentaje),
                estado: previa?.estado ?? .calculada
            )
        }
    }

    /// I = Cg + Cc
    static func ingresoPorIntermediacion(_ comisiones: [Comision]) -> Decimal {
        comisiones.reduce(0) { $0 + $1.monto }
    }
}
