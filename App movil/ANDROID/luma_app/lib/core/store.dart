// Estado de la app (ChangeNotifier). Espejo de AppStore.swift: las pantallas leen
// de aquí y llaman acciones async; cada pantalla decide cómo mostrar el error.
import 'package:flutter/foundation.dart';

import 'api.dart';
import 'dominio.dart';
import 'modelos.dart';
import 'repositorio.dart';

class AppStore extends ChangeNotifier {
  AppStore({Repositorio? repositorio}) : _repo = repositorio ?? Repositorio();

  final Repositorio _repo;

  Usuario? usuario;
  List<MaterialCatalogo> materiales = [];
  List<Publicacion> publicaciones = [];
  List<Solicitud> solicitudes = [];
  List<Operacion> operaciones = [];
  List<PublicacionAlimento> alimentos = [];
  List<Notificacion> notificaciones = [];

  bool cargando = false;
  String? errorDeCarga;

  /// true mientras se revisa si hay una sesión guardada al abrir la app.
  bool restaurandoSesion = true;

  // --- Sesión ---

  /// Al abrir la app: si hay un token guardado, entra sin pedir contraseña.
  Future<void> restaurarSesion() async {
    restaurandoSesion = true;
    notifyListeners();
    try {
      usuario = await _repo.sesionGuardada();
    } catch (_) {
      usuario = null;
    }
    restaurandoSesion = false;
    notifyListeners();
    if (usuario != null) await refrescar();
  }

  /// Igual que en la web: nombre de usuario (o correo) y contraseña.
  Future<void> iniciarSesion(String nombre, String contrasena) async {
    usuario = await _repo.iniciarSesion(nombre, contrasena);
    notifyListeners();
    await refrescar();
  }

  void cerrarSesion() {
    _repo.cerrarSesion();
    usuario = null;
    solicitudes = [];
    operaciones = [];
    alimentos = [];
    notificaciones = [];
    publicaciones = [];
    notifyListeners();
  }

  // --- Carga ---

  Future<void> refrescar() async {
    final u = usuario;
    if (u == null) return;
    cargando = true;
    notifyListeners();
    try {
      materiales = await _repo.materiales();
      publicaciones = await _repo.publicaciones();
      solicitudes = await _repo.solicitudes();
      operaciones = await _repo.operaciones();
      alimentos = await _repo.alimentos();
      // Los avisos no deben impedir ver lo demás si fallan.
      try {
        notificaciones = await _repo.notificaciones(u.id);
      } catch (_) {}
      errorDeCarga = null;
    } on ErrorApi catch (e) {
      if (e.noAutorizado) {
        cerrarSesion();
      } else {
        errorDeCarga = e.mensaje;
      }
    } catch (e) {
      errorDeCarga = e.toString();
    }
    cargando = false;
    notifyListeners();
  }

  // --- Consultas derivadas ---

  Publicacion? publicacion(int id) => publicaciones.where((p) => p.id == id).firstOrNull;
  Operacion? operacion(int id) => operaciones.where((o) => o.id == id).firstOrNull;
  PublicacionAlimento? alimento(int id) => alimentos.where((a) => a.id == id).firstOrNull;

  List<Publicacion> get publicacionesVisibles => publicaciones.where((p) => p.esVisible).toList();

  List<Publicacion> get misPublicaciones => publicaciones.where((p) => p.usuarioId == usuario?.id).toList();

  List<PublicacionAlimento> get misAlimentos => alimentos.where((a) => a.publicadoPorId == usuario?.id).toList();

  /// Solicitudes que esperan respuesta de quien publicó.
  List<Solicitud> get solicitudesPorResponder =>
      solicitudes.where((s) => s.generadorId == usuario?.id && s.estaAbierta).toList();

  List<Solicitud> get solicitudesEnviadas => solicitudes.where((s) => s.solicitanteId == usuario?.id).toList();

  List<Solicitud> solicitudesAbiertas(int publicacionId) =>
      solicitudes.where((s) => s.publicacionId == publicacionId && s.estaAbierta).toList();

  List<Operacion> get misOperaciones {
    final id = usuario?.id;
    if (id == null) return [];
    return operaciones.where((o) => o.participa(id)).toList();
  }

  /// Operaciones donde me toca confirmar la entrega.
  List<Operacion> get entregasPorConfirmar =>
      operaciones.where((o) => o.compradorId == usuario?.id && o.puedeRegistrarEntrega).toList();

  int get notificacionesSinLeer => notificaciones.where((n) => !n.leida).length;

  // --- Acciones ---

  Usuario _sesion() {
    final u = usuario;
    if (u == null) throw ErrorDominio.sesionRequerida;
    return u;
  }

  Future<void> crearPublicacion(NuevaPublicacion borrador) async {
    await _repo.crearPublicacion(borrador, _sesion());
    await refrescar();
  }

  Future<DeteccionMaterial> detectarMaterial(List<int> foto) {
    _sesion();
    return _repo.detectarMaterial(foto);
  }

  Future<void> alternarPausa(int publicacionId) async {
    _sesion();
    await _repo.alternarPausa(publicacionId);
    await refrescar();
  }

  Future<void> enviarSolicitud(int publicacionId, double cantidad, double precio, String mensaje) async {
    _sesion();
    await _repo.enviarSolicitud(publicacionId, cantidad, precio, mensaje);
    await refrescar();
  }

  Future<void> aceptarSolicitud(int id, ModalidadCobro cobro) async {
    _sesion();
    await _repo.aceptarSolicitud(id, cobro);
    await refrescar();
  }

  Future<void> rechazarSolicitud(int id) async {
    _sesion();
    await _repo.rechazarSolicitud(id);
    await refrescar();
  }

  Future<void> avanzar(int operacionId, EstadoOperacion estado) async {
    _sesion();
    await _repo.avanzarOperacion(operacionId, estado);
    await refrescar();
  }

  Future<void> confirmarEntrega(int operacionId, double entregada, double aceptada) async {
    _sesion();
    await _repo.confirmarEntrega(operacionId, entregada, aceptada);
    await refrescar();
  }

  Future<void> registrarAprovechamiento(int operacionId, double cantidad) async {
    _sesion();
    await _repo.registrarAprovechamiento(operacionId, cantidad);
    await refrescar();
  }

  Future<void> cancelarOperacion(int operacionId, String motivo) async {
    _sesion();
    await _repo.cancelarOperacion(operacionId, motivo);
    await refrescar();
  }

  Future<void> publicarAlimento(NuevoAlimento borrador) async {
    await _repo.publicarAlimento(borrador, _sesion());
    await refrescar();
  }

  Future<void> reservarAlimento(int id) async {
    _sesion();
    await _repo.reservarAlimento(id);
    await refrescar();
  }

  Future<void> marcarNotificacionesLeidas() async {
    final u = usuario;
    if (u == null || notificacionesSinLeer == 0) return;
    await _repo.marcarNotificacionesLeidas(u.id);
    await refrescar();
  }
}
