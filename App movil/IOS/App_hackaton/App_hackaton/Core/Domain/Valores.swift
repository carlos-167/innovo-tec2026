//
//  Valores.swift
//  LÜMA (EcoCircular)
//
//  LÜMA ya no cobra comisiones (el ingreso es la membresía). Aquí solo queda
//  el cálculo del valor comercial, igual que en apps/operaciones/models.py:
//
//      V = Q × P   (Q = cantidad ACEPTADA, P = precio acordado)
//

import Foundation

nonisolated enum Valores {
    static func valorComercial(cantidad: Decimal, precio: Decimal) -> Decimal {
        (cantidad * precio).redondeado()
    }
}
