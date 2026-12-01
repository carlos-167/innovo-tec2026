//
//  InMemoryEcoRepository.swift
//  EcoCircular
//
//  Simula el backend con datos estáticos. Aplica las MISMAS reglas de dominio
//  (ReglasOperacion, Comisiones, validaciones) para que el comportamiento de
//  la demo sea el real. Los cambios viven mientras la app está abierta.
//

import Foundation

final class InMemoryEcoRepository: EcoRepository {

    private var listaMateriales = MockData.materiales
    private var listaPublicaciones = MockData.publicaciones
    private var listaSolicitudes = MockData.solicitudes
    private var listaOperaciones = MockData.operaciones
    private var listaAlimentos = MockData.alimentos
    private var listaNotificaciones = MockData.notificaciones
    private let usuarios = MockData.usuarios

    /// Latencia simulada para que la UI muestre estados de carga reales.
    private let latencia: Duration

    init(latencia: Duration = .milliseconds(250)) {
        self.latencia = latencia
    }

    // MARK: Sesión

    func iniciarSesion(email: String, contrasena: String) async throws -> Usuario {
        try await red()
        let correo = email.trimmingCharacters(in: .whitespaces).lowercased()
        // Con datos estáticos basta una contraseña no vacía; la API validará la real.
        guard !contrasena.isEmpty, let usuario = usuarios.first(where: { $0.email == correo }) else {
            throw DomainError.credencialesInvalidas
        }
        return usuario
    }

    /// Los datos de demostración no guardan sesión.
    func sesionGuardada() async throws -> Usuario? { nil }
    func cerrarSesion() async {}

    // MARK: Lecturas

    func materiales() async throws -> [Material] { try await red(); return listaMateriales }
    func publicaciones() async throws -> [Publicacion] { try await red(); return listaPublicaciones }
    func solicitudes() async throws -> [Solicitud] { try await red(); return listaSolicitudes }
    func operaciones() async throws -> [Operacion] { try await red(); return listaOperaciones }
    func alimentos() async throws -> [PublicacionAlimento] { try await red(); return listaAlimentos }

    func notificaciones(usuarioId: Int) async throws -> [Notificacion] {
        try await red()
        return listaNotificaciones
            .filter { $0.usuarioId == usuarioId }
            .sorted { $0.creadaEn > $1.creadaEn }
    }

    // MARK: Publicaciones

    func crearPublicacion(_ borrador: NuevaPublicacion, enviarARevision: Bool, por usuario: Usuario) async throws -> Publicacion {
        try await red()
        guard usuario.puedePublicar else { throw DomainError.sinPermiso("publicar recursos") }
        let errores = borrador.validar()
        guard errores.isEmpty else { throw DomainError.datosIncompletos(errores) }
        guard let materialId = borrador.materialId,
              let material = listaMateriales.first(where: { $0.id == materialId })
        else { throw DomainError.noEncontrado("el material") }

        let publicacion = Publicacion(
            id: siguienteId(listaPublicaciones.map(\.id)),
            usuarioId: usuario.id,
            oferente: usuario.nombreVisible,
            material: material,
            titulo: borrador.titulo.trimmingCharacters(in: .whitespaces),
            descripcion: borrador.descripcion,
            modalidad: borrador.modalidad,
            estadoFisico: borrador.estadoFisico,
            cantidadTotal: borrador.cantidad,
            cantidadReservada: 0,
            unidad: borrador.unidad,
            precioUnitario: borrador.precioNormalizado,
            // Va a moderación; "guardar borrador" la deja sin enviar (igual que la PWA).
            estado: enviarARevision ? .pendienteRevision : .borrador,
            recoleccion: borrador.recoleccion,
            frecuencia: borrador.frecuencia,
            estadoEntidad: borrador.estadoEntidad,
            municipio: borrador.municipio,
            creadaEn: .now
        )
        listaPublicaciones.insert(publicacion, at: 0)
        return publicacion
    }

