// Cada notificación lleva directo a la operación o publicación relacionada.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'navegacion.dart';

IconData iconoNotificacion(TipoNotificacion t) => switch (t) {
      TipoNotificacion.nuevaSolicitud => Icons.move_to_inbox_outlined,
      TipoNotificacion.contraoferta => Icons.swap_horiz_rounded,
      TipoNotificacion.ofertaResuelta => Icons.verified_outlined,
      TipoNotificacion.comisionPendiente => Icons.percent_rounded,
      TipoNotificacion.pagoRecibido => Icons.payments_outlined,
      TipoNotificacion.recoleccion => Icons.local_shipping_outlined,
      TipoNotificacion.entregaConfirmada => Icons.inventory_2_outlined,
      TipoNotificacion.facturaEmitida => Icons.description_outlined,
      TipoNotificacion.publicacionRevisada => Icons.visibility_outlined,
      TipoNotificacion.alimentoDisponible => Icons.restaurant,
    };

class NotificacionesPantalla extends StatelessWidget {
  const NotificacionesPantalla({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notificaciones'),
        actions: [
          if (store.notificacionesSinLeer > 0)
            TextButton(
              onPressed: store.marcarNotificacionesLeidas,
              style: TextButton.styleFrom(foregroundColor: Eco.verde),
              child: const Text('Marcar leídas'),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: Eco.verde,
        onRefresh: store.refrescar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (store.notificaciones.isEmpty)
              const VistaVacia(titulo: 'Sin notificaciones', icono: Icons.notifications_off_outlined)
            else
              SeccionLista(children: [
                for (final n in store.notificaciones) _Fila(notificacion: n),
              ]),
          ],
        ),
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({required this.notificacion});
  final Notificacion notificacion;

  VoidCallback? _destino(BuildContext context) {
    final op = notificacion.operacionId, pub = notificacion.publicacionId;
    if (op != null) return () => abrirOperacion(context, op);
    if (pub != null) return () => abrirPublicacion(context, pub);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final n = notificacion;
    final destino = _destino(context);
    return InkWell(
      onTap: destino,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 28, child: Icon(iconoNotificacion(n.tipo), color: Eco.verde)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(n.titulo, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Eco.tinta))),
              if (!n.leida) ...[
                const SizedBox(width: 6),
                Container(width: 8, height: 8, decoration: const BoxDecoration(color: Eco.verde, shape: BoxShape.circle)),
              ],
            ]),
            const SizedBox(height: 2),
            Text(n.mensaje, style: const TextStyle(fontSize: 15, color: Eco.tintaSuave)),
            const SizedBox(height: 2),
            Text(fechaRelativa(n.creadaEn), style: TextStyle(fontSize: 12, color: Eco.tintaSuave.withValues(alpha: 0.7))),
          ]),
        ),
        if (destino != null) const Icon(Icons.chevron_right_rounded, color: Eco.tintaSuave),
      ]),
    );
  }
}
