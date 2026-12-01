//
//  APIEcoRepository.swift
//  LÜMA (EcoCircular)
//
//  Implementación real del repositorio contra la API de Django (/api/v1/).
//  Las reglas las valida el servidor; aquí solo se llama y se traduce.
//

import Foundation

final class APIEcoRepository: EcoRepository {

    private let cliente: ClienteAPI
    private var yo: Usuario?
    /// Clasificación de cada material (viene en el catálogo, no en la publicación).
    private var clasificaciones: [Int: Material.Clasificacion] = [:]

    init(cliente: ClienteAPI = ClienteAPI()) {
        self.cliente = cliente
    }

    private var miId: Int { yo?.id ?? -1 }

    // MARK: Sesión

    func sesionGuardada() async throws -> Usuario? {
        guard cliente.token != nil else { return nil }
        do {
            let dto: UsuarioDTO = try await cliente.get("yo/")
            let usuario = MapeoAPI.usuario(dto)
            yo = usuario
            return usuario
        } catch ErrorAPI.noAutorizado {
            olvidarSesion()
            return nil
        }
    }

    func iniciarSesion(usuario: String, contrasena: String) async throws -> Usuario {
        let respuesta: LoginDTO = try await cliente.post("auth/login/", cuerpo: [
            "usuario": usuario.trimmingCharacters(in: .whitespaces), "contrasena": contrasena,
        ])
        cliente.token = respuesta.token
        AlmacenToken.guardar(respuesta.token)
        let usuario = MapeoAPI.usuario(respuesta.usuario)
        yo = usuario
        return usuario
    }

    func cerrarSesion() async {
        try? await cliente.ejecutar("auth/logout/")
        olvidarSesion()
    }

    // MARK: Centros de acopio

    func centrosAcopio() async throws -> MapaCentros {
        let dto: CentrosDTO = try await cliente.get("centros/")
        return MapeoAPI.mapaCentros(dto)
    }

    // MARK: Membresía

    func membresia() async throws -> Membresia {
        let dto: MembresiaDTO = try await cliente.get("membresia/")
        return MapeoAPI.membresia(dto)
    }

    func pagarMembresia(metodo: Membresia.Metodo, titular: String, numero: String, venceMes: Int, venceAnio: Int) async throws -> Membresia {
        var cuerpo: [String: Any] = ["metodo": metodo.rawValue]
        if metodo == .tarjeta {
            cuerpo["titular"] = titular.trimmingCharacters(in: .whitespaces)
            cuerpo["numero"] = numero.filter(\.isNumber)
            cuerpo["vence_mes"] = venceMes
            cuerpo["vence_anio"] = venceAnio
        }
        let dto: MembresiaDTO = try await cliente.post("membresia/pagar/", cuerpo: cuerpo)
        let estado = MapeoAPI.membresia(dto)
        yo?.membresia = estado
        return estado
    }

    private func olvidarSesion() {
        cliente.token = nil
        AlmacenToken.borrar()
        yo = nil
    }

    // MARK: Lecturas

    func materiales() async throws -> [Material] {
        let categorias: [CategoriaDTO] = try await cliente.get("catalogo/")
        var resultado: [Material] = []
        for categoria in categorias {
            let clasificacion = MapeoAPI.clasificacion(tipoCategoria: categoria.tipo)
            for m in categoria.materiales {
                clasificaciones[m.id] = clasificacion
                resultado.append(MapeoAPI.material(m, clasificacion: clasificacion))
            }
        }
        return resultado
    }

    func publicaciones() async throws -> [Publicacion] {
        let visibles: [PublicacionDTO] = try await cliente.todas("publicaciones/")
        let mias: [PublicacionDTO] = try await cliente.todas("mis-publicaciones/")
        var porId: [Int: PublicacionDTO] = [:]
        for p in visibles + mias { porId[p.id] = p }
        return porId.values
            .map { mapear($0) }
            .sorted { $0.creadaEn > $1.creadaEn }
    }

    func solicitudes() async throws -> [Solicitud] {
        let recibidas: [SolicitudDTO] = try await cliente.todas("solicitudes/", consulta: ["tipo": "recibidas"])
        let enviadas: [SolicitudDTO] = try await cliente.todas("solicitudes/", consulta: ["tipo": "enviadas"])
        return (recibidas.map { MapeoAPI.solicitud($0, yo: miId, recibida: true) }
                + enviadas.map { MapeoAPI.solicitud($0, yo: miId, recibida: false) })
            .sorted { $0.creadaEn > $1.creadaEn }
    }

    func operaciones() async throws -> [Operacion] {
        let lista: [OperacionDTO] = try await cliente.todas("operaciones/")
        return lista.map { MapeoAPI.operacion($0, yo: miId) }
    }