    func alternarPausa(publicacionId: Int, por usuario: Usuario) async throws {
        try await red()
        let i = try indicePublicacion(publicacionId)
        guard listaPublicaciones[i].usuarioId == usuario.id else {
            throw DomainError.sinPermiso("modificar esta publicación")
        }
        var pub = listaPublicaciones[i]
        switch pub.estado {
        case .publicada, .reservadaParcial:
            pub.estado = .pausada
        case .pausada:
            pub.estado = pub.cantidadReservada > 0 ? .reservadaParcial : .publicada
        default:
            throw DomainError.sinPermiso("pausar una publicación «\(pub.estado.etiqueta)»")
        }
        listaPublicaciones[i] = pub
    }

    func simularModeracion(publicacionId: Int, aprobar: Bool) async throws {
        try await red()
        let i = try indicePublicacion(publicacionId)
        guard listaPublicaciones[i].estado == .pendienteRevision else { return }
        listaPublicaciones[i].estado = aprobar ? .publicada : .rechazada
        notificar(listaPublicaciones[i].usuarioId, .publicacionRevisada,
                  aprobar ? "Publicación aprobada" : "Publicación rechazada",
                  "«\(listaPublicaciones[i].titulo)»", publicacionId: publicacionId)
    }

    // MARK: Negociación

    func enviarSolicitud(publicacionId: Int, cantidad: Decimal, precio: Decimal, mensaje: String, por usuario: Usuario) async throws -> Solicitud {
        try await red()
        guard usuario.puedeSolicitar else { throw DomainError.sinPermiso("solicitar materiales") }
        let pub = try listaPublicaciones[indicePublicacion(publicacionId)]
        guard pub.usuarioId != usuario.id else { throw DomainError.propiaPublicacion }
        guard pub.esVisible else { throw DomainError.publicacionNoVisible }
        guard cantidad > 0 else { throw DomainError.cantidadNoPositiva }
        guard cantidad <= pub.cantidadDisponible else {
            throw DomainError.excedeDisponible(disponible: pub.cantidadDisponible, unidad: pub.unidad)
        }
        if pub.modalidad == .venta && precio <= 0 { throw DomainError.ventaSinPrecio }

        let solicitud = Solicitud(
            id: siguienteId(listaSolicitudes.map(\.id)),
            publicacionId: pub.id,
            publicacionTitulo: pub.titulo,
            generadorId: pub.usuarioId,
            solicitanteId: usuario.id,
            solicitanteNombre: usuario.nombreVisible,
            cantidadSolicitada: cantidad,
            precioPropuesto: pub.modalidad == .venta ? precio : 0,
            unidad: pub.unidad,
            mensaje: mensaje,
            estado: .enviada,
            creadaEn: .now
        )
        listaSolicitudes.insert(solicitud, at: 0)
        notificar(pub.usuarioId, .nuevaSolicitud, "Nueva solicitud",
                  "\(usuario.nombreVisible) solicitó \(cantidad.con(pub.unidad)) de «\(pub.titulo)».",
                  publicacionId: pub.id)
        return solicitud
    }

    func aceptarSolicitud(id: Int, modalidadCobro: Operacion.ModalidadCobro, por usuario: Usuario) async throws -> Operacion {
        try await red()
        let iSol = try indiceSolicitud(id)
        var solicitud = listaSolicitudes[iSol]
        let iPub = try indicePublicacion(solicitud.publicacionId)
        var publicacion = listaPublicaciones[iPub]

        // Se trabaja sobre copias: si la regla lanza error, nada cambia (como una transacción).
        let operacion = try ReglasOperacion.aceptar(
            solicitud: &solicitud,
            publicacion: &publicacion,
            nuevoId: siguienteId(listaOperaciones.map(\.id)),
            modalidadCobro: modalidadCobro,
            por: usuario.id
        )
        listaSolicitudes[iSol] = solicitud
        listaPublicaciones[iPub] = publicacion
        listaOperaciones.insert(operacion, at: 0)
        notificar(solicitud.solicitanteId, .ofertaResuelta, "Solicitud aceptada",
                  "\(publicacion.oferente) aceptó tu solicitud. Folio \(operacion.folio).",
                  operacionId: operacion.id)
        return operacion
    }

