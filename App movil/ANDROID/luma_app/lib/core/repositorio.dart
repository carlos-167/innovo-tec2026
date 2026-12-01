// Acceso a datos contra la API de Django. Espejo de APIEcoRepository.swift.
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'formato.dart';
import 'mapeo.dart';
import 'modelos.dart';

class Repositorio {
  Repositorio({ClienteApi? cliente}) : _api = cliente ?? ClienteApi();

  final ClienteApi _api;
  Usuario? _yo;

  /// Clasificación de cada material (viene en el catálogo, no en la publicación).
  final Map<int, Clasificacion> _clasificaciones = {};

  int get _miId => _yo?.id ?? -1;

  // --- Sesión ---

  Future<Usuario?> sesionGuardada() async {
    _api.token = await AlmacenToken.leer();
    if (_api.token == null) return null;
    try {
      _yo = Mapeo.usuario(await _api.get('yo/') as Json);
      return _yo;
    } on ErrorApi catch (e) {
      if (e.noAutorizado) {
        await _olvidarSesion();
        return null;
      }
      rethrow;
    }
  }

  Future<Usuario> iniciarSesion(String usuario, String contrasena) async {
    final r = await _api.post('auth/login/', cuerpo: {'usuario': usuario.trim(), 'contrasena': contrasena}) as Json;
    final token = r['token'] as String;
    _api.token = token;
    await AlmacenToken.guardar(token);
    _yo = Mapeo.usuario(r['usuario'] as Json);
    return _yo!;
  }

  Future<void> cerrarSesion() async {
    try {
      await _api.ejecutar('auth/logout/');
    } catch (_) {}
    await _olvidarSesion();
  }

  Future<void> _olvidarSesion() async {
    _api.token = null;
    await AlmacenToken.borrar();
    _yo = null;
  }

  // --- Lecturas ---

  Future<List<MaterialCatalogo>> materiales() async {
    final categorias = (await _api.get('catalogo/') as List).cast<Json>();
    final resultado = <MaterialCatalogo>[];
    for (final cat in categorias) {
      final clasificacion = Mapeo.clasificacion(Mapeo.texto(cat['tipo']));
      for (final m in (cat['materiales'] as List? ?? const []).cast<Json>()) {
        _clasificaciones[m['id'] as int] = clasificacion;
        resultado.add(Mapeo.material(m, clasificacion));
      }
    }
    return resultado;
  }

  Future<List<Publicacion>> publicaciones() async {
    final visibles = await _api.todas('publicaciones/');
    final mias = await _api.todas('mis-publicaciones/');
    final porId = <int, Json>{for (final p in [...visibles, ...mias]) p['id'] as int: p};
    return porId.values.map(_publicacion).toList()..sort((a, b) => b.creadaEn.compareTo(a.creadaEn));
  }

  Future<List<Solicitud>> solicitudes() async {
    final recibidas = await _api.todas('solicitudes/', consulta: {'tipo': 'recibidas'});
    final enviadas = await _api.todas('solicitudes/', consulta: {'tipo': 'enviadas'});
    return [
      ...recibidas.map((s) => Mapeo.solicitud(s, yo: _miId, recibida: true)),
      ...enviadas.map((s) => Mapeo.solicitud(s, yo: _miId, recibida: false)),
    ]..sort((a, b) => b.creadaEn.compareTo(a.creadaEn));
  }

  Future<List<Operacion>> operaciones() async =>
      (await _api.todas('operaciones/')).map((o) => Mapeo.operacion(o, yo: _miId)).toList();

  Future<List<PublicacionAlimento>> alimentos() async {
    final publicados = await _api.todas('alimentos/', consulta: {'incluir_vencidos': '1'});
    final mios = await _api.todas('mis-alimentos/');
    final solicitados = await _api.todas('alimentos/solicitados/');
    final porId = <int, Json>{for (final a in [...publicados, ...mios, ...solicitados]) a['id'] as int: a};
    return porId.values.map((a) => Mapeo.alimento(a, yo: _miId)).toList()
      ..sort((a, b) => b.creadaEn.compareTo(a.creadaEn));
  }

