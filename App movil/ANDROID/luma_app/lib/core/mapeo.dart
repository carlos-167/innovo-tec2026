// JSON de la API (snake_case) → modelos de la app. Espejo de MapeoAPI.swift.
import 'modelos.dart';

typedef Json = Map<String, dynamic>;

class Mapeo {
  static double? decimal(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    final t = v.toString();
    return t.isEmpty ? null : double.tryParse(t);
  }

  static double decimal0(dynamic v) => decimal(v) ?? 0;

  static String texto(dynamic v) => v?.toString() ?? '';

  static DateTime? fecha(dynamic v) {
    final t = v?.toString();
    if (t == null || t.isEmpty) return null;
    return DateTime.tryParse(t)?.toLocal();
  }

  /// La API usa "lt" para litros.
  static Unidad unidad(String codigo) => switch (codigo) {
        'lt' || 'l' => Unidad.l,
        'ton' => Unidad.ton,
        'pza' => Unidad.pza,
        'm3' => Unidad.m3,
        _ => Unidad.kg,
      };

  static String codigoUnidad(Unidad u) => u == Unidad.l ? 'lt' : u.name;

  static Usuario usuario(Json d) {
    final empresas = (d['empresas'] as List? ?? const []).cast<Json>();
    final e = empresas.isEmpty ? null : empresas.first;
    return Usuario(
      id: d['id'] as int,
      nombre: texto(d['nombre']),
      email: texto(d['email']),
      roles: (d['roles'] as List? ?? const []).map((r) => RolCodigo.desde(r.toString())).whereType<RolCodigo>().toList(),
      empresa: e == null
          ? null
          : Empresa(
              id: e['id'] as int,
              razonSocial: texto(e['razon_social']),
              nombreComercial: texto(e['nombre']),
              rfc: texto(e['rfc']),
              estado: texto(e['estado_geo']),
              municipio: texto(e['municipio']),
              verificacion: Verificacion.desde(texto(e['estado_verificacion'])),
            ),
    );
  }

  static Clasificacion clasificacion(String tipoCategoria) => switch (tipoCategoria) {
        'reutilizable' => Clasificacion.reutilizable,
        'especializada' => Clasificacion.especializado,
        _ => Clasificacion.residuo,
      };

  static MaterialCatalogo material(Json d, Clasificacion clasificacion) => MaterialCatalogo(
        id: d['id'] as int,
        nombre: texto(d['nombre']),
        categoria: texto(d['categoria_nombre']),
        clasificacion: clasificacion,
        unidad: unidad(texto(d['unidad'])),
      );

  static EstadoPublicacion estadoPublicacion(String codigo) => switch (codigo) {
        'pendiente' || 'pendiente_revision' => EstadoPublicacion.pendienteRevision,
        'publicada' => EstadoPublicacion.publicada,
        'reservada_parcial' => EstadoPublicacion.reservadaParcial,
        'reservada' => EstadoPublicacion.reservada,
        'agotada' => EstadoPublicacion.agotada,
        'pausada' => EstadoPublicacion.pausada,
        'rechazada' => EstadoPublicacion.rechazada,
        'finalizada' => EstadoPublicacion.finalizada,
        _ => EstadoPublicacion.borrador,
      };

  static Recoleccion recoleccion(String codigo) => switch (codigo) {
        'entrega_generador' => Recoleccion.generador,
        'operador' => Recoleccion.logistica,
        _ => Recoleccion.comprador,
      };

  static Modalidad modalidad(String codigo) => switch (codigo) {
        'donacion' => Modalidad.donacion,
        'intercambio' => Modalidad.intercambio,
        _ => Modalidad.venta,
      };

  static Publicacion publicacion(Json d, {required int yo, required MaterialCatalogo material}) => Publicacion(
        id: d['id'] as int,
        usuarioId: d['es_mia'] == true ? yo : -1,
        oferente: texto(d['propietario_nombre']),
        material: material,
        titulo: texto(d['titulo']),
        descripcion: texto(d['descripcion']),
        modalidad: modalidad(texto(d['modalidad'])),
        estadoFisico: EstadoFisico.desde(texto(d['estado_fisico'])) ?? EstadoFisico.solido,
        cantidadTotal: decimal0(d['cantidad']),
        cantidadReservada: decimal0(d['cantidad_reservada']),
        unidad: unidad(texto(d['unidad'])),
        precioUnitario: decimal0(d['precio_unitario']),
        estado: estadoPublicacion(texto(d['estado'])),
        recoleccion: recoleccion(texto(d['tipo_recoleccion'])),
        frecuencia: texto(d['frecuencia']).isEmpty ? Frecuencia.unica : Frecuencia.recurrente,
        estadoEntidad: texto(d['estado_geo']),
        municipio: texto(d['municipio']),
        creadaEn: fecha(d['creada']) ?? DateTime.now(),
      );

