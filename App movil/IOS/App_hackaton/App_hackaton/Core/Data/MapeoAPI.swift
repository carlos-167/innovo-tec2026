//
//  MapeoAPI.swift
//  LÜMA (EcoCircular)
//
//  Formato JSON de la API (DTO) y su conversión a los modelos de la app.
//  Los montos llegan como texto ("3145.00") y se convierten a Decimal.
//

import Foundation

// MARK: - DTO (lo que manda Django)

nonisolated struct LoginDTO: Decodable {
    let token: String
    let usuario: UsuarioDTO
}

nonisolated struct EmpresaDTO: Decodable {
    let id: Int
    let nombre: String
    let razonSocial: String
    let rfc: String
    let municipio: String
    let estadoGeo: String
    let estadoVerificacion: String
}

nonisolated struct UsuarioDTO: Decodable {
    let id: Int
    let email: String
    let nombre: String
    let roles: [String]
    let empresas: [EmpresaDTO]
    let membresia: MembresiaDTO?
}

nonisolated struct MaterialDTO: Decodable {
    let id: Int
    let nombre: String
    let unidad: String
    let categoriaNombre: String
}

nonisolated struct CategoriaDTO: Decodable {
    let id: Int
    let nombre: String
    let tipo: String
    let materiales: [MaterialDTO]
}

nonisolated struct PublicacionDTO: Decodable {
    let id: Int
    let titulo: String
    let descripcion: String
    let material: MaterialDTO
    let cantidad: String
    let cantidadReservada: String
    let unidad: String
    let estadoFisico: String
    let modalidad: String
    let precioUnitario: String
    let municipio: String
    let estadoGeo: String
    let tipoRecoleccion: String
    let frecuencia: String
    let estado: String
    let propietarioNombre: String
    let esMia: Bool
    let creada: String
    let foto: String?
}

nonisolated struct SolicitudDTO: Decodable {
    let id: Int
    let publicacion: Int
    let publicacionTitulo: String
    let unidad: String
    let solicitanteNombre: String
    let cantidad: String
    let precioPropuesto: String
    let mensaje: String
    let estado: String
    let creada: String
}

nonisolated struct ComisionDTO: Decodable {
    let porcentaje: String
    let base: String
    let monto: String
    let estado: String
}

nonisolated struct HistorialDTO: Decodable {
    let estadoAnterior: String
    let estadoNuevo: String
    let nota: String
    let fecha: String
}

nonisolated struct OperacionDTO: Decodable {
    let id: Int
    let folio: String
    let publicacion: Int
    let publicacionTitulo: String
    let tipo: String
    let miRol: String?
    let generadorNombre: String
    let compradorNombre: String
    let unidad: String
    let precioUnitario: String
    let cantidadAcordada: String
    let cantidadEntregada: String?
    let cantidadAceptada: String?
    let cantidadAprovechada: String?
    let miPorcentaje: String?
    let miComision: ComisionDTO?
    let modalidadCobro: String
    let estado: String
    let creada: String
    let historial: [HistorialDTO]
    let acciones: [String]
}

nonisolated struct AlimentoDTO: Decodable {
    let id: Int
    let nombre: String
    let tipoAlimentoDisplay: String
    let cantidadKg: String
    let fechaCaducidad: String?
    let fechaConsumoPreferente: String?
    let conservacion: String
    let indicacionesConservacion: String
    let modalidad: String
    let precioPorKg: String
    let horarioEntrega: String
    let estado: String
    let establecimientoNombre: String
    let empresa: Int?
    let esMio: Bool
    let soyReceptor: Bool
    let creada: String
    let foto: String?
}

// MARK: - Fechas

nonisolated struct NotificacionDTO: Decodable {
    let id: Int
    let tipo: String
    let titulo: String
    let mensaje: String
    let operacionId: Int?
    let publicacionId: Int?
    let creadaEn: String
}

