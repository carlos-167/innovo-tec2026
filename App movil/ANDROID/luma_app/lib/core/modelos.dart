// Modelos de la app: espejo de Core/Models en iOS.

enum Tono { neutro, info, aviso, exito, peligro }

/// Todo estado que se muestra como etiqueta de color.
abstract interface class EstadoMostrable {
  String get etiqueta;
  Tono get tono;
}

// ---------------------------------------------------------------------------
// Catálogo
// ---------------------------------------------------------------------------

enum Unidad {
  kg('Kilogramo', 'kg', 1.0),
  ton('Tonelada', 't', 1000.0),
  pza('Pieza', 'pza', null),
  l('Litro', 'L', null),
  m3('Metro cúbico', 'm³', null);

  const Unidad(this.nombre, this.simbolo, this.factorKg);
  final String nombre;
  final String simbolo;

  /// Para estadísticas: solo kg y t se suman como peso.
  final double? factorKg;
}

enum Clasificacion {
  residuo('Residuo comercializable'),
  reutilizable('Producto reutilizable'),
  especializado('Requiere gestión especializada');

  const Clasificacion(this.etiqueta);
  final String etiqueta;
}

class MaterialCatalogo {
  const MaterialCatalogo({required this.id, required this.nombre, required this.categoria, required this.clasificacion, required this.unidad});
  final int id;
  final String nombre;
  final String categoria;
  final Clasificacion clasificacion;
  final Unidad unidad;
}

enum Modalidad {
  venta('Venta'),
  donacion('Donación'),
  intercambio('Intercambio');

  const Modalidad(this.etiqueta);
  final String etiqueta;

  /// RN-006 / RN-007: solo las ventas generan comisión.
  bool get generaComision => this == Modalidad.venta;
}

// ---------------------------------------------------------------------------
// Usuario
// ---------------------------------------------------------------------------

enum RolCodigo {
  superadmin('R01', 'Superadministrador'),
  adminOperativo('R02', 'Administrador operativo'),
  adminFinanciero('R03', 'Administrador financiero'),
  generador('R04', 'Generador'),
  comprador('R05', 'Comprador'),
  gestor('R06', 'Gestor'),
  operadorLogistico('R07', 'Operador logístico'),
  particular('R08', 'Usuario particular'),
  editor('R09', 'Editor de contenido');

  const RolCodigo(this.codigo, this.nombre);
  final String codigo;
  final String nombre;

  static RolCodigo? desde(String codigo) {
    for (final r in values) {
      if (r.codigo == codigo) return r;
    }
    return null;
  }
}

enum Verificacion implements EstadoMostrable {
  pendiente('Pendiente', Tono.aviso),
  enRevision('En revisión', Tono.aviso),
  aprobada('Verificada', Tono.exito),
  rechazada('Rechazada', Tono.peligro),
  suspendida('Suspendida', Tono.peligro);

  const Verificacion(this.etiqueta, this.tono);
  @override
  final String etiqueta;
  @override
  final Tono tono;

  static Verificacion desde(String codigo) => switch (codigo) {
        'en_revision' => enRevision,
        'aprobada' => aprobada,
        'rechazada' => rechazada,
        'suspendida' => suspendida,
        _ => pendiente,
      };
}

class Empresa {
  const Empresa({
    required this.id,
    required this.razonSocial,
    required this.nombreComercial,
    required this.rfc,
    required this.estado,
    required this.municipio,
    required this.verificacion,
  });
  final int id;
  final String razonSocial;
  final String nombreComercial;
  final String rfc;
  final String estado;
  final String municipio;
  final Verificacion verificacion;
}

class Usuario {
  const Usuario({required this.id, required this.nombre, required this.email, required this.roles, this.empresa});
  final int id;
  final String nombre;
  final String email;
  final List<RolCodigo> roles;
  final Empresa? empresa;

  /// R04 generador y R08 particular publican.
  bool get puedePublicar => roles.any((r) => [RolCodigo.generador, RolCodigo.particular, RolCodigo.superadmin].contains(r));

  /// R05 comprador, R06 gestor y R08 particular solicitan.
  bool get puedeSolicitar =>
      roles.any((r) => [RolCodigo.comprador, RolCodigo.gestor, RolCodigo.particular, RolCodigo.superadmin].contains(r));

