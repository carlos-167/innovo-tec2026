//
//  Usuario.swift
//  EcoCircular
//
//  Espejo de apps/accounts/models.py (Usuario, Rol, Empresa).
//

import Foundation

nonisolated enum RolCodigo: String, Codable, CaseIterable, Sendable {
    case superadmin = "R01"
    case adminOperativo = "R02"
    case adminFinanciero = "R03"
    case generador = "R04"
    case comprador = "R05"
    case gestor = "R06"
    case operadorLogistico = "R07"
    case particular = "R08"
    case editor = "R09"

    var nombre: String {
        switch self {
        case .superadmin: "Superadministrador"
        case .adminOperativo: "Administrador operativo"
        case .adminFinanciero: "Administrador financiero"
        case .generador: "Generador"
        case .comprador: "Comprador"
        case .gestor: "Gestor"
        case .operadorLogistico: "Operador logístico"
        case .particular: "Usuario particular"
        case .editor: "Editor de contenido"
        }
    }
}

nonisolated struct Empresa: Identifiable, Hashable, Codable, Sendable {
    nonisolated enum Verificacion: String, Codable, Sendable, EstadoMostrable {
        case pendiente
        case enRevision = "en_revision"
        case aprobada, rechazada, suspendida

        var etiqueta: String {
            switch self {
            case .pendiente: "Pendiente"
            case .enRevision: "En revisión"
            case .aprobada: "Verificada"
            case .rechazada: "Rechazada"
            case .suspendida: "Suspendida"
            }
        }

        var tono: Tono {
            switch self {
            case .pendiente, .enRevision: .aviso
            case .aprobada: .exito
            case .rechazada, .suspendida: .peligro
            }
        }
    }

    let id: Int
    var razonSocial: String
    var nombreComercial: String
    var rfc: String
    var estado: String
    var municipio: String
    var verificacion: Verificacion
}

nonisolated struct Usuario: Identifiable, Hashable, Sendable {
    let id: Int
    var nombre: String
    var email: String
    var roles: [RolCodigo]
    /// Empresa principal: la primera verificada (o la primera, si ninguna lo está).
    var empresa: Empresa?
    /// Todas las empresas a las que pertenece.
    var empresas: [Empresa] = []
    /// Estado de la membresía (nil si el servidor no la manda).
    var membresia: Membresia?

    /// true si la cuenta necesita pagar la membresía antes de usar la app.
    var bloqueadoPorMembresia: Bool { membresia?.bloquea ?? false }

    /// Empresas a cuyo nombre puede publicar (las verificadas).
    var empresasVerificadas: [Empresa] { empresas.filter { $0.verificacion == .aprobada } }

    /// Los usuarios particulares (R08) pueden publicar a su nombre; los demás, solo a nombre de una empresa.
    var puedePublicarSinEmpresa: Bool { roles.contains(.particular) }

    /// R04 "Publicar recursos disponibles" y R08 "Publicar, comprar, donar e intercambiar".
    var puedePublicar: Bool {
        roles.contains { [.generador, .particular, .superadmin].contains($0) }
    }

    /// R05 comprador, R06 gestor y R08 particular pueden solicitar materiales.
    var puedeSolicitar: Bool {
        roles.contains { [.comprador, .gestor, .particular, .superadmin].contains($0) }
    }

    /// Los alimentos se publican a nombre de un establecimiento (Empresa) verificado.
    var puedePublicarAlimentos: Bool {
        puedePublicar && empresa?.verificacion == .aprobada
    }

    var nombreVisible: String { empresa?.nombreComercial ?? nombre }
}
