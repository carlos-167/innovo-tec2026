//
//  EcoRepository.swift
//  EcoCircular
//
//  Contrato de acceso a datos. Hoy lo implementa `InMemoryEcoRepository`
//  (datos estáticos); cuando conectemos Django REST Framework se agrega un
//  `APIEcoRepository` con los mismos métodos y la UI no cambia.
//
//  Endpoints actuales en apps/api/urls.py: categorias, materiales,
//  publicaciones, operaciones. El resto se agregará en el backend.
//

import Foundation

protocol EcoRepository: AnyObject {
    // Sesión
    func iniciarSesion(email: String, contrasena: String) async throws -> Usuario
    /// Usuario de una sesión anterior (token guardado), o nil.
    func sesionGuardada() async throws -> Usuario?
    func cerrarSesion() async

    // Lecturas
    func materiales() async throws -> [Material]
    func publicaciones() async throws -> [Publicacion]
    func solicitudes() async throws -> [Solicitud]
    func operaciones() async throws -> [Operacion]
    func alimentos() async throws -> [PublicacionAlimento]
    func notificaciones(usuarioId: Int) async throws -> [Notificacion]

    // Publicaciones
    func crearPublicacion(_ borrador: NuevaPublicacion, enviarARevision: Bool, por usuario: Usuario) async throws -> Publicacion
    func alternarPausa(publicacionId: Int, por usuario: Usuario) async throws
    /// Solo para la demo: la moderación real ocurre en la web de administración.
    func simularModeracion(publicacionId: Int, aprobar: Bool) async throws

    // Negociación
    func enviarSolicitud(publicacionId: Int, cantidad: Decimal, precio: Decimal, mensaje: String, por usuario: Usuario) async throws -> Solicitud
    func aceptarSolicitud(id: Int, modalidadCobro: Operacion.ModalidadCobro, por usuario: Usuario) async throws -> Operacion
    func rechazarSolicitud(id: Int, por usuario: Usuario) async throws

    // Operaciones
    func avanzarOperacion(id: Int, a estado: Operacion.Estado, por usuario: Usuario) async throws
    func confirmarEntrega(operacionId: Int, entregada: Decimal, aceptada: Decimal, por usuario: Usuario) async throws
    func registrarAprovechamiento(operacionId: Int, cantidad: Decimal, por usuario: Usuario) async throws
    func cancelarOperacion(id: Int, motivo: String, por usuario: Usuario) async throws

    // Alimentos
    func publicarAlimento(_ borrador: NuevoAlimento, por usuario: Usuario) async throws -> PublicacionAlimento
    func reservarAlimento(id: Int, por usuario: Usuario) async throws

    // Notificaciones
    func marcarNotificacionesLeidas(usuarioId: Int) async throws
}
