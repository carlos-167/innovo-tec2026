//
//  Publicacion.swift
//  EcoCircular
//
//  Espejo de apps/marketplace/models.py (Publicacion, Solicitud).
//

import Foundation

nonisolated enum Modalidad: String, Codable, CaseIterable, Identifiable, Sendable {
    case venta, donacion, intercambio

    var id: String { rawValue }

    var etiqueta: String {
        switch self {
        case .venta: "Venta"
        case .donacion: "Donación"
        case .intercambio: "Intercambio"
        }
    }

    /// RN-006: las donaciones no generan comisión porcentual.
    /// RN-007: los intercambios no cobran comisión hasta tener regla de valoración.
    var generaComision: Bool { self == .venta }
}

// MARK: - Publicación

nonisolated struct Publicacion: Identifiable, Hashable, Codable, Sendable {

    nonisolated enum Estado: String, Codable, CaseIterable, Sendable, EstadoMostrable {
        case borrador
        case pendienteRevision = "pendiente_revision"
        case publicada
        case reservadaParcial = "reservada_parcial"
        case reservada, agotada, pausada, rechazada, finalizada

        /// Lo único que aparece en Explorar (VISIBLES en apps/pwa/views.py).
        static let visibles: Set<Estado> = [.publicada, .reservadaParcial]

        var etiqueta: String {
            switch self {
            case .borrador: "Borrador"
            case .pendienteRevision: "Pendiente de revisión"
            case .publicada: "Publicada"
            case .reservadaParcial: "Reservada parcialmente"
            case .reservada: "Reservada"
            case .agotada: "Agotada"
            case .pausada: "Pausada"
            case .rechazada: "Rechazada"
            case .finalizada: "Finalizada"
            }
        }

        var tono: Tono {
            switch self {
            case .borrador, .pausada, .finalizada: .neutro
            case .pendienteRevision, .reservadaParcial: .aviso
            case .publicada: .exito
            case .reservada, .agotada: .info
            case .rechazada: .peligro
            }
        }
    }

    nonisolated enum EstadoFisico: String, Codable, CaseIterable, Identifiable, Sendable {
        case solido, liquido, granel, empacado
        var id: String { rawValue }
        var etiqueta: String {
            switch self {
            case .solido: "Sólido"
            case .liquido: "Líquido"
            case .granel: "A granel"
            case .empacado: "Empacado"
            }
        }
    }

    nonisolated enum Recoleccion: String, Codable, CaseIterable, Identifiable, Sendable {
        case comprador, generador, logistica
        var id: String { rawValue }
        var etiqueta: String {
            switch self {
            case .comprador: "Lo recoge el comprador"
            case .generador: "Lo entrega el generador"
            case .logistica: "Operador logístico"
            }
        }
    }

    nonisolated enum Frecuencia: String, Codable, CaseIterable, Identifiable, Sendable {
        case unica, recurrente
        var id: String { rawValue }
        var etiqueta: String { self == .unica ? "Única" : "Recurrente" }
    }

    let id: Int
    var usuarioId: Int
    var oferente: String
    var material: Material
    var titulo: String
    var descripcion: String
    var modalidad: Modalidad
    var estadoFisico: EstadoFisico
    var cantidadTotal: Decimal
    var cantidadReservada: Decimal
    var unidad: Unidad
    var precioUnitario: Decimal
    var estado: Estado
    var recoleccion: Recoleccion
    var frecuencia: Frecuencia
    var estadoEntidad: String
    var municipio: String
    var creadaEn: Date
    /// Foto del material (la que se tomó al publicar). nil si no tiene.
    var fotoURL: URL? = nil

    var cantidadDisponible: Decimal { cantidadTotal - cantidadReservada }
    var esVisible: Bool { Estado.visibles.contains(estado) }
    var ubicacion: String { [municipio, estadoEntidad].filter { !$0.isEmpty }.joined(separator: ", ") }

    /// Reserva `cantidad` sin superar lo disponible (criterio de aceptación #2).
    /// En el backend esto se hace con `select_for_update`; aquí, en memoria.
    mutating func reservar(_ cantidad: Decimal) throws {
        guard cantidad > 0 else { throw DomainError.cantidadNoPositiva }
        guard cantidad <= cantidadDisponible else {
            throw DomainError.excedeDisponible(disponible: cantidadDisponible, unidad: unidad)
        }
        cantidadReservada += cantidad
        if cantidadReservada == cantidadTotal {
            estado = .reservada
        } else if estado == .publicada {
            estado = .reservadaParcial
        }
    }

    /// Devuelve cantidad reservada cuando una operación se cancela.
    mutating func liberar(_ cantidad: Decimal) {
        cantidadReservada = max(0, cantidadReservada - cantidad)
        if estado == .reservada || estado == .reservadaParcial {
            estado = cantidadReservada > 0 ? .reservadaParcial : .publicada
        }
    }
}

