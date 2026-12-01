//
//  Catalogo.swift
//  EcoCircular
//
//  Espejo de apps/catalog/models.py
//

import Foundation

/// Cómo se pinta un estado en la interfaz (badge).
nonisolated enum Tono: Sendable {
    case neutro, info, aviso, exito, peligro
}

/// Todo estado que se muestra como badge.
nonisolated protocol EstadoMostrable {
    var etiqueta: String { get }
    var tono: Tono { get }
}

nonisolated enum Unidad: String, Codable, CaseIterable, Identifiable, Sendable {
    case kg, ton, pza, l, m3

    var id: String { rawValue }

    var nombre: String {
        switch self {
        case .kg: "Kilogramo"
        case .ton: "Tonelada"
        case .pza: "Pieza"
        case .l: "Litro"
        case .m3: "Metro cúbico"
        }
    }

    var simbolo: String {
        switch self {
        case .kg: "kg"
        case .ton: "t"
        case .pza: "pza"
        case .l: "L"
        case .m3: "m³"
        }
    }

    /// Factor para convertir a kg en estadísticas. `nil` si no es unidad de masa
    /// (piezas, litros y m³ no se suman a los kg recuperados).
    var factorKg: Decimal? {
        switch self {
        case .kg: 1
        case .ton: 1000
        case .pza, .l, .m3: nil
        }
    }
}

nonisolated struct Material: Identifiable, Hashable, Codable, Sendable {
    nonisolated enum Clasificacion: String, Codable, CaseIterable, Sendable {
        case residuo, reutilizable, especializado

        var etiqueta: String {
            switch self {
            case .residuo: "Residuo comercializable"
            case .reutilizable: "Producto reutilizable"
            case .especializado: "Requiere gestión especializada"
            }
        }
    }

    let id: Int
    var nombre: String
    var categoria: String
    var clasificacion: Clasificacion
    var unidad: Unidad
}