nonisolated enum FechaAPI {
    /// Acepta "2026-11-30T20:32:10.123456-06:00", "...Z" y "2026-11-30".
    static func fecha(_ texto: String?) -> Date? {
        guard let texto, !texto.isEmpty else { return nil }
        let sinFraccion = texto.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        if let completa = ISO8601DateFormatter().date(from: sinFraccion) { return completa }
        return formatoDia.date(from: texto)
    }

    /// "2026-11-30" para enviar fechas sin hora.
    static func dia(_ fecha: Date) -> String { formatoDia.string(from: fecha) }

    private static var formatoDia: DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }
}

// MARK: - Conversión a modelos

nonisolated enum MapeoAPI {

    static func decimal(_ texto: String?) -> Decimal? {
        guard let texto, !texto.isEmpty else { return nil }
        return Decimal(string: texto, locale: Locale(identifier: "en_US_POSIX"))
    }

    static func decimal0(_ texto: String?) -> Decimal { decimal(texto) ?? 0 }

    /// Dirección completa de una foto ("https://…" o "/media/…"); nil si no hay.
    static func urlFoto(_ texto: String?) -> URL? {
        guard let texto, !texto.isEmpty else { return nil }
        var direccion = texto
        // Detrás del proxy de Render el servidor podría anunciar http; iOS solo permite https.
        if direccion.hasPrefix("http://"), !direccion.contains("127.0.0.1") {
            direccion = "https://" + direccion.dropFirst("http://".count)
        }
        if direccion.hasPrefix("http") { return URL(string: direccion) }
        return URL(string: direccion, relativeTo: ConfiguracionAPI.urlBase)?.absoluteURL
    }

    // Unidades: la API usa "lt" para litros.
    static func unidad(_ codigo: String) -> Unidad {
        codigo == "lt" ? .l : (Unidad(rawValue: codigo) ?? .kg)
    }

    static func codigo(_ unidad: Unidad) -> String {
        unidad == .l ? "lt" : unidad.rawValue
    }

    static func usuario(_ d: UsuarioDTO) -> Usuario {
        let empresas = d.empresas.map { e in
            Empresa(id: e.id, razonSocial: e.razonSocial, nombreComercial: e.nombre, rfc: e.rfc,
                    estado: e.estadoGeo, municipio: e.municipio,
                    verificacion: Empresa.Verificacion(rawValue: e.estadoVerificacion) ?? .pendiente)
        }
        let principal = empresas.first { $0.verificacion == .aprobada } ?? empresas.first
        return Usuario(id: d.id, nombre: d.nombre, email: d.email,
                       roles: d.roles.compactMap(RolCodigo.init(rawValue:)), empresa: principal, empresas: empresas,
                       membresia: d.membresia.map(MapeoAPI.membresia))
    }

    static func clasificacion(tipoCategoria: String) -> Material.Clasificacion {
        switch tipoCategoria {
        case "reutilizable": .reutilizable
        case "especializada": .especializado
        default: .residuo
        }
    }

    static func material(_ d: MaterialDTO, clasificacion: Material.Clasificacion) -> Material {
        Material(id: d.id, nombre: d.nombre, categoria: d.categoriaNombre,
                 clasificacion: clasificacion, unidad: unidad(d.unidad))
    }

    // Publicaciones: la API usa "pendiente" y otros códigos de recolección/frecuencia.
    static func estadoPublicacion(_ codigo: String) -> Publicacion.Estado {
        codigo == "pendiente" ? .pendienteRevision : (Publicacion.Estado(rawValue: codigo) ?? .borrador)
    }

    static func recoleccion(_ codigo: String) -> Publicacion.Recoleccion {
        switch codigo {
        case "entrega_generador": .generador
        case "operador": .logistica
        default: .comprador
        }
    }

    static func codigo(_ recoleccion: Publicacion.Recoleccion) -> String {
        switch recoleccion {
        case .comprador: "recoge_comprador"
        case .generador: "entrega_generador"
        case .logistica: "operador"
        }
    }

    static func publicacion(_ d: PublicacionDTO, yo: Int, material: Material) -> Publicacion {
        Publicacion(
            id: d.id,
            usuarioId: d.esMia ? yo : -1,
            oferente: d.propietarioNombre,
            material: material,
            titulo: d.titulo,
            descripcion: d.descripcion,
            modalidad: Modalidad(rawValue: d.modalidad) ?? .venta,
            estadoFisico: Publicacion.EstadoFisico(rawValue: d.estadoFisico) ?? .solido,
            cantidadTotal: decimal0(d.cantidad),
            cantidadReservada: decimal0(d.cantidadReservada),
            unidad: unidad(d.unidad),
            precioUnitario: decimal0(d.precioUnitario),
            estado: estadoPublicacion(d.estado),
            recoleccion: recoleccion(d.tipoRecoleccion),
            frecuencia: d.frecuencia.isEmpty ? .unica : .recurrente,
            estadoEntidad: d.estadoGeo,
            municipio: d.municipio,
            creadaEn: FechaAPI.fecha(d.creada) ?? .now,
            fotoURL: urlFoto(d.foto)
        )
    }

    /// `recibida`: la recibí yo (soy quien publicó); si no, la envié yo.
    static func solicitud(_ d: SolicitudDTO, yo: Int, recibida: Bool) -> Solicitud {
        let estado: Solicitud.Estado = d.estado == "pendiente" ? .enviada : (Solicitud.Estado(rawValue: d.estado) ?? .enviada)
        return Solicitud(
            id: d.id,
            publicacionId: d.publicacion,
            publicacionTitulo: d.publicacionTitulo,
            generadorId: recibida ? yo : -1,
            solicitanteId: recibida ? -1 : yo,
            solicitanteNombre: d.solicitanteNombre,
            cantidadSolicitada: decimal0(d.cantidad),
            precioPropuesto: decimal0(d.precioPropuesto),
            unidad: unidad(d.unidad),
            mensaje: d.mensaje,
            estado: estado,
            creadaEn: FechaAPI.fecha(d.creada) ?? .now
        )
    }

    /// La API solo revela MI papel y MI comisión (RNF-013); la contraparte queda con id -1.
    static func operacion(_ d: OperacionDTO, yo: Int) -> Operacion {
        let soyGenerador = d.miRol == "generador"
        let soyComprador = d.miRol == "comprador"
        let unidadOp = unidad(d.unidad)
        let creada = FechaAPI.fecha(d.creada) ?? .now
        let miPorcentaje = decimal0(d.miPorcentaje)

        var pesos: [RegistroPeso] = [
            RegistroPeso(etapa: .acordada, cantidad: decimal0(d.cantidadAcordada), unidad: unidadOp, registradoPor: nil, fecha: creada)
        ]
        let etapas: [(RegistroPeso.Etapa, String?)] = [
            (.entregada, d.cantidadEntregada), (.aceptada, d.cantidadAceptada), (.aprovechada, d.cantidadAprovechada),
        ]
        for (etapa, texto) in etapas {
            if let cantidad = decimal(texto) {
                pesos.append(RegistroPeso(etapa: etapa, cantidad: cantidad, unidad: unidadOp, registradoPor: nil, fecha: creada))
            }
        }

        let comisiones: [Comision] = d.miComision.map { c in
            [Comision(parte: soyGenerador ? .generador : .comprador,
                      porcentaje: decimal0(c.porcentaje), base: decimal0(c.base), monto: decimal0(c.monto),
                      estado: Comision.Estado(rawValue: c.estado) ?? .calculada)]
        } ?? []

        let historial = d.historial.map { h in
            Operacion.CambioEstado(anterior: Operacion.Estado(rawValue: h.estadoAnterior),
                                   nuevo: Operacion.Estado(rawValue: h.estadoNuevo) ?? .aceptada,
                                   usuarioId: nil, nota: h.nota, fecha: FechaAPI.fecha(h.fecha) ?? creada)
        }

        return Operacion(
            id: d.id,
            folio: d.folio,
            publicacionId: d.publicacion,
            publicacionTitulo: d.publicacionTitulo,
            solicitudId: nil,
            modalidad: Modalidad(rawValue: d.tipo) ?? .venta,
            generadorId: soyGenerador ? yo : -1,
            generadorNombre: d.generadorNombre,
            compradorId: soyComprador ? yo : -1,
            compradorNombre: d.compradorNombre,
            unidad: unidadOp,
            precioUnitario: decimal0(d.precioUnitario),
            cantidadAcordada: decimal0(d.cantidadAcordada),
            cantidadEntregada: decimal(d.cantidadEntregada),
            cantidadAceptada: decimal(d.cantidadAceptada),
            porcentajeGenerador: soyGenerador ? miPorcentaje : 0,
            porcentajeComprador: soyComprador ? miPorcentaje : 0,
            modalidadCobro: Operacion.ModalidadCobro(rawValue: d.modalidadCobro) ?? .directo,
            estado: Operacion.Estado(rawValue: d.estado) ?? .aceptada,
            historial: historial,
            pesos: pesos,
            comisiones: comisiones,
            creadaEn: creada,
            accionesServidor: d.acciones
        )
    }

    // Alimentos: la API tiene más estados que la app; se agrupan por lo que significan.
    static func estadoAlimento(_ codigo: String) -> PublicacionAlimento.Estado {
        switch codigo {
        case "publicada": .disponible
        case "solicitada": .reservado
        case "entregada": .entregado
        case "vencida", "no_aprovechada": .vencido
        case "rechazada", "cancelada": .cancelado
        default: .borrador // pendiente de moderación
        }
    }

    static func alimento(_ d: AlimentoDTO, yo: Int) -> PublicacionAlimento {
        var instrucciones = d.indicacionesConservacion
        if !d.horarioEntrega.isEmpty {
            instrucciones += (instrucciones.isEmpty ? "" : "\n") + "Horario de entrega: \(d.horarioEntrega)"
        }
        return PublicacionAlimento(
            id: d.id,
            establecimientoId: d.empresa ?? -1,
            establecimiento: d.establecimientoNombre,
            publicadoPorId: d.esMio ? yo : -1,
            nombre: d.nombre,
            categoria: d.tipoAlimentoDisplay,
            cantidad: decimal0(d.cantidadKg),
            unidad: .kg,
            modalidad: PublicacionAlimento.Modalidad(rawValue: d.modalidad) ?? .donacion,
            precioUnitario: decimal0(d.precioPorKg),
            fechaCaducidad: FechaAPI.fecha(d.fechaCaducidad),
            fechaConsumoPreferente: FechaAPI.fecha(d.fechaConsumoPreferente),
            conservacion: PublicacionAlimento.Conservacion(rawValue: d.conservacion),
            instrucciones: instrucciones,
            ventanaInicio: nil,
            ventanaFin: nil,
            estado: estadoAlimento(d.estado),
            reservadoPorId: d.soyReceptor ? yo : nil,
            creadaEn: FechaAPI.fecha(d.creada) ?? .now,
            fotoURL: urlFoto(d.foto)
        )
    }

    /// La app pide la categoría como texto libre; la API usa códigos fijos.
    static func tipoAlimento(_ categoria: String) -> String {
        let c = categoria.lowercased().folding(options: .diacriticInsensitive, locale: .current)
        if c.contains("pan") { return "panaderia" }
        if c.contains("fruta") || c.contains("verdura") { return "frutas_verduras" }
        if c.contains("lact") || c.contains("leche") || c.contains("yogur") || c.contains("queso") { return "lacteos" }
        if c.contains("carne") || c.contains("pollo") || c.contains("pescado") { return "carnes" }
        if c.contains("abarrote") || c.contains("enlatado") || c.contains("seco") { return "abarrotes" }
        if c.contains("prepar") || c.contains("comida") || c.contains("guisado") { return "preparados" }
        return "otro"
    }
}