  /// [recibida]: la recibí yo (soy quien publicó); si no, la envié yo.
  static Solicitud solicitud(Json d, {required int yo, required bool recibida}) {
    final estado = switch (texto(d['estado'])) {
      'en_negociacion' => EstadoSolicitud.enNegociacion,
      'aceptada' => EstadoSolicitud.aceptada,
      'rechazada' => EstadoSolicitud.rechazada,
      'cancelada' => EstadoSolicitud.cancelada,
      _ => EstadoSolicitud.enviada,
    };
    return Solicitud(
      id: d['id'] as int,
      publicacionId: d['publicacion'] as int,
      publicacionTitulo: texto(d['publicacion_titulo']),
      generadorId: recibida ? yo : -1,
      solicitanteId: recibida ? -1 : yo,
      solicitanteNombre: texto(d['solicitante_nombre']),
      cantidadSolicitada: decimal0(d['cantidad']),
      precioPropuesto: decimal0(d['precio_propuesto']),
      unidad: unidad(texto(d['unidad'])),
      mensaje: texto(d['mensaje']),
      estado: estado,
      creadaEn: fecha(d['creada']) ?? DateTime.now(),
    );
  }

  static EstadoComision estadoComision(String codigo) {
    for (final e in EstadoComision.values) {
      if (e.name == codigo) return e;
    }
    return EstadoComision.calculada;
  }

  /// La API solo revela MI papel y MI comisión (RNF-013); la contraparte queda con id -1.
  static Operacion operacion(Json d, {required int yo}) {
    final soyGenerador = d['mi_rol'] == 'generador';
    final soyComprador = d['mi_rol'] == 'comprador';
    final u = unidad(texto(d['unidad']));
    final creada = fecha(d['creada']) ?? DateTime.now();
    final miPorcentaje = decimal0(d['mi_porcentaje']);

    final pesos = <RegistroPeso>[
      RegistroPeso(etapa: EtapaPeso.acordada, cantidad: decimal0(d['cantidad_acordada']), unidad: u, fecha: creada),
      for (final (etapa, clave) in [
        (EtapaPeso.entregada, 'cantidad_entregada'),
        (EtapaPeso.aceptada, 'cantidad_aceptada'),
        (EtapaPeso.aprovechada, 'cantidad_aprovechada'),
      ])
        if (decimal(d[clave]) != null) RegistroPeso(etapa: etapa, cantidad: decimal(d[clave])!, unidad: u, fecha: creada),
    ];

    final c = d['mi_comision'] as Json?;
    final comisiones = c == null
        ? <Comision>[]
        : [
            Comision(
              parte: soyGenerador ? ParteComision.generador : ParteComision.comprador,
              porcentaje: decimal0(c['porcentaje']),
              base: decimal0(c['base']),
              monto: decimal0(c['monto']),
              estado: estadoComision(texto(c['estado'])),
            ),
          ];

    final historial = (d['historial'] as List? ?? const []).cast<Json>().map((h) => CambioEstado(
          anterior: EstadoOperacion.desde(texto(h['estado_anterior'])),
          nuevo: EstadoOperacion.desde(texto(h['estado_nuevo'])) ?? EstadoOperacion.aceptada,
          nota: texto(h['nota']),
          fecha: fecha(h['fecha']) ?? creada,
        ));

    return Operacion(
      id: d['id'] as int,
      folio: texto(d['folio']),
      publicacionId: d['publicacion'] as int,
      publicacionTitulo: texto(d['publicacion_titulo']),
      modalidad: modalidad(texto(d['tipo'])),
      generadorId: soyGenerador ? yo : -1,
      generadorNombre: texto(d['generador_nombre']),
      compradorId: soyComprador ? yo : -1,
      compradorNombre: texto(d['comprador_nombre']),
      unidad: u,
      precioUnitario: decimal0(d['precio_unitario']),
      cantidadAcordada: decimal0(d['cantidad_acordada']),
      cantidadEntregada: decimal(d['cantidad_entregada']),
      cantidadAceptada: decimal(d['cantidad_aceptada']),
      porcentajeGenerador: soyGenerador ? miPorcentaje : 0,
      porcentajeComprador: soyComprador ? miPorcentaje : 0,
      modalidadCobro: d['modalidad_cobro'] == 'plataforma' ? ModalidadCobro.plataforma : ModalidadCobro.directo,
      estado: EstadoOperacion.desde(texto(d['estado'])) ?? EstadoOperacion.aceptada,
      historial: historial.toList(),
      pesos: pesos,
      comisiones: comisiones,
      creadaEn: creada,
      accionesServidor: (d['acciones'] as List?)?.map((a) => a.toString()).toList(),
    );
  }

