//
//  Decimal+Eco.swift
//  EcoCircular
//
//  Dinero y cantidades se manejan SIEMPRE como Decimal (igual que DecimalField
//  en Django) para no arrastrar errores de punto flotante en las comisiones.
//

import Foundation

nonisolated extension Decimal {
    /// Redondeo a `escala` decimales, mitad hacia arriba (equivale a ROUND_HALF_UP de Python).
    func redondeado(_ escala: Int = 2) -> Decimal {
        var origen = self
        var resultado = Decimal()
        NSDecimalRound(&resultado, &origen, escala, .plain)
        return resultado
    }

    /// Solo para graficar (Swift Charts trabaja con Double). Nunca para cálculos.
    var comoDouble: Double { NSDecimalNumber(decimal: self).doubleValue }

    /// Formato de moneda en pesos mexicanos: "$3,145.00".
    var mxn: String {
        formatted(.currency(code: "MXN").locale(Locale(identifier: "es_MX")))
    }

    /// Número con hasta 3 decimales: "1,000", "12.5".
    var numero: String {
        formatted(.number.precision(.fractionLength(0...3)).locale(Locale(identifier: "es_MX")))
    }

    /// Cantidad con su unidad: "370 kg".
    func con(_ unidad: Unidad) -> String { "\(numero) \(unidad.simbolo)" }

    /// Porcentaje legible: "5 %".
    var porcentaje: String { "\(numero) %" }
}
