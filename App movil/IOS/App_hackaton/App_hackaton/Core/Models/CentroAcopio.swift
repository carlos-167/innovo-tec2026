//
//  CentroAcopio.swift
//  LÜMA (EcoCircular)
//
//  Centros de acopio del mapa (los captura la administración en /panel/centros/).
//  Disponible también en el plan gratuito.
//

import CoreLocation
import Foundation
import SwiftUI

nonisolated struct CentroAcopio: Identifiable, Hashable, Sendable {
    nonisolated enum Tipo: String, CaseIterable, Identifiable, Sendable {
        case acopio
        case recicladora
        case puntoLimpio = "punto_limpio"
        case alimentos

        var id: String { rawValue }
        var etiqueta: String {
            switch self {
            case .acopio: "Centro de acopio"
            case .recicladora: "Recicladora"
            case .puntoLimpio: "Punto limpio"
            case .alimentos: "Banco de alimentos"
            }
        }
        var icono: String {
            switch self {
            case .acopio: "shippingbox.fill"
            case .recicladora: "arrow.3.trianglepath"
            case .puntoLimpio: "trash.fill"
            case .alimentos: "fork.knife"
            }
        }
    }

    let id: Int
    var nombre: String
    var tipo: Tipo
    var descripcion: String
    var direccion: String
    var municipio: String
    var estadoGeo: String
    var latitud: Double
    var longitud: Double
    var categorias: [String]
    var horario: String
    var telefono: String
    var sitioWeb: URL?

    var coordenada: CLLocationCoordinate2D { .init(latitude: latitud, longitude: longitud) }
}

/// Respuesta de GET /centros/: estados para el selector (Hidalgo y CDMX primero) y los centros.
nonisolated struct MapaCentros: Sendable {
    var entidades: [String]
    var centros: [CentroAcopio]
}

// MARK: - DTO

nonisolated struct CentrosDTO: Decodable {
    struct CentroDTO: Decodable {
        let id: Int
        let nombre: String
        let tipo: String
        let descripcion: String
        let direccion: String
        let municipio: String
        let estadoGeo: String
        let latitud: Double
        let longitud: Double
        let categorias: [String]
        let horario: String
        let telefono: String
        let sitioWeb: String
    }

    let entidades: [String]
    let centros: [CentroDTO]
}

extension MapeoAPI {
    nonisolated static func mapaCentros(_ d: CentrosDTO) -> MapaCentros {
        MapaCentros(entidades: d.entidades, centros: d.centros.map { c in
            CentroAcopio(id: c.id, nombre: c.nombre, tipo: CentroAcopio.Tipo(rawValue: c.tipo) ?? .acopio,
                         descripcion: c.descripcion, direccion: c.direccion, municipio: c.municipio,
                         estadoGeo: c.estadoGeo, latitud: c.latitud, longitud: c.longitud,
                         categorias: c.categorias, horario: c.horario, telefono: c.telefono,
                         sitioWeb: c.sitioWeb.isEmpty ? nil : URL(string: c.sitioWeb))
        })
    }
}