  /// La API tiene más estados de alimento que la app; se agrupan por lo que significan.
  static EstadoAlimento estadoAlimento(String codigo) => switch (codigo) {
        'publicada' => EstadoAlimento.disponible,
        'solicitada' => EstadoAlimento.reservado,
        'entregada' => EstadoAlimento.entregado,
        'vencida' || 'no_aprovechada' => EstadoAlimento.vencido,
        'rechazada' || 'cancelada' => EstadoAlimento.cancelado,
        _ => EstadoAlimento.borrador,
      };

  static PublicacionAlimento alimento(Json d, {required int yo}) {
    var instrucciones = texto(d['indicaciones_conservacion']);
    final horario = texto(d['horario_entrega']);
    if (horario.isNotEmpty) {
      instrucciones += '${instrucciones.isEmpty ? '' : '\n'}Horario de entrega: $horario';
    }
    return PublicacionAlimento(
      id: d['id'] as int,
      establecimientoId: (d['empresa'] as int?) ?? -1,
      establecimiento: texto(d['establecimiento_nombre']),
      publicadoPorId: d['es_mio'] == true ? yo : -1,
      nombre: texto(d['nombre']),
      categoria: texto(d['tipo_alimento_display']),
      cantidad: decimal0(d['cantidad_kg']),
      unidad: Unidad.kg,
      modalidad: d['modalidad'] == 'venta_descuento' ? ModalidadAlimento.ventaDescuento : ModalidadAlimento.donacion,
      precioUnitario: decimal0(d['precio_por_kg']),
      fechaCaducidad: fecha(d['fecha_caducidad']),
      fechaConsumoPreferente: fecha(d['fecha_consumo_preferente']),
      conservacion: Conservacion.desde(texto(d['conservacion'])),
      instrucciones: instrucciones,
      estado: estadoAlimento(texto(d['estado'])),
      reservadoPorId: d['soy_receptor'] == true ? yo : null,
      creadaEn: fecha(d['creada']) ?? DateTime.now(),
    );
  }

  /// La app pide la categoría como texto libre; la API usa códigos fijos.
  static String tipoAlimento(String categoria) {
    const acentos = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u'};
    final c = categoria.toLowerCase().split('').map((l) => acentos[l] ?? l).join();
    if (c.contains('pan')) return 'panaderia';
    if (c.contains('fruta') || c.contains('verdura')) return 'frutas_verduras';
    if (['lact', 'leche', 'yogur', 'queso'].any(c.contains)) return 'lacteos';
    if (['carne', 'pollo', 'pescado'].any(c.contains)) return 'carnes';
    if (['abarrote', 'enlatado', 'seco'].any(c.contains)) return 'abarrotes';
    if (['prepar', 'comida', 'guisado'].any(c.contains)) return 'preparados';
    return 'otro';
  }

  static DeteccionMaterial deteccion(Json d) => DeteccionMaterial(
        materialId: d['material_id'] as int?,
        material: texto(d['material']),
        categoria: texto(d['categoria']),
        unidad: texto(d['unidad']).isEmpty ? null : unidad(texto(d['unidad'])),
        categoriaSugerida: texto(d['categoria_sugerida']),
        confianza: texto(d['confianza']).isEmpty ? 'baja' : texto(d['confianza']),
        queSeVe: texto(d['que_se_ve']),
        titulo: texto(d['titulo']),
        descripcion: texto(d['descripcion']),
        estadoFisico: EstadoFisico.desde(texto(d['estado_fisico'])),
      );
}
