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
    private(set) var mapaCentros = MapaCentros(entidades: ["Hidalgo", "Ciudad de México"], centros: [])

    private(set) var cargando = false
    private(set) var errorDeCarga: String?
    /// true mientras se revisa si hay una sesión guardada al abrir la app.
    private(set) var restaurandoSesion = false

    @ObservationIgnored private let repositorio: any EcoRepository

    init(repositorio: any EcoRepository) {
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

    /// Igual que en la web: nombre de usuario (o correo) y contraseña.
    func iniciarSesion(usuario nombre: String, contrasena: String) async throws {
        usuario = try await repositorio.iniciarSesion(usuario: nombre, contrasena: contrasena)
        await refrescar()
    }

    func cerrarSesion() {
        let repositorio = repositorio
        Task { await repositorio.cerrarSesion() }
        usuario = nil
        solicitudes = []
        operaciones = []
        alimentos = []
        notificaciones = []
        publicaciones = []
    }

    // MARK: - Centros de acopio

    /// Carga el mapa de centros; si falla, conserva lo último que se tenía.
    func cargarCentros() async throws {
        mapaCentros = try await repositorio.centrosAcopio()
    }

    // MARK: - Membresía

    /// Vuelve a consultar la cuenta (p. ej. después de que un administrador aprobó el pago).
    func actualizarMembresia() async {
        await refrescar()
    }

    /// Pago SIMULADO: queda pendiente hasta que administración lo valida.
    func pagarMembresia(metodo: Membresia.Metodo, titular: String, numero: String, venceMes: Int, venceAnio: Int) async throws {
        _ = try sesion()
        let estado = try await repositorio.pagarMembresia(metodo: metodo, titular: titular, numero: numero,
                                                         venceMes: venceMes, venceAnio: venceAnio)
        usuario?.membresia = estado
    }

    // MARK: - Carga

    func refrescar() async {
        guard let usuario else { return }
        cargando = true
        defer { cargando = false }
        do {
            // Datos de la cuenta al día (p. ej. cuando un administrador verifica la empresa).
            if let actualizado = try await repositorio.sesionGuardada() {
                self.usuario = actualizado
            }
            materiales = try await repositorio.materiales()
            publicaciones = try await repositorio.publicaciones()
            solicitudes = try await repositorio.solicitudes()
            operaciones = try await repositorio.operaciones()
            alimentos = try await repositorio.alimentos()
            // Los avisos no deben impedir ver lo demás si fallan.
            notificaciones = (try? await repositorio.notificaciones(usuarioId: usuario.id)) ?? notificaciones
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

    func detectarMaterial(foto: Data) async throws -> DeteccionMaterial {
        _ = try sesion()
        return try await repositorio.detectarMaterial(foto: foto)
    }

    func alternarPausa(_ publicacionId: Int) async throws {
        try await repositorio.alternarPausa(publicacionId: publicacionId, por: try sesion())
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
    /// Store para `#Preview`: conectado a la API, sin sesión (muestra estados vacíos).
    static func preview() -> AppStore {
        AppStore(repositorio: APIEcoRepository())
    }
}
