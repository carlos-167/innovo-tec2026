//
//  EcoRepository.swift
//  EcoCircular
//
//  Contrato de acceso a datos. Lo implementa `APIEcoRepository` (Django REST Framework).
//
//  Endpoints en apps/api/urls.py y API.md del repositorio.
//

import Foundation

protocol EcoRepository: AnyObject {
    // Sesión
    /// Acepta nombre de usuario o correo, igual que la web.
    func iniciarSesion(usuario: String, contrasena: String) async throws -> Usuario
    /// Usuario de una sesión anterior (token guardado), o nil.
    func sesionGuardada() async throws -> Usuario?
    func cerrarSesion() async

    // Mapa de centros de acopio (también en el plan gratuito)
    func centrosAcopio() async throws -> MapaCentros

    // Membresía (pago simulado, lo valida un administrador)
    func membresia() async throws -> Membresia
    func pagarMembresia(metodo: Membresia.Metodo, titular: String, numero: String, venceMes: Int, venceAnio: Int) async throws -> Membresia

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
    /// IA: sugiere material, título y estado físico a partir de una foto JPEG.
    func detectarMaterial(foto: Data) async throws -> DeteccionMaterial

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
