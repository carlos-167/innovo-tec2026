//
//  Alimento.swift
//  EcoCircular
//
//  Espejo de apps/food/models.py
//
//  Reglas: no se publican alimentos vencidos como aptos, se distingue
//  caducidad de consumo preferente y se rechazan publicaciones sin datos
//  de conservación.
//

import Foundation

nonisolated struct PublicacionAlimento: Identifiable, Hashable, Codable, Sendable {

    nonisolated enum Modalidad: String, Codable, CaseIterable, Identifiable, Sendable {
        case donacion
        case ventaDescuento = "venta_descuento"
        var id: String { rawValue }
        var etiqueta: String { self == .donacion ? "Donación" : "Venta con descuento" }
    }

    nonisolated enum Conservacion: String, Codable, CaseIterable, Identifiable, Sendable {
        case ambiente, refrigerado, congelado
        var id: String { rawValue }
        var etiqueta: String {
            switch self {
            case .ambiente: "Temperatura ambiente"
            case .refrigerado: "Refrigerado"
            case .congelado: "Congelado"
            }
        }
        var icono: String {
            switch self {
            case .ambiente: "thermometer.medium"
            case .refrigerado: "thermometer.snowflake"
            case .congelado: "snowflake"
            }
        }
    }

    nonisolated enum Estado: String, Codable, CaseIterable, Sendable, EstadoMostrable {
        case borrador, disponible, reservado, entregado, vencido, cancelado

        var etiqueta: String {
            switch self {
            case .borrador: "Borrador"
            case .disponible: "Disponible"
            case .reservado: "Reservado"
            case .entregado: "Entregado"
            case .vencido: "Vencido / no recuperado"
            case .cancelado: "Cancelado"
            }
        }

        var tono: Tono {
            switch self {
            case .borrador, .cancelado: .neutro
            case .disponible: .exito
            case .reservado: .info
            case .entregado: .exito
            case .vencido: .peligro
            }
        }
    }

    let id: Int
    var establecimientoId: Int
    var establecimiento: String
    var publicadoPorId: Int
    var nombre: String
    var categoria: String
    var cantidad: Decimal
    var unidad: Unidad
    var modalidad: Modalidad
    var precioUnitario: Decimal
    var fechaCaducidad: Date?
    var fechaConsumoPreferente: Date?
    var conservacion: Conservacion?
    var instrucciones: String
    var ventanaInicio: Date?
    var ventanaFin: Date?
    var estado: Estado
    var reservadoPorId: Int?
    var creadaEn: Date
    /// Foto del alimento. nil si no tiene.
    var fotoURL: URL? = nil

    /// Solo la CADUCIDAD vencida bloquea; el consumo preferente vencido no.
    func estaCaducado(hoy: Date = .now, calendario: Calendar = .current) -> Bool {
        guard let caducidad = fechaCaducidad else { return false }
        return calendario.startOfDay(for: caducidad) < calendario.startOfDay(for: hoy)
    }

    /// Un alimento "disponible" cuya caducidad ya pasó se muestra y trata como vencido.
    func estadoEfectivo(hoy: Date = .now, calendario: Calendar = .current) -> Estado {
        if estado == .disponible && estaCaducado(hoy: hoy, calendario: calendario) { return .vencido }
        return estado
    }

    func puedeSolicitarse(hoy: Date = .now) -> Bool { estadoEfectivo(hoy: hoy) == .disponible }
}

// MARK: - Borrador de alimento (formulario)

nonisolated struct NuevoAlimento: Hashable, Sendable {

    nonisolated enum Campo: Hashable, Sendable {
        case nombre, categoria, cantidad, precio, conservacion, fechas, ventana
    }

    var nombre = ""
    var categoria = ""
    var cantidad: Decimal = 0
    var unidad: Unidad = .kg
    var modalidad: PublicacionAlimento.Modalidad = .donacion
    var precioUnitario: Decimal = 0
    var conservacion: PublicacionAlimento.Conservacion?
    var instrucciones = ""
    var fechaCaducidad: Date?
    var fechaConsumoPreferente: Date?
    var ventanaInicio: Date?
    var ventanaFin: Date?

    /// Mismas reglas que `PublicacionAlimento.clean()` en Django, más las del formulario.
    func validar(hoy: Date = .now, calendario: Calendar = .current) -> [Campo: String] {
        var errores: [Campo: String] = [:]
        if nombre.trimmingCharacters(in: .whitespaces).isEmpty {
            errores[.nombre] = "Escribe el nombre del alimento."
        }
        if categoria.trimmingCharacters(in: .whitespaces).isEmpty {
            errores[.categoria] = "Indica la categoría (panadería, lácteos, frutas…)."
        }
        if cantidad <= 0 {
            errores[.cantidad] = "La cantidad debe ser mayor que cero."
        }
        if modalidad == .ventaDescuento && precioUnitario <= 0 {
            errores[.precio] = "La venta con descuento requiere un precio."
        }
        if conservacion == nil {
            errores[.conservacion] = "Indica cómo debe conservarse el alimento."
        }
        if fechaCaducidad == nil && fechaConsumoPreferente == nil {
            errores[.fechas] = "Indica fecha de caducidad o de consumo preferente."
        }
        if let caducidad = fechaCaducidad,
           calendario.startOfDay(for: caducidad) < calendario.startOfDay(for: hoy) {
            errores[.fechas] = "Un alimento vencido no puede publicarse como apto para consumo."
        }
        if let inicio = ventanaInicio, let fin = ventanaFin, fin <= inicio {
            errores[.ventana] = "El fin del horario de entrega debe ser posterior al inicio."
        }
        return errores
    }

    var precioNormalizado: Decimal { modalidad == .ventaDescuento ? precioUnitario : 0 }
}