    func rechazarSolicitud(id: Int, por usuario: Usuario) async throws {
        try await red()
        let i = try indiceSolicitud(id)
        guard listaSolicitudes[i].generadorId == usuario.id else {
            throw DomainError.sinPermiso("responder esta solicitud")
        }
        guard listaSolicitudes[i].estaAbierta else { throw DomainError.solicitudNoAbierta }
        listaSolicitudes[i].estado = .rechazada
        notificar(listaSolicitudes[i].solicitanteId, .ofertaResuelta, "Solicitud rechazada",
                  "Tu solicitud de «\(listaSolicitudes[i].publicacionTitulo)» no fue aceptada.",
                  publicacionId: listaSolicitudes[i].publicacionId)
    }

    // MARK: Operaciones

    func avanzarOperacion(id: Int, a estado: Operacion.Estado, por usuario: Usuario) async throws {
        try await red()
        let i = try indiceOperacion(id)
        var operacion = listaOperaciones[i]
        guard operacion.participa(usuario.id) else { throw DomainError.sinPermiso("modificar esta operación") }
        guard ReglasOperacion.avancesManuales(de: operacion).contains(estado) else {
            throw DomainError.transicionInvalida(desde: operacion.estado, hacia: estado)
        }
        try operacion.cambiarEstado(a: estado, por: usuario.id)
        listaOperaciones[i] = operacion
        if estado == .programada {
            notificar(contraparte(de: operacion, usuario.id), .recoleccion, "Recolección programada",
                      "\(operacion.folio): \(operacion.publicacionTitulo).", operacionId: operacion.id)
        }
    }

    func confirmarEntrega(operacionId: Int, entregada: Decimal, aceptada: Decimal, por usuario: Usuario) async throws {
        try await red()
        let i = try indiceOperacion(operacionId)
        var operacion = listaOperaciones[i]
        try ReglasOperacion.confirmarEntrega(&operacion, entregada: entregada, aceptada: aceptada, por: usuario.id)
        listaOperaciones[i] = operacion
        notificar(operacion.generadorId, .entregaConfirmada, "Entrega confirmada",
                  "\(operacion.folio): se aceptaron \(aceptada.con(operacion.unidad)) de \(entregada.con(operacion.unidad)) entregados.",
                  operacionId: operacion.id)
        if let comision = operacion.comisiones.first(where: { $0.parte == .generador }) {
            notificar(operacion.generadorId, .comisionPendiente, "Comisión calculada",
                      "\(operacion.folio): \(comision.monto.mxn) (\(comision.porcentaje.porcentaje)).",
                      operacionId: operacion.id)
        }
    }

    func registrarAprovechamiento(operacionId: Int, cantidad: Decimal, por usuario: Usuario) async throws {
        try await red()
        let i = try indiceOperacion(operacionId)
        var operacion = listaOperaciones[i]
        try ReglasOperacion.registrarAprovechamiento(&operacion, cantidad: cantidad, por: usuario.id)
        listaOperaciones[i] = operacion
    }

    func cancelarOperacion(id: Int, motivo: String, por usuario: Usuario) async throws {
        try await red()
        let iOp = try indiceOperacion(id)
        var operacion = listaOperaciones[iOp]
        let iPub = try indicePublicacion(operacion.publicacionId)
        var publicacion = listaPublicaciones[iPub]
        try ReglasOperacion.cancelar(&operacion, publicacion: &publicacion, por: usuario.id, motivo: motivo)
        listaOperaciones[iOp] = operacion
        listaPublicaciones[iPub] = publicacion
        notificar(contraparte(de: operacion, usuario.id), .ofertaResuelta, "Operación cancelada",
                  "\(operacion.folio) fue cancelada.", operacionId: operacion.id)
    }

    // MARK: Alimentos

