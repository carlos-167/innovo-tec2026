// Mis operaciones: Activas · Solicitudes · Finalizadas, cada tarjeta con su estado y la próxima acción.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'navegacion.dart';
import 'publicacion_detalle.dart';
import 'solicitar.dart';

enum _Filtro { activas, solicitudes, finalizadas }

class OperacionesPantalla extends StatefulWidget {
  const OperacionesPantalla({super.key});

  @override
  State<OperacionesPantalla> createState() => _OperacionesPantallaState();
}

class _OperacionesPantallaState extends State<OperacionesPantalla> {
  _Filtro _filtro = _Filtro.activas;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final porResponder = store.solicitudesPorResponder;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Eco.verde,
        onRefresh: store.refrescar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const EncabezadoEco(titulo: 'Mis operaciones'),
            const SizedBox(height: 16),
            SelectorSegmentado<_Filtro>(
              opciones: _Filtro.values,
              seleccion: _filtro,
              alCambiar: (f) => setState(() => _filtro = f),
              titulo: (f) => switch (f) {
                _Filtro.activas => 'Activas',
                _Filtro.solicitudes => porResponder.isEmpty ? 'Solicitudes' : 'Solicitudes (${porResponder.length})',
                _Filtro.finalizadas => 'Finalizadas',
              },
            ),
            const SizedBox(height: 16),
            ...(_filtro == _Filtro.solicitudes ? _listaSolicitudes(store) : _listaOperaciones(store)),
          ],
        ),
      ),
    );
  }

  List<Widget> _listaOperaciones(AppStore store) {
    final activas = _filtro == _Filtro.activas;
    final ops = store.misOperaciones.where((o) => activas ? o.estado.esActiva : !o.estado.esActiva).toList();
    return [
      Text(ops.length == 1 ? '1 operación' : '${ops.length} operaciones',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Eco.tinta)),
      const SizedBox(height: 16),
      for (final o in ops) ...[
        TarjetaOperacion(operacion: o, alPulsar: () => abrirOperacion(context, o.id)),
        const SizedBox(height: 16),
      ],
      if (ops.isEmpty)
        VistaVacia(titulo: activas ? 'Sin operaciones activas' : 'Sin operaciones cerradas', icono: Icons.swap_horiz_rounded)
      else if (activas && store.entregasPorConfirmar.isEmpty)
        const Center(
          child: Padding(
            padding: EdgeInsets.only(top: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.check_rounded, size: 16, color: Eco.tintaSuave),
              SizedBox(width: 6),
              Text('No tienes acciones vencidas. Todo está al día.', style: TextStyle(fontSize: 13, color: Eco.tintaSuave)),
            ]),
          ),
        ),
    ];
  }

  List<Widget> _listaSolicitudes(AppStore store) {
    final porResponder = store.solicitudesPorResponder;
    final enviadas = store.solicitudesEnviadas.where((s) => s.estado != EstadoSolicitud.aceptada).toList();
    return [
      if (porResponder.isNotEmpty) ...[
        const TituloSeccion('Por responder'),
        const SizedBox(height: 12),
        for (final s in porResponder) ...[
          TarjetaEco(
            child: SolicitudRecibidaFila(
              solicitud: s,
              alAceptar: () => abrirHoja(context, AceptarSolicitudHoja(solicitud: s)),
              alRechazar: () => ejecutarConError(context, () => store.rechazarSolicitud(s.id)),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
      if (enviadas.isNotEmpty) ...[
        const TituloSeccion('Mis solicitudes'),
        const SizedBox(height: 12),
        for (final s in enviadas) ...[
          TarjetaEco(
            onTap: () => abrirPublicacion(context, s.publicacionId),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text('SOLICITUD #${s.id}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: Eco.tintaSuave)),
                ),
                StatusBadge.de(s.estado),
              ]),
              const SizedBox(height: 10),
              Text(s.publicacionTitulo, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Eco.tinta)),
              const SizedBox(height: 10),
              Text(conUnidad(s.cantidadSolicitada, s.unidad),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Eco.tinta)),
            ]),
          ),
          const SizedBox(height: 16),
        ],
      ],
      if (porResponder.isEmpty && enviadas.isEmpty)
        const VistaVacia(titulo: 'Sin solicitudes pendientes', icono: Icons.inbox_outlined),
    ];
  }
}

/// Tarjeta: folio, estado, material, contraparte, cantidad y próxima acción.
class TarjetaOperacion extends StatelessWidget {
  const TarjetaOperacion({super.key, required this.operacion, required this.alPulsar});
  final Operacion operacion;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final o = operacion;
    final yo = context.watch<AppStore>().usuario?.id;
    final contraparte = o.generadorId == yo ? o.compradorNombre : o.generadorNombre;

    String proximaAccion() {
      if (yo == null || !o.estado.esActiva) return 'Ver resumen';
      if (o.puedeRegistrarEntrega) return o.compradorId == yo ? 'Confirmar entrega' : 'Ver detalle';
      if (o.estado == EstadoOperacion.entregada && o.cantidadEn(EtapaPeso.aprovechada) == null) return 'Registrar aprovechado';
      if (o.estado == EstadoOperacion.pendientePago) return 'Pago pendiente';
      return 'Ver detalle';
    }

    return TarjetaEco(
      onTap: alPulsar,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('FOLIO ${o.folio}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: Eco.tintaSuave)),
          ),
          StatusBadge.de(o.estado),
        ]),
        const SizedBox(height: 10),
        Text(o.publicacionTitulo,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Eco.tinta)),
        const SizedBox(height: 6),
        Text(contraparte, style: const TextStyle(fontSize: 15, color: Eco.tintaSuave)),
        const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider()),
        Row(children: [
          Text(conUnidad(o.cantidadAceptada ?? o.cantidadAcordada, o.unidad),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Eco.tinta)),
          const Spacer(),
          Text(proximaAccion(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Eco.verde)),
          const Icon(Icons.chevron_right_rounded, color: Eco.verde),
        ]),
      ]),
    );
  }
}
