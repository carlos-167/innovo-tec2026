// Reglas de negocio: espejo de Core/Domain en iOS.
import 'formato.dart';
import 'modelos.dart';

class Tarifas {
  static const double generador = 5;
  static const double comprador = 5;
}

class Comisiones {
  /// V = Q × P
  static double valorComercial(double cantidad, double precio) => redondear(cantidad * precio);

  static double comision(double valor, double porcentaje) => redondear(valor * porcentaje / 100);

  /// Las dos comisiones de una operación, sobre la cantidad ACEPTADA (RN-005 a RN-008).
  static List<Comision> calcular(Operacion op) {
    final aceptada = op.cantidadAceptada;
    if (!op.modalidad.generaComision || op.estado == EstadoOperacion.cancelada || aceptada == null) return [];
    final base = valorComercial(aceptada, op.precioUnitario);
    return [
      for (final (parte, pct) in [
        (ParteComision.generador, op.porcentajeGenerador),
        (ParteComision.comprador, op.porcentajeComprador),
      ])
        Comision(
          parte: parte,
          porcentaje: pct,
          base: base,
          monto: comision(base, pct),
          estado: op.comisiones.where((c) => c.parte == parte).firstOrNull?.estado ?? EstadoComision.calculada,
        ),
    ];
  }
}

extension OperacionValores on Operacion {
  /// V con la cantidad aceptada; null mientras no haya aceptación o si no es venta.
  double? get valorComercial {
    final a = cantidadAceptada;
    if (modalidad != Modalidad.venta || a == null) return null;
    return Comisiones.valorComercial(a, precioUnitario);
  }

  double get valorEstimado => Comisiones.valorComercial(cantidadAcordada, precioUnitario);
}

class CantidadEtapa {
  const CantidadEtapa(this.etapa, this.kg);
  final EtapaPeso etapa;
  final double kg;
}

class ResumenComercial {
  int operacionesTotal = 0;
  int operacionesActivas = 0;
  int operacionesCompletadas = 0;
  int operacionesCanceladas = 0;
  double valorIntermediado = 0;
  double comisionesVigentes = 0;

  double get ticketPromedio => operacionesCompletadas > 0 ? redondear(valorIntermediado / operacionesCompletadas) : 0;
  double get tasaCancelacion => operacionesTotal > 0 ? redondear(operacionesCanceladas / operacionesTotal * 100, 1) : 0;
}

class Estadisticas {
  /// Las seis cantidades (en kg). Piezas, litros y m³ no se suman.
  static List<CantidadEtapa> cantidadesPorEtapa({
    List<Publicacion> publicaciones = const [],
    List<Solicitud> solicitudes = const [],
    List<Operacion> operaciones = const [],
  }) {
    final vigentes = operaciones.where((o) => o.estado != EstadoOperacion.cancelada);
    double suma(Iterable<(double, Unidad)> valores) =>
        valores.fold<double>(0, (t, v) => v.$2.factorKg == null ? t : t + v.$1 * v.$2.factorKg!);

    return [
      CantidadEtapa(EtapaPeso.publicada,
          suma(publicaciones.where((p) => p.estado != EstadoPublicacion.rechazada).map((p) => (p.cantidadTotal, p.unidad)))),
      CantidadEtapa(EtapaPeso.solicitada,
          suma(solicitudes.where((s) => s.estado != EstadoSolicitud.cancelada).map((s) => (s.cantidadSolicitada, s.unidad)))),
      CantidadEtapa(EtapaPeso.acordada, suma(vigentes.map((o) => (o.cantidadAcordada, o.unidad)))),
      CantidadEtapa(EtapaPeso.entregada, suma(vigentes.map((o) => (o.cantidadEntregada ?? 0, o.unidad)))),
      CantidadEtapa(EtapaPeso.aceptada, suma(vigentes.map((o) => (o.cantidadAceptada ?? 0, o.unidad)))),
      CantidadEtapa(
          EtapaPeso.aprovechada,
          suma(operaciones
              .expand((o) => o.pesos)
              .where((p) => p.etapa == EtapaPeso.aprovechada)
              .map((p) => (p.cantidad, p.unidad)))),
    ];
  }

  /// Si se pasa [usuarioId], las comisiones son solo las propias.
  static ResumenComercial resumen(List<Operacion> operaciones, {int? usuarioId}) {
    final r = ResumenComercial()
      ..operacionesTotal = operaciones.length
      ..operacionesActivas = operaciones.where((o) => o.estado.esActiva).length
      ..operacionesCompletadas = operaciones.where((o) => o.estado.esCompletada).length
      ..operacionesCanceladas = operaciones.where((o) => o.estado == EstadoOperacion.cancelada).length;
    for (final o in operaciones.where((o) => o.estado.esCompletada)) {
      final c = o.comisiones
          .where((c) => c.parte == ParteComision.generador && c.estado != EstadoComision.cancelada)
          .firstOrNull;
      if (c != null) r.valorIntermediado += c.base;
    }
    for (final o in operaciones) {
      for (final c in o.comisiones.where((c) => c.estado != EstadoComision.cancelada)) {
        if (usuarioId == null || c.parte == o.parteDe(usuarioId)) r.comisionesVigentes += c.monto;
      }
    }
    return r;
  }
}

class ReglasOperacion {
  /// Pasos que la persona puede dar desde la app (el servidor dice cuáles aplican).
  static List<EstadoOperacion> avancesManuales(Operacion op) {
    final acciones = op.accionesServidor;
    if (acciones != null) {
      return [
        if (acciones.contains('programar')) EstadoOperacion.programada,
        if (acciones.contains('en_transito')) EstadoOperacion.enTransito,
      ];
    }
    return op.estado.siguientes.where((e) => e != EstadoOperacion.entregada && e != EstadoOperacion.cancelada).toList();
  }
}

/// Error de negocio con un mensaje para mostrar tal cual.
class ErrorDominio implements Exception {
  const ErrorDominio(this.mensaje);
  final String mensaje;
  @override
  String toString() => mensaje;

  static const sesionRequerida = ErrorDominio('Inicia sesión para continuar.');
}
