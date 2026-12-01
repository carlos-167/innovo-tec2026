//
//  AppStore.swift
//  EcoCircular
//
//  Estado observable de la app (Observation framework). Las vistas leen de
//  aquí y llaman acciones `async throws`; cada vista decide cómo mostrar el
//  error (alerta en hojas y formularios). La lógica de negocio vive en
//  Core/Domain y la persistencia en el repositorio.
//

import Foundation
import Observation

@Observable
final class AppStore {

    private(set) var usuario: Usuario?
    private(set) var materiales: [Material] = []
    private(set) var publicaciones: [Publicacion] = []
    private(set) var solicitudes: [Solicitud] = []
    private(set) var operaciones: [Operacion] = []
    private(set) var alimentos: [PublicacionAlimento] = []
    private(set) var notificaciones: [Notificacion] = []

    private(set) var cargando = false
    private(set) var errorDeCarga: String?
    /// true mientras se revisa si hay una sesión guardada al abrir la app.
    private(set) var restaurandoSesion = false
    /// true cuando se entró con las cuentas de demostración (datos estáticos).
    private(set) var modoDemo = false

    /// Repositorio principal (la API) y el que se usa en este momento.
    @ObservationIgnored private let principal: any EcoRepository
    @ObservationIgnored private var repositorio: any EcoRepository

    init(repositorio: any EcoRepository) {
        self.principal = repositorio
        self.repositorio = repositorio
    }

    // MARK: - Sesión

    /// Al abrir la app: si hay un token guardado, entra sin pedir contraseña.
    func restaurarSesion() async {
        guard usuario == nil, !restaurandoSesion else { return }
        restaurandoSesion = true
        defer { restaurandoSesion = false }
        if let guardado = try? await repositorio.sesionGuardada() {
            usuario = guardado
            await refrescar()
        }
    }

    /// `demo: true` entra con datos estáticos, sin servidor.
    func iniciarSesion(email: String, contrasena: String, demo: Bool = false) async throws {
        repositorio = demo ? InMemoryEcoRepository() : principal
        modoDemo = demo
        usuario = try await repositorio.iniciarSesion(email: email, contrasena: contrasena)
        await refrescar()
    }

    func cerrarSesion() {
        let anterior = repositorio
        Task { await anterior.cerrarSesion() }
        repositorio = principal
        modoDemo = false
        usuario = nil
        solicitudes = []
        operaciones = []
        alimentos = []
        notificaciones = []
        publicaciones = []
    }

    // MARK: - Carga

    func refrescar() async {
        guard let usuario else { return }
        cargando = true
        defer { cargando = false }
        do {
            materiales = try await repositorio.materiales()
            publicaciones = try await repositorio.publicaciones()
            solicitudes = try await repositorio.solicitudes()
            operaciones = try await repositorio.operaciones()
            alimentos = try await repositorio.alimentos()
            notificaciones = try await repositorio.notificaciones(usuarioId: usuario.id)
            errorDeCarga = nil
        } catch is CancellationError {
            // La vista desapareció; no es un error para mostrar.
        } catch ErrorAPI.noAutorizado {
            // El token ya no es válido: de vuelta al inicio de sesión.
            cerrarSesion()
        } catch {
            errorDeCarga = error.localizedDescription
        }
    }

    // MARK: - Consultas derivadas

    func publicacion(id: Int) -> Publicacion? { publicaciones.first { $0.id == id } }
    func operacion(id: Int) -> Operacion? { operaciones.first { $0.id == id } }
    func alimento(id: Int) -> PublicacionAlimento? { alimentos.first { $0.id == id } }

    /// Lo que aparece en Explorar: solo estados visibles.
    var publicacionesVisibles: [Publicacion] { publicaciones.filter(\.esVisible) }

    var misPublicaciones: [Publicacion] {
        guard let id = usuario?.id else { return [] }
        return publicaciones.filter { $0.usuarioId == id }
    }

    var misAlimentos: [PublicacionAlimento] {
        guard let id = usuario?.id else { return [] }
        return alimentos.filter { $0.publicadoPorId == id }
    }

    /// Solicitudes que esperan respuesta de quien publicó.
    var solicitudesPorResponder: [Solicitud] {
        guard let id = usuario?.id else { return [] }
        return solicitudes.filter { $0.generadorId == id && $0.estaAbierta }
    }

    var solicitudesEnviadas: [Solicitud] {
        guard let id = usuario?.id else { return [] }
        return solicitudes.filter { $0.solicitanteId == id }
    }