  /// Los alimentos se publican a nombre de un establecimiento verificado.
  bool get puedePublicarAlimentos => puedePublicar && empresa?.verificacion == Verificacion.aprobada;

  String get nombreVisible => empresa?.nombreComercial ?? nombre;
}

// ---------------------------------------------------------------------------
// Publicaciones
// ---------------------------------------------------------------------------

enum EstadoPublicacion implements EstadoMostrable {
  borrador('Borrador', Tono.neutro),
  pendienteRevision('Pendiente de revisión', Tono.aviso),
  publicada('Publicada', Tono.exito),
  reservadaParcial('Reservada parcialmente', Tono.aviso),
  reservada('Reservada', Tono.info),
  agotada('Agotada', Tono.info),
  pausada('Pausada', Tono.neutro),
  rechazada('Rechazada', Tono.peligro),
  finalizada('Finalizada', Tono.neutro);

  const EstadoPublicacion(this.etiqueta, this.tono);
  @override
  final String etiqueta;
  @override
  final Tono tono;

  /// Lo único que aparece en Explorar.
  bool get visible => this == publicada || this == reservadaParcial;
}

enum EstadoFisico {
  solido('Sólido'),
  liquido('Líquido'),
  granel('A granel'),
  empacado('Empacado');

  const EstadoFisico(this.etiqueta);
  final String etiqueta;

  static EstadoFisico? desde(String codigo) {
    for (final e in values) {
      if (e.name == codigo) return e;
    }
    return null;
  }
}

enum Recoleccion {
  comprador('Lo recoge el comprador', 'recoge_comprador'),
  generador('Lo entrega el generador', 'entrega_generador'),
  logistica('Operador logístico', 'operador');

  const Recoleccion(this.etiqueta, this.codigo);
  final String etiqueta;
  final String codigo;
}

enum Frecuencia {
  unica('Única'),
  recurrente('Recurrente');

  const Frecuencia(this.etiqueta);
  final String etiqueta;
}

class Publicacion {
  const Publicacion({
    required this.id,
    required this.usuarioId,
    required this.oferente,
    required this.material,
    required this.titulo,
    required this.descripcion,
    required this.modalidad,
    required this.estadoFisico,
    required this.cantidadTotal,
    required this.cantidadReservada,
    required this.unidad,
    required this.precioUnitario,
    required this.estado,
    required this.recoleccion,
    required this.frecuencia,
    required this.estadoEntidad,
    required this.municipio,
    required this.creadaEn,
  });

  final int id;
  final int usuarioId;
  final String oferente;
  final MaterialCatalogo material;
  final String titulo;
  final String descripcion;
  final Modalidad modalidad;
  final EstadoFisico estadoFisico;
  final double cantidadTotal;
  final double cantidadReservada;
  final Unidad unidad;
  final double precioUnitario;
  final EstadoPublicacion estado;
  final Recoleccion recoleccion;
  final Frecuencia frecuencia;
  final String estadoEntidad;
  final String municipio;
  final DateTime creadaEn;

  double get cantidadDisponible => cantidadTotal - cantidadReservada;
  bool get esVisible => estado.visible;
  String get ubicacion => [municipio, estadoEntidad].where((s) => s.isNotEmpty).join(', ');
}

/// Borrador del formulario «Publicar material».
class NuevaPublicacion {
  int? materialId;
  String titulo = '';
  String descripcion = '';
  Modalidad modalidad = Modalidad.venta;
  EstadoFisico estadoFisico = EstadoFisico.solido;
  double cantidad = 0;
  Unidad unidad = Unidad.kg;
  double precioUnitario = 0;
  Recoleccion recoleccion = Recoleccion.comprador;
  Frecuencia frecuencia = Frecuencia.unica;
  String estadoEntidad = '';
  String municipio = '';

  /// Foto en JPEG ya reducida. Se sube con la publicación y sirve para la detección con IA.
  List<int>? foto;

  List<String> validar() {
    final errores = <String>[];
    if (materialId == null) errores.add('Elige el material.');
    if (titulo.trim().isEmpty) errores.add('Escribe un título.');
    if (cantidad <= 0) errores.add('La cantidad debe ser mayor que cero.');
    if (modalidad == Modalidad.venta && precioUnitario <= 0) errores.add('Una venta requiere un precio mayor que cero.');
    if (precioUnitario < 0) errores.add('El precio no puede ser negativo.');
    return errores;
  }