// MARK: - Borrador de publicación (formulario)

nonisolated struct NuevaPublicacion: Hashable, Sendable {
    var materialId: Int?
    var titulo = ""
    var descripcion = ""
    var modalidad: Modalidad = .venta
    var estadoFisico: Publicacion.EstadoFisico = .solido
    var cantidad: Decimal = 0
    var unidad: Unidad = .kg
    var precioUnitario: Decimal = 0
    var recoleccion: Publicacion.Recoleccion = .comprador
    var frecuencia: Publicacion.Frecuencia = .unica
    var estadoEntidad = ""
    var municipio = ""
    /// Empresa (verificada) a cuyo nombre se publica. nil = a nombre propio (solo particulares).
    var empresaId: Int?
    /// Foto en JPEG (ya reducida). Se sube con la publicación y sirve para la detección con IA.
    var foto: Data?

    /// Mismas reglas que el formulario y `Publicacion.clean()` de Django.
    func validar() -> [String] {
        var errores: [String] = []
        if materialId == nil { errores.append("Elige el material.") }
        if titulo.trimmingCharacters(in: .whitespaces).isEmpty { errores.append("Escribe un título.") }
        if cantidad <= 0 { errores.append("La cantidad debe ser mayor que cero.") }
        if modalidad == .venta && precioUnitario <= 0 { errores.append("Una venta requiere un precio mayor que cero.") }
        if precioUnitario < 0 { errores.append("El precio no puede ser negativo.") }
        return errores
    }

    /// Donaciones e intercambios se guardan con precio 0.
    var precioNormalizado: Decimal { modalidad == .venta ? precioUnitario : 0 }
}

// MARK: - Solicitud

nonisolated struct Solicitud: Identifiable, Hashable, Codable, Sendable {

    nonisolated enum Estado: String, Codable, CaseIterable, Sendable, EstadoMostrable {
        case enviada
        case enNegociacion = "en_negociacion"
        case aceptada, rechazada, cancelada

        var etiqueta: String {
            switch self {
            case .enviada: "Enviada"
            case .enNegociacion: "En negociación"
            case .aceptada: "Aceptada"
            case .rechazada: "Rechazada"
            case .cancelada: "Cancelada"
            }
        }

        var tono: Tono {
            switch self {
            case .enviada, .enNegociacion: .aviso
            case .aceptada: .exito
            case .rechazada: .peligro
            case .cancelada: .neutro
            }
        }
    }

    let id: Int
    var publicacionId: Int
    var publicacionTitulo: String
    var generadorId: Int
    var solicitanteId: Int
    var solicitanteNombre: String
    var cantidadSolicitada: Decimal
    var precioPropuesto: Decimal
    var unidad: Unidad
    var mensaje: String
    var estado: Estado
    var creadaEn: Date

    var estaAbierta: Bool { estado == .enviada || estado == .enNegociacion }
}