    func solicitudesAbiertas(de publicacionId: Int) -> [Solicitud] {
        solicitudes.filter { $0.publicacionId == publicacionId && $0.estaAbierta }
    }

    var misOperaciones: [Operacion] {
        guard let id = usuario?.id else { return [] }
        return operaciones.filter { $0.participa(id) }
    }

    /// Operaciones donde me toca confirmar la entrega.
    var entregasPorConfirmar: [Operacion] {
        guard let id = usuario?.id else { return [] }
        return operaciones.filter { $0.compradorId == id && $0.puedeRegistrarEntrega }
    }

    var notificacionesSinLeer: Int { notificaciones.filter { !$0.leida }.count }

    // MARK: - Acciones

    func crearPublicacion(_ borrador: NuevaPublicacion, enviarARevision: Bool) async throws {
        let u = try sesion()
        _ = try await repositorio.crearPublicacion(borrador, enviarARevision: enviarARevision, por: u)
        await refrescar()
    }

    func alternarPausa(_ publicacionId: Int) async throws {
        try await repositorio.alternarPausa(publicacionId: publicacionId, por: try sesion())
        await refrescar()
    }

    func simularModeracion(_ publicacionId: Int, aprobar: Bool) async throws {
        try await repositorio.simularModeracion(publicacionId: publicacionId, aprobar: aprobar)
        await refrescar()
    }

    func enviarSolicitud(publicacionId: Int, cantidad: Decimal, precio: Decimal, mensaje: String) async throws {
        let u = try sesion()
        _ = try await repositorio.enviarSolicitud(publicacionId: publicacionId, cantidad: cantidad,
                                                  precio: precio, mensaje: mensaje, por: u)
        await refrescar()
    }

    @discardableResult
    func aceptarSolicitud(_ id: Int, modalidadCobro: Operacion.ModalidadCobro) async throws -> Operacion {
        let operacion = try await repositorio.aceptarSolicitud(id: id, modalidadCobro: modalidadCobro, por: try sesion())
        await refrescar()
        return operacion
    }

    func rechazarSolicitud(_ id: Int) async throws {
        try await repositorio.rechazarSolicitud(id: id, por: try sesion())
        await refrescar()
    }

    func avanzar(_ operacionId: Int, a estado: Operacion.Estado) async throws {
        try await repositorio.avanzarOperacion(id: operacionId, a: estado, por: try sesion())
        await refrescar()
    }

    func confirmarEntrega(_ operacionId: Int, entregada: Decimal, aceptada: Decimal) async throws {
        try await repositorio.confirmarEntrega(operacionId: operacionId, entregada: entregada,
                                               aceptada: aceptada, por: try sesion())
        await refrescar()
    }

    func registrarAprovechamiento(_ operacionId: Int, cantidad: Decimal) async throws {
        try await repositorio.registrarAprovechamiento(operacionId: operacionId, cantidad: cantidad, por: try sesion())
        await refrescar()
    }

    func cancelarOperacion(_ operacionId: Int, motivo: String) async throws {
        try await repositorio.cancelarOperacion(id: operacionId, motivo: motivo, por: try sesion())
        await refrescar()
    }

    func publicarAlimento(_ borrador: NuevoAlimento) async throws {
        _ = try await repositorio.publicarAlimento(borrador, por: try sesion())
        await refrescar()
    }

    func reservarAlimento(_ id: Int) async throws {
        try await repositorio.reservarAlimento(id: id, por: try sesion())
        await refrescar()
    }

    func marcarNotificacionesLeidas() async {
        guard let u = usuario, notificacionesSinLeer > 0 else { return }
        try? await repositorio.marcarNotificacionesLeidas(usuarioId: u.id)
        await refrescar()
    }

    private func sesion() throws -> Usuario {
        guard let usuario else { throw DomainError.sesionRequerida }
        return usuario
    }
}

// MARK: - Previews

extension AppStore {
    /// Store con sesión iniciada y datos cargados al instante, para `#Preview`.
    static func preview(como usuario: Usuario = MockData.generadora) -> AppStore {
        let store = AppStore(repositorio: InMemoryEcoRepository(latencia: .zero))
        store.usuario = usuario
        store.materiales = MockData.materiales
        store.publicaciones = MockData.publicaciones
        store.solicitudes = MockData.solicitudes
        store.operaciones = MockData.operaciones
        store.alimentos = MockData.alimentos
        store.notificaciones = MockData.notificaciones.filter { $0.usuarioId == usuario.id }
        return store
    }
}