    func alimentos() async throws -> [PublicacionAlimento] {
        let publicados: [AlimentoDTO] = try await cliente.todas("alimentos/", consulta: ["incluir_vencidos": "1"])
        let mios: [AlimentoDTO] = try await cliente.todas("mis-alimentos/")
        let solicitados: [AlimentoDTO] = try await cliente.todas("alimentos/solicitados/")
        var porId: [Int: AlimentoDTO] = [:]
        for a in publicados + mios + solicitados { porId[a.id] = a }
        return porId.values
            .map { MapeoAPI.alimento($0, yo: miId) }
            .sorted { $0.creadaEn > $1.creadaEn }
    }

    /// La API aún no tiene notificaciones (llegarán con FCM).
    func notificaciones(usuarioId: Int) async throws -> [Notificacion] {
        let lista: [NotificacionDTO] = try await cliente.get("notificaciones/")
        let ultimaLectura = UserDefaults.standard.object(forKey: Self.claveLectura(usuarioId)) as? Date ?? .distantPast
        return lista.compactMap { dto in
            guard let tipo = Notificacion.Tipo(rawValue: dto.tipo) else { return nil }
            let fecha = FechaAPI.fecha(dto.creadaEn) ?? .now
            return Notificacion(id: dto.id, usuarioId: usuarioId, tipo: tipo, titulo: dto.titulo, mensaje: dto.mensaje,
                                operacionId: dto.operacionId, publicacionId: dto.publicacionId,
                                leida: fecha <= ultimaLectura, creadaEn: fecha)
        }
    }

    /// La API no guarda lecturas: se recuerda en el teléfono la hora de la última revisión.
    func marcarNotificacionesLeidas(usuarioId: Int) async throws {
        UserDefaults.standard.set(Date.now, forKey: Self.claveLectura(usuarioId))
    }

    private static func claveLectura(_ usuarioId: Int) -> String { "notificaciones.leidas.\(usuarioId)" }

    // MARK: Publicaciones

    func crearPublicacion(_ borrador: NuevaPublicacion, enviarARevision: Bool, por usuario: Usuario) async throws -> Publicacion {
        let errores = borrador.validar()
        guard errores.isEmpty else { throw DomainError.datosIncompletos(errores) }
        var cuerpo: [String: Any] = [
            "titulo": borrador.titulo.trimmingCharacters(in: .whitespaces),
            "material": borrador.materialId ?? 0,
            "descripcion": borrador.descripcion,
            "cantidad": borrador.cantidad.textoAPI,
            "unidad": MapeoAPI.codigo(borrador.unidad),
            "estado_fisico": borrador.estadoFisico.rawValue,
            "modalidad": borrador.modalidad.rawValue,
            "precio_unitario": borrador.precioNormalizado.textoAPI,
            "municipio": borrador.municipio,
            "estado_geo": borrador.estadoEntidad,
            "tipo_recoleccion": MapeoAPI.codigo(borrador.recoleccion),
            "frecuencia": borrador.frecuencia == .recurrente ? "mensual" : "",
        ]
        // Las empresas publican a su nombre; los particulares pueden hacerlo sin empresa.
        if let empresaId = borrador.empresaId {
            cuerpo["empresa"] = empresaId
        } else if !usuario.puedePublicarSinEmpresa, let empresa = usuario.empresasVerificadas.first {
            cuerpo["empresa"] = empresa.id
        }
        let dto: PublicacionDTO
        if let foto = borrador.foto {
            // Con foto, multipart: todos los campos viajan como texto.
            let campos = cuerpo.mapValues { "\($0)" }
            dto = try await cliente.subir("mis-publicaciones/", campos: campos, imagen: foto)
        } else {
            dto = try await cliente.post("mis-publicaciones/", cuerpo: cuerpo)
        }
        return mapear(dto)
    }

    func detectarMaterial(foto: Data) async throws -> DeteccionMaterial {
        let dto: DeteccionMaterialDTO = try await cliente.subir("ia/detectar-material/", imagen: foto)
        #if DEBUG
        print("[IA] Detección: material=\(dto.material) id=\(String(describing: dto.materialId)) confianza=\(dto.confianza)")
        #endif
        return dto.modelo
    }

    func alternarPausa(publicacionId: Int, por usuario: Usuario) async throws {
        let actual: PublicacionDTO = try await cliente.get("mis-publicaciones/\(publicacionId)/")
        let accion = actual.estado == "pausada" ? "reanudar" : "pausar"
        try await cliente.ejecutar("mis-publicaciones/\(publicacionId)/\(accion)/")
    }

    // MARK: Negociación

    func enviarSolicitud(publicacionId: Int, cantidad: Decimal, precio: Decimal, mensaje: String, por usuario: Usuario) async throws -> Solicitud {
        var cuerpo: [String: Any] = ["cantidad": cantidad.textoAPI, "mensaje": mensaje]
        if precio > 0 { cuerpo["precio_propuesto"] = precio.textoAPI }
        // La misma clave en un reintento evita solicitudes duplicadas (RNF-011).
        let dto: SolicitudDTO = try await cliente.post("publicaciones/\(publicacionId)/solicitar/", cuerpo: cuerpo,
                                                        encabezados: ["Idempotency-Key": UUID().uuidString])
        return MapeoAPI.solicitud(dto, yo: miId, recibida: false)
    }