  /// Donaciones e intercambios se guardan con precio 0.
  double get precioNormalizado => modalidad == Modalidad.venta ? precioUnitario : 0;
}

enum EstadoSolicitud implements EstadoMostrable {
  enviada('Enviada', Tono.aviso),
  enNegociacion('En negociación', Tono.aviso),
  aceptada('Aceptada', Tono.exito),
  rechazada('Rechazada', Tono.peligro),
  cancelada('Cancelada', Tono.neutro);

  const EstadoSolicitud(this.etiqueta, this.tono);
  @override
  final String etiqueta;
  @override
  final Tono tono;
}

class Solicitud {
  const Solicitud({
    required this.id,
    required this.publicacionId,
    required this.publicacionTitulo,
    required this.generadorId,
    required this.solicitanteId,
    required this.solicitanteNombre,
    required this.cantidadSolicitada,
    required this.precioPropuesto,
    required this.unidad,
    required this.mensaje,
    required this.estado,
    required this.creadaEn,
  });
  final int id;
  final int publicacionId;
  final String publicacionTitulo;
  final int generadorId;
  final int solicitanteId;
  final String solicitanteNombre;
  final double cantidadSolicitada;
  final double precioPropuesto;
  final Unidad unidad;
  final String mensaje;
  final EstadoSolicitud estado;
  final DateTime creadaEn;

  bool get estaAbierta => estado == EstadoSolicitud.enviada || estado == EstadoSolicitud.enNegociacion;
}

// ---------------------------------------------------------------------------
// Operaciones
// ---------------------------------------------------------------------------

enum EstadoOperacion implements EstadoMostrable {
  solicitada('solicitada', 'Solicitada', Tono.aviso),
  enNegociacion('en_negociacion', 'En negociación', Tono.aviso),
  aceptada('aceptada', 'Aceptada', Tono.info),
  pendientePago('pendiente_pago', 'Pendiente de pago', Tono.aviso),
  programada('programada', 'Programada', Tono.info),
  enTransito('en_transito', 'En tránsito', Tono.info),
  entregada('entregada', 'Entregada', Tono.exito),
  enConfirmacion('en_confirmacion', 'En confirmación', Tono.aviso),
  conciliada('conciliada', 'Conciliada', Tono.exito),
  finalizada('finalizada', 'Finalizada', Tono.exito),
  cancelada('cancelada', 'Cancelada', Tono.peligro),
  enDisputa('en_disputa', 'En disputa', Tono.peligro);

  const EstadoOperacion(this.codigo, this.etiqueta, this.tono);
  final String codigo;
  @override
  final String etiqueta;
  @override
  final Tono tono;

  static EstadoOperacion? desde(String codigo) {
    for (final e in values) {
      if (e.codigo == codigo) return e;
    }
    return null;
  }

  /// La entrega real solo se registra cuando el material ya puede moverse.
  bool get permiteConfirmarEntrega => this == aceptada || this == programada || this == enTransito;
  bool get esActiva => this != finalizada && this != cancelada && this != conciliada;
  bool get esCompletada => this == conciliada || this == finalizada;

  List<EstadoOperacion> get siguientes => switch (this) {
        solicitada || enNegociacion => [aceptada, cancelada],
        aceptada => [pendientePago, programada, entregada, cancelada],
        pendientePago => [programada, cancelada],
        programada => [enTransito, entregada, cancelada],
        enTransito => [entregada, enDisputa],
        entregada => [enConfirmacion, finalizada, enDisputa],
        enConfirmacion => [conciliada, finalizada, enDisputa],
        conciliada => [finalizada],
        enDisputa => [enConfirmacion, cancelada],
        finalizada || cancelada => [],
      };
}

enum ModalidadCobro {
  directo('Pago directo entre participantes',
      'El material se paga directamente al generador. EcoCircular solo cobra su comisión a cada parte.'),
  plataforma('Pago mediante EcoCircular',
      'El comprador paga a EcoCircular; la plataforma liquida al generador descontando comisiones (simulado).');