  // --- Notificaciones: lo leído se recuerda en el teléfono ---

  static String _claveLectura(int usuarioId) => 'notificaciones.leidas.$usuarioId';

  Future<List<Notificacion>> notificaciones(int usuarioId) async {
    final lista = (await _api.get('notificaciones/') as List).cast<Json>();
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_claveLectura(usuarioId));
    final ultimaLectura = ms == null ? DateTime.fromMillisecondsSinceEpoch(0) : DateTime.fromMillisecondsSinceEpoch(ms);
    return [
      for (final n in lista)
        if (TipoNotificacion.desde(Mapeo.texto(n['tipo'])) case final tipo?)
          Notificacion(
            id: n['id'] as int,
            tipo: tipo,
            titulo: Mapeo.texto(n['titulo']),
            mensaje: Mapeo.texto(n['mensaje']),
            operacionId: n['operacion_id'] as int?,
            publicacionId: n['publicacion_id'] as int?,
            leida: !(Mapeo.fecha(n['creada_en']) ?? DateTime.now()).isAfter(ultimaLectura),
            creadaEn: Mapeo.fecha(n['creada_en']) ?? DateTime.now(),
          ),
    ];
  }

  Future<void> marcarNotificacionesLeidas(int usuarioId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_claveLectura(usuarioId), DateTime.now().millisecondsSinceEpoch);
  }

  // --- Publicaciones ---

  Future<void> crearPublicacion(NuevaPublicacion b, Usuario usuario) async {
    final errores = b.validar();
    if (errores.isNotEmpty) throw ErrorApi(errores.join('\n'));
    final cuerpo = <String, dynamic>{
      'titulo': b.titulo.trim(),
      'material': b.materialId ?? 0,
      'descripcion': b.descripcion,
      'cantidad': textoApi(b.cantidad),
      'unidad': Mapeo.codigoUnidad(b.unidad),
      'estado_fisico': b.estadoFisico.name,
      'modalidad': b.modalidad.name,
      'precio_unitario': textoApi(b.precioNormalizado),
      'municipio': b.municipio,
      'estado_geo': b.estadoEntidad,
      'tipo_recoleccion': b.recoleccion.codigo,
      'frecuencia': b.frecuencia == Frecuencia.recurrente ? 'mensual' : '',
      // Las empresas publican a su nombre; los particulares, sin empresa.
      if (usuario.empresa?.verificacion == Verificacion.aprobada) 'empresa': usuario.empresa!.id,
    };
    final foto = b.foto;
    if (foto != null) {
      await _api.subir('mis-publicaciones/', campos: cuerpo.map((k, v) => MapEntry(k, '$v')), imagen: foto);
    } else {
      await _api.post('mis-publicaciones/', cuerpo: cuerpo);
    }
  }

  Future<DeteccionMaterial> detectarMaterial(List<int> foto) async {
    final d = Mapeo.deteccion(await _api.subir('ia/detectar-material/', imagen: foto) as Json);
    if (kDebugMode) debugPrint('[IA] Detección: material=${d.material} id=${d.materialId} confianza=${d.confianza}');
    return d;
  }

  Future<void> alternarPausa(int publicacionId) async {
    final actual = await _api.get('mis-publicaciones/$publicacionId/') as Json;
    final accion = actual['estado'] == 'pausada' ? 'reanudar' : 'pausar';
    await _api.ejecutar('mis-publicaciones/$publicacionId/$accion/');
  }

  // --- Negociación ---

  Future<void> enviarSolicitud(int publicacionId, double cantidad, double precio, String mensaje) async {
    await _api.post(
      'publicaciones/$publicacionId/solicitar/',
      cuerpo: {
        'cantidad': textoApi(cantidad),
        'mensaje': mensaje,
        if (precio > 0) 'precio_propuesto': textoApi(precio),
      },
      // La misma clave en un reintento evita solicitudes duplicadas (RNF-011).
      encabezados: {'Idempotency-Key': '${DateTime.now().microsecondsSinceEpoch}-$publicacionId-$_miId'},
    );
  }

  Future<void> aceptarSolicitud(int id, ModalidadCobro cobro) =>
      _api.post('solicitudes/$id/aceptar/', cuerpo: {'modalidad_cobro': cobro.name});

  Future<void> rechazarSolicitud(int id) => _api.ejecutar('solicitudes/$id/rechazar/');

  // --- Operaciones ---

  static String _hoy() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  Future<void> avanzarOperacion(int id, EstadoOperacion estado) async {
    switch (estado) {
      case EstadoOperacion.programada:
        await _api.ejecutar('operaciones/$id/programar/', cuerpo: {'fecha': _hoy()});
      case EstadoOperacion.enTransito:
        await _api.ejecutar('operaciones/$id/en-transito/');
      default:
        throw const ErrorApi('Este paso lo registra administración desde el panel web.');
    }
  }

  /// En la API la entrega son tres pasos: programar → registrar lo entregado → confirmar lo aceptado.
  Future<void> confirmarEntrega(int operacionId, double entregada, double aceptada) async {
    final actual = await _api.get('operaciones/$operacionId/') as Json;
    var estado = Mapeo.texto(actual['estado']);
    if (estado == 'aceptada') {
      await _api.ejecutar('operaciones/$operacionId/programar/', cuerpo: {'fecha': _hoy()});
      estado = 'programada';
    }
    if (estado == 'programada' || estado == 'en_transito') {
      await _api.ejecutar('operaciones/$operacionId/registrar-entrega/', cuerpo: {'cantidad_entregada': textoApi(entregada)});
    }
    await _api.ejecutar('operaciones/$operacionId/confirmar-recepcion/', cuerpo: {'cantidad_aceptada': textoApi(aceptada)});
  }

  Future<void> registrarAprovechamiento(int operacionId, double cantidad) =>
      _api.ejecutar('operaciones/$operacionId/aprovechamiento/', cuerpo: {'cantidad_aprovechada': textoApi(cantidad)});

  Future<void> cancelarOperacion(int id, String motivo) => _api.ejecutar('operaciones/$id/cancelar/', cuerpo: {'motivo': motivo});

  // --- Alimentos ---

  Future<void> publicarAlimento(NuevoAlimento b, Usuario usuario) async {
    final dia = DateFormat('yyyy-MM-dd');
    final inicio = b.ventanaInicio, fin = b.ventanaFin;
    final empresa = usuario.empresa;
    await _api.post('mis-alimentos/', cuerpo: {
      'nombre': b.nombre.trim(),
      'tipo_alimento': Mapeo.tipoAlimento(b.categoria),
      'cantidad_kg': textoApi(b.cantidad),
      'conservacion': b.conservacion?.name ?? 'ambiente',
      'indicaciones_conservacion': b.instrucciones,
      'modalidad': b.modalidad.codigo,
      'precio_por_kg': textoApi(b.precioNormalizado),
      if (b.fechaCaducidad != null) 'fecha_caducidad': dia.format(b.fechaCaducidad!),
      if (b.fechaConsumoPreferente != null) 'fecha_consumo_preferente': dia.format(b.fechaConsumoPreferente!),
      if (inicio != null && fin != null && inicio.isBefore(fin)) 'horario_entrega': '${fechaHora(inicio)} – ${fechaHora(fin)}',
      if (empresa != null && empresa.verificacion == Verificacion.aprobada) ...{
        'empresa': empresa.id,
        'municipio': empresa.municipio,
        'estado_geo': empresa.estado,
      },
    });
  }

  Future<void> reservarAlimento(int id) => _api.ejecutar('alimentos/$id/solicitar/');

  Publicacion _publicacion(Json d) {
    final m = d['material'] as Json;
    final material = Mapeo.material(m, _clasificaciones[m['id'] as int] ?? Clasificacion.residuo);
    return Mapeo.publicacion(d, yo: _miId, material: material);
  }
}