    func aceptarSolicitud(id: Int, modalidadCobro: Operacion.ModalidadCobro, por usuario: Usuario) async throws -> Operacion {
        let dto: OperacionDTO = try await cliente.post("solicitudes/\(id)/aceptar/", cuerpo: ["modalidad_cobro": modalidadCobro.rawValue])
        return MapeoAPI.operacion(dto, yo: miId)
    }

    func rechazarSolicitud(id: Int, por usuario: Usuario) async throws {
        try await cliente.ejecutar("solicitudes/\(id)/rechazar/")
    }

    // MARK: Operaciones

    func avanzarOperacion(id: Int, a estado: Operacion.Estado, por usuario: Usuario) async throws {
        switch estado {
        case .programada:
            try await cliente.ejecutar("operaciones/\(id)/programar/", cuerpo: ["fecha": FechaAPI.dia(.now)])
        case .enTransito:
            try await cliente.ejecutar("operaciones/\(id)/en-transito/")
        default:
            throw ErrorAPI.mensaje("Este paso lo registra administración desde el panel web.")
        }
    }

    /// En la API la entrega son tres pasos: programar → registrar lo entregado → confirmar lo aceptado.
    /// Desde la app el comprador lo hace en uno solo, con el peso real.
    func confirmarEntrega(operacionId: Int, entregada: Decimal, aceptada: Decimal, por usuario: Usuario) async throws {
        let actual: OperacionDTO = try await cliente.get("operaciones/\(operacionId)/")
        var estado = actual.estado
        if estado == "aceptada" {
            try await cliente.ejecutar("operaciones/\(operacionId)/programar/", cuerpo: ["fecha": FechaAPI.dia(.now)])
            estado = "programada"
        }
        if estado == "programada" || estado == "en_transito" {
            try await cliente.ejecutar("operaciones/\(operacionId)/registrar-entrega/",
                                       cuerpo: ["cantidad_entregada": entregada.textoAPI])
        }
        try await cliente.ejecutar("operaciones/\(operacionId)/confirmar-recepcion/",
                                   cuerpo: ["cantidad_aceptada": aceptada.textoAPI])
    }

    func registrarAprovechamiento(operacionId: Int, cantidad: Decimal, por usuario: Usuario) async throws {
        try await cliente.ejecutar("operaciones/\(operacionId)/aprovechamiento/",
                                   cuerpo: ["cantidad_aprovechada": cantidad.textoAPI])
    }

    func cancelarOperacion(id: Int, motivo: String, por usuario: Usuario) async throws {
        try await cliente.ejecutar("operaciones/\(id)/cancelar/", cuerpo: ["motivo": motivo])
    }

    // MARK: Alimentos

    func publicarAlimento(_ borrador: NuevoAlimento, por usuario: Usuario) async throws -> PublicacionAlimento {
        var cuerpo: [String: Any] = [
            "nombre": borrador.nombre.trimmingCharacters(in: .whitespaces),
            "tipo_alimento": MapeoAPI.tipoAlimento(borrador.categoria),
            "cantidad_kg": borrador.cantidad.textoAPI,
            "conservacion": borrador.conservacion?.rawValue ?? "ambiente",
            "indicaciones_conservacion": borrador.instrucciones,
            "modalidad": borrador.modalidad.rawValue,
            "precio_por_kg": borrador.precioNormalizado.textoAPI,
        ]
        if let caducidad = borrador.fechaCaducidad { cuerpo["fecha_caducidad"] = FechaAPI.dia(caducidad) }
        if let preferente = borrador.fechaConsumoPreferente { cuerpo["fecha_consumo_preferente"] = FechaAPI.dia(preferente) }
        if let inicio = borrador.ventanaInicio, let fin = borrador.ventanaFin, inicio < fin {
            cuerpo["horario_entrega"] = (inicio..<fin).formatted(date: .abbreviated, time: .shortened)
        }
        if let empresa = usuario.empresa, empresa.verificacion == .aprobada {
            cuerpo["empresa"] = empresa.id
            cuerpo["municipio"] = empresa.municipio
            cuerpo["estado_geo"] = empresa.estado
        }
        let dto: AlimentoDTO = try await cliente.post("mis-alimentos/", cuerpo: cuerpo)
        return MapeoAPI.alimento(dto, yo: miId)
    }

    func reservarAlimento(id: Int, por usuario: Usuario) async throws {
        try await cliente.ejecutar("alimentos/\(id)/solicitar/")
    }

    // MARK: Utilidades

    private func mapear(_ dto: PublicacionDTO) -> Publicacion {
        let material = MapeoAPI.material(dto.material, clasificacion: clasificaciones[dto.material.id] ?? .residuo)
        return MapeoAPI.publicacion(dto, yo: miId, material: material)
    }
}