  const ModalidadCobro(this.etiqueta, this.explicacion);
  final String etiqueta;
  final String explicacion;
}

enum ParteComision {
  generador('Generador'),
  comprador('Comprador');

  const ParteComision(this.etiqueta);
  final String etiqueta;
}

enum EstadoComision implements EstadoMostrable {
  calculada('Calculada', Tono.info),
  exigible('Exigible', Tono.aviso),
  cobrada('Cobrada', Tono.exito),
  facturada('Facturada', Tono.exito),
  cancelada('Cancelada', Tono.neutro);

  const EstadoComision(this.etiqueta, this.tono);
  @override
  final String etiqueta;
  @override
  final Tono tono;
}

class Comision {
  const Comision({required this.parte, required this.porcentaje, required this.base, required this.monto, required this.estado});
  final ParteComision parte;
  final double porcentaje;
  final double base;
  final double monto;
  final EstadoComision estado;
}

enum EtapaPeso {
  publicada('Publicada'),
  solicitada('Solicitada'),
  acordada('Acordada'),
  entregada('Entregada'),
  aceptada('Aceptada'),
  aprovechada('Aprovechada');

  const EtapaPeso(this.etiqueta);
  final String etiqueta;
}

class RegistroPeso {
  const RegistroPeso({required this.etapa, required this.cantidad, required this.unidad, required this.fecha});
  final EtapaPeso etapa;
  final double cantidad;
  final Unidad unidad;
  final DateTime fecha;
}

class CambioEstado {
  const CambioEstado({this.anterior, required this.nuevo, required this.nota, required this.fecha});
  final EstadoOperacion? anterior;
  final EstadoOperacion nuevo;
  final String nota;
  final DateTime fecha;
}

class Operacion {
  const Operacion({
    required this.id,
    required this.folio,
    required this.publicacionId,
    required this.publicacionTitulo,
    required this.modalidad,
    required this.generadorId,
    required this.generadorNombre,
    required this.compradorId,
    required this.compradorNombre,
    required this.unidad,
    required this.precioUnitario,
    required this.cantidadAcordada,
    this.cantidadEntregada,
    this.cantidadAceptada,
    required this.porcentajeGenerador,
    required this.porcentajeComprador,
    required this.modalidadCobro,
    required this.estado,
    required this.historial,
    required this.pesos,
    required this.comisiones,
    required this.creadaEn,
    this.accionesServidor,
  });

  final int id;
  final String folio;
  final int publicacionId;
  final String publicacionTitulo;
  final Modalidad modalidad;
  final int generadorId;
  final String generadorNombre;
  final int compradorId;
  final String compradorNombre;
  final Unidad unidad;
  final double precioUnitario;
  final double cantidadAcordada;
  final double? cantidadEntregada;
  final double? cantidadAceptada;
  final double porcentajeGenerador;
  final double porcentajeComprador;
  final ModalidadCobro modalidadCobro;
  final EstadoOperacion estado;
  final List<CambioEstado> historial;
  final List<RegistroPeso> pesos;
  final List<Comision> comisiones;
  final DateTime creadaEn;

  /// Siguientes pasos que indica la API («programar», «registrar_entrega»…).
  final List<String>? accionesServidor;

  bool get puedeRegistrarEntrega {
    final acciones = accionesServidor;
    if (acciones != null) return acciones.contains('registrar_entrega') || acciones.contains('confirmar_recepcion');
    return estado.permiteConfirmarEntrega;
  }

  bool get puedeCancelar {
    final acciones = accionesServidor;
    if (acciones != null) return acciones.contains('cancelar');
    return estado.siguientes.contains(EstadoOperacion.cancelada);
  }

  bool participa(int usuarioId) => generadorId == usuarioId || compradorId == usuarioId;

  ParteComision? parteDe(int usuarioId) {
    if (generadorId == usuarioId) return ParteComision.generador;
    if (compradorId == usuarioId) return ParteComision.comprador;
    return null;
  }

  double porcentajeDe(ParteComision parte) => parte == ParteComision.generador ? porcentajeGenerador : porcentajeComprador;

  /// RNF-013: cada participante ve solo su propia comisión.
  Comision? comisionVisible(int usuarioId) {
    final parte = parteDe(usuarioId);
    if (parte == null) return null;
    for (final c in comisiones) {
      if (c.parte == parte) return c;
    }
    return null;
  }

