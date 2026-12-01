//
//  DeteccionMaterial.swift
//  EcoCircular
//
//  Sugerencia de la IA a partir de una foto (POST /api/v1/ia/detectar-material/).
//

import Foundation

nonisolated struct DeteccionMaterial: Hashable, Sendable {
    enum Confianza: String, Sendable {
        case alta, media, baja
        var etiqueta: String { rawValue }
    }

    /// nil si ningún material del catálogo coincide.
    let materialId: Int?
    let material: String
    let categoria: String
    let unidad: Unidad?
    /// Pista cuando no hubo coincidencia, p. ej. «Vidrio».
    let categoriaSugerida: String
    let confianza: Confianza
    let queSeVe: String
    let titulo: String
    let descripcion: String
    let estadoFisico: Publicacion.EstadoFisico?
}

nonisolated struct DeteccionMaterialDTO: Decodable {
    let materialId: Int?
    let material: String
    let categoria: String
    let unidad: String
    let categoriaSugerida: String
    let confianza: String
    let queSeVe: String
    let titulo: String
    let descripcion: String
    let estadoFisico: String

    var modelo: DeteccionMaterial {
        DeteccionMaterial(
            materialId: materialId, material: material, categoria: categoria,
            unidad: unidad.isEmpty ? nil : MapeoAPI.unidad(unidad),
            categoriaSugerida: categoriaSugerida,
            confianza: DeteccionMaterial.Confianza(rawValue: confianza) ?? .baja,
            queSeVe: queSeVe, titulo: titulo, descripcion: descripcion,
            estadoFisico: Publicacion.EstadoFisico(rawValue: estadoFisico)
        )
    }
}