    func publicarAlimento(_ borrador: NuevoAlimento, por usuario: Usuario) async throws -> PublicacionAlimento {
        try await red()
        guard usuario.puedePublicarAlimentos, let empresa = usuario.empresa else {
            throw DomainError.sinPermiso("publicar alimentos (se requiere un establecimiento verificado)")
        }
        let errores = borrador.validar()
        guard errores.isEmpty else {
            if errores[.fechas] != nil && borrador.fechaCaducidad != nil { throw DomainError.alimentoVencido }
            throw DomainError.datosIncompletos(Array(errores.values))
        }
        let alimento = PublicacionAlimento(
            id: siguienteId(listaAlimentos.map(\.id)),
            establecimientoId: empresa.id,
            establecimiento: empresa.nombreComercial,
            publicadoPorId: usuario.id,
            nombre: borrador.nombre.trimmingCharacters(in: .whitespaces),
            categoria: borrador.categoria.trimmingCharacters(in: .whitespaces),
            cantidad: borrador.cantidad,
            unidad: borrador.unidad,
            modalidad: borrador.modalidad,
            precioUnitario: borrador.precioNormalizado,
            fechaCaducidad: borrador.fechaCaducidad,
            fechaConsumoPreferente: borrador.fechaConsumoPreferente,
            conservacion: borrador.conservacion,
            instrucciones: borrador.instrucciones,
            ventanaInicio: borrador.ventanaInicio,
            ventanaFin: borrador.ventanaFin,
            estado: .disponible,
            reservadoPorId: nil,
            creadaEn: .now
        )
        listaAlimentos.insert(alimento, at: 0)
        return alimento
    }

    func reservarAlimento(id: Int, por usuario: Usuario) async throws {
        try await red()
        guard let i = listaAlimentos.firstIndex(where: { $0.id == id }) else {
            throw DomainError.noEncontrado("el alimento")
        }
        let alimento = listaAlimentos[i]
        guard alimento.publicadoPorId != usuario.id else { throw DomainError.propiaPublicacion }
        if alimento.estaCaducado() { throw DomainError.alimentoVencido }
        guard alimento.puedeSolicitarse() else { throw DomainError.alimentoNoDisponible }
        listaAlimentos[i].estado = .reservado
        listaAlimentos[i].reservadoPorId = usuario.id
        notificar(alimento.publicadoPorId, .nuevaSolicitud, "Alimento reservado",
                  "\(usuario.nombreVisible) reservó «\(alimento.nombre)».")
    }

    // MARK: Notificaciones

    func marcarNotificacionesLeidas(usuarioId: Int) async throws {
        try await red()
        for i in listaNotificaciones.indices where listaNotificaciones[i].usuarioId == usuarioId {
            listaNotificaciones[i].leida = true
        }
    }

    // MARK: Utilidades

    private func red() async throws {
        try await Task.sleep(for: latencia)
    }

    private func siguienteId(_ ids: [Int]) -> Int { (ids.max() ?? 0) + 1 }

    private func indicePublicacion(_ id: Int) throws -> Int {
        guard let i = listaPublicaciones.firstIndex(where: { $0.id == id }) else {
            throw DomainError.noEncontrado("la publicación")
        }
        return i
    }

    private func indiceSolicitud(_ id: Int) throws -> Int {
        guard let i = listaSolicitudes.firstIndex(where: { $0.id == id }) else {
            throw DomainError.noEncontrado("la solicitud")
        }
        return i
    }

    private func indiceOperacion(_ id: Int) throws -> Int {
        guard let i = listaOperaciones.firstIndex(where: { $0.id == id }) else {
            throw DomainError.noEncontrado("la operación")
        }
        return i
    }

    private func contraparte(de operacion: Operacion, _ usuarioId: Int) -> Int {
        operacion.generadorId == usuarioId ? operacion.compradorId : operacion.generadorId
    }

    private func notificar(
        _ usuarioId: Int,
        _ tipo: Notificacion.Tipo,
        _ titulo: String,
        _ mensaje: String,
        operacionId: Int? = nil,
        publicacionId: Int? = nil
    ) {
        listaNotificaciones.append(Notificacion(
            id: siguienteId(listaNotificaciones.map(\.id)),
            usuarioId: usuarioId, tipo: tipo, titulo: titulo, mensaje: mensaje,
            operacionId: operacionId, publicacionId: publicacionId, leida: false, creadaEn: .now
        ))
    }
}