  double? cantidadEn(EtapaPeso etapa) {
    for (final p in pesos.reversed) {
      if (p.etapa == etapa) return p.cantidad;
    }
    return null;
  }

  Operacion copiar({double? cantidadEntregada, double? cantidadAceptada, List<Comision>? comisiones}) => Operacion(
        id: id,
        folio: folio,
        publicacionId: publicacionId,
        publicacionTitulo: publicacionTitulo,
        modalidad: modalidad,
        generadorId: generadorId,
        generadorNombre: generadorNombre,
        compradorId: compradorId,
        compradorNombre: compradorNombre,
        unidad: unidad,
        precioUnitario: precioUnitario,
        cantidadAcordada: cantidadAcordada,
        cantidadEntregada: cantidadEntregada ?? this.cantidadEntregada,
        cantidadAceptada: cantidadAceptada ?? this.cantidadAceptada,
        porcentajeGenerador: porcentajeGenerador,
        porcentajeComprador: porcentajeComprador,
        modalidadCobro: modalidadCobro,
        estado: estado,
        historial: historial,
        pesos: pesos,
        comisiones: comisiones ?? this.comisiones,
        creadaEn: creadaEn,
        accionesServidor: accionesServidor,
      );
}

// ---------------------------------------------------------------------------
// Alimentos
// ---------------------------------------------------------------------------

enum ModalidadAlimento {
  donacion('Donación', 'donacion'),
  ventaDescuento('Venta con descuento', 'venta_descuento');

  const ModalidadAlimento(this.etiqueta, this.codigo);
  final String etiqueta;
  final String codigo;
}

enum Conservacion {
  ambiente('Temperatura ambiente'),
  refrigerado('Refrigerado'),
  congelado('Congelado');

  const Conservacion(this.etiqueta);
  final String etiqueta;

  static Conservacion? desde(String codigo) {
    for (final c in values) {
      if (c.name == codigo) return c;
    }
    return null;
  }
}

enum EstadoAlimento implements EstadoMostrable {
  borrador('Borrador', Tono.neutro),
  disponible('Disponible', Tono.exito),
  reservado('Reservado', Tono.info),
  entregado('Entregado', Tono.exito),
  vencido('Vencido / no recuperado', Tono.peligro),
  cancelado('Cancelado', Tono.neutro);

  const EstadoAlimento(this.etiqueta, this.tono);
  @override
  final String etiqueta;
  @override
  final Tono tono;
}

DateTime _inicioDia(DateTime f) => DateTime(f.year, f.month, f.day);

class PublicacionAlimento {
  const PublicacionAlimento({
    required this.id,
    required this.establecimientoId,
    required this.establecimiento,
    required this.publicadoPorId,
    required this.nombre,
    required this.categoria,
    required this.cantidad,
    required this.unidad,
    required this.modalidad,
    required this.precioUnitario,
    this.fechaCaducidad,
    this.fechaConsumoPreferente,
    this.conservacion,
    required this.instrucciones,
    required this.estado,
    this.reservadoPorId,
    required this.creadaEn,
  });

  final int id;
  final int establecimientoId;
  final String establecimiento;
  final int publicadoPorId;
  final String nombre;
  final String categoria;
  final double cantidad;
  final Unidad unidad;
  final ModalidadAlimento modalidad;
  final double precioUnitario;
  final DateTime? fechaCaducidad;
  final DateTime? fechaConsumoPreferente;
  final Conservacion? conservacion;
  final String instrucciones;
  final EstadoAlimento estado;
  final int? reservadoPorId;
  final DateTime creadaEn;

  /// Solo la CADUCIDAD vencida bloquea; el consumo preferente vencido no.
  bool estaCaducado([DateTime? hoy]) {
    final c = fechaCaducidad;
    if (c == null) return false;
    return _inicioDia(c).isBefore(_inicioDia(hoy ?? DateTime.now()));
  }

  EstadoAlimento estadoEfectivo([DateTime? hoy]) =>
      estado == EstadoAlimento.disponible && estaCaducado(hoy) ? EstadoAlimento.vencido : estado;

  bool get puedeSolicitarse => estadoEfectivo() == EstadoAlimento.disponible;
}

enum CampoAlimento { nombre, categoria, cantidad, precio, conservacion, fechas, ventana }

class NuevoAlimento {
  String nombre = '';
  String categoria = '';
  double cantidad = 0;
  Unidad unidad = Unidad.kg;
  ModalidadAlimento modalidad = ModalidadAlimento.donacion;
  double precioUnitario = 0;
  Conservacion? conservacion;
  String instrucciones = '';
  DateTime? fechaCaducidad;
  DateTime? fechaConsumoPreferente;
  DateTime? ventanaInicio;
  DateTime? ventanaFin;

  Map<CampoAlimento, String> validar([DateTime? hoy]) {
    final errores = <CampoAlimento, String>{};
    if (nombre.trim().isEmpty) errores[CampoAlimento.nombre] = 'Escribe el nombre del alimento.';
    if (categoria.trim().isEmpty) errores[CampoAlimento.categoria] = 'Indica la categoría (panadería, lácteos, frutas…).';
    if (cantidad <= 0) errores[CampoAlimento.cantidad] = 'La cantidad debe ser mayor que cero.';
    if (modalidad == ModalidadAlimento.ventaDescuento && precioUnitario <= 0) {
      errores[CampoAlimento.precio] = 'La venta con descuento requiere un precio.';
    }
    if (conservacion == null) errores[CampoAlimento.conservacion] = 'Indica cómo debe conservarse el alimento.';
    if (fechaCaducidad == null && fechaConsumoPreferente == null) {
      errores[CampoAlimento.fechas] = 'Indica fecha de caducidad o de consumo preferente.';
    }
    final c = fechaCaducidad;
    if (c != null && _inicioDia(c).isBefore(_inicioDia(hoy ?? DateTime.now()))) {
      errores[CampoAlimento.fechas] = 'Un alimento vencido no puede publicarse como apto para consumo.';
    }
    final inicio = ventanaInicio, fin = ventanaFin;
    if (inicio != null && fin != null && !fin.isAfter(inicio)) {
      errores[CampoAlimento.ventana] = 'El fin del horario de entrega debe ser posterior al inicio.';
    }
    return errores;
  }

  double get precioNormalizado => modalidad == ModalidadAlimento.ventaDescuento ? precioUnitario : 0;
}

// ---------------------------------------------------------------------------
// Notificaciones y detección por foto
// ---------------------------------------------------------------------------

enum TipoNotificacion {
  nuevaSolicitud('nueva_solicitud'),
  contraoferta('contraoferta'),
  ofertaResuelta('oferta_resuelta'),
  comisionPendiente('comision_pendiente'),
  pagoRecibido('pago_recibido'),
  recoleccion('recoleccion'),
  entregaConfirmada('entrega_confirmada'),
  facturaEmitida('factura_emitida'),
  publicacionRevisada('publicacion_revisada'),
  alimentoDisponible('alimento_disponible');

  const TipoNotificacion(this.codigo);
  final String codigo;

  static TipoNotificacion? desde(String codigo) {
    for (final t in values) {
      if (t.codigo == codigo) return t;
    }
    return null;
  }
}

class Notificacion {
  const Notificacion({
    required this.id,
    required this.tipo,
    required this.titulo,
    required this.mensaje,
    this.operacionId,
    this.publicacionId,
    required this.leida,
    required this.creadaEn,
  });
  final int id;
  final TipoNotificacion tipo;
  final String titulo;
  final String mensaje;
  final int? operacionId;
  final int? publicacionId;
  final bool leida;
  final DateTime creadaEn;
}

class DeteccionMaterial {
  const DeteccionMaterial({
    this.materialId,
    required this.material,
    required this.categoria,
    this.unidad,
    required this.categoriaSugerida,
    required this.confianza,
    required this.queSeVe,
    required this.titulo,
    required this.descripcion,
    this.estadoFisico,
  });

  /// null si ningún material del catálogo coincide.
  final int? materialId;
  final String material;
  final String categoria;
  final Unidad? unidad;
  final String categoriaSugerida;
  final String confianza;
  final String queSeVe;
  final String titulo;
  final String descripcion;
  final EstadoFisico? estadoFisico;
}
