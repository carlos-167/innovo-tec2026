// Caducidad y conservación van primero, para que no se confunda con una oferta
// ordinaria. Un alimento vencido no se puede pedir.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'explorar.dart';

class AlimentoDetallePantalla extends StatefulWidget {
  const AlimentoDetallePantalla({super.key, required this.alimentoId});
  final int alimentoId;

  @override
  State<AlimentoDetallePantalla> createState() => _AlimentoDetallePantallaState();
}

class _AlimentoDetallePantallaState extends State<AlimentoDetallePantalla> {
  bool _reservando = false;

  Future<void> _reservar(int id) async {
    setState(() => _reservando = true);
    final store = context.read<AppStore>();
    await ejecutarConError(context, () => store.reservarAlimento(id));
    if (mounted) setState(() => _reservando = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final a = store.alimento(widget.alimentoId);
    if (a == null) {
      return Scaffold(appBar: AppBar(), body: const VistaVacia(titulo: 'Alimento no encontrado', icono: Icons.restaurant));
    }
    final estado = a.estadoEfectivo();
    final esPropio = a.publicadoPorId == store.usuario?.id;
    final reservadoPorMi = a.reservadoPorId != null && a.reservadoPorId == store.usuario?.id;
    final cad = a.fechaCaducidad, pref = a.fechaConsumoPreferente;

    return Scaffold(
      appBar: AppBar(title: const Text('Alimento')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SeccionLista(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              StatusBadge.de(estado),
              const SizedBox(height: 8),
              Text(a.nombre, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Eco.tinta)),
              const SizedBox(height: 4),
              Text('${a.categoria} · ${a.establecimiento}', style: const TextStyle(fontSize: 16, color: Eco.tintaSuave)),
            ]),
          ]),
          if (estado == EstadoAlimento.vencido)
            const SeccionLista(children: [
              Etiqueta('Este alimento superó su fecha de caducidad y no puede entregarse como apto para consumo.',
                  icono: Icons.report_rounded, color: Eco.alerta),
            ]),
          SeccionLista(titulo: 'Seguridad alimentaria', children: [
            FilaDato('Caducidad',
                valor: cad == null ? 'No aplica' : fechaLarga(cad), colorValor: a.estaCaducado() ? Eco.alerta : Eco.tinta),
            FilaDato('Consumo preferente', valor: pref == null ? 'No aplica' : fechaLarga(pref)),
            FilaDato('Conservación',
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(iconoConservacion(a.conservacion), size: 18, color: Eco.tintaSuave),
                  const SizedBox(width: 6),
                  Text(a.conservacion?.etiqueta ?? 'Sin indicar', style: const TextStyle(fontSize: 16, color: Eco.tintaSuave)),
                ])),
            if (a.instrucciones.isNotEmpty) Text(a.instrucciones, style: const TextStyle(fontSize: 13, color: Eco.tinta)),
          ]),
          SeccionLista(titulo: 'Entrega', children: [
            FilaCantidad('Cantidad', cantidad: a.cantidad, unidad: a.unidad, destacada: true),
            FilaDato('Modalidad', valor: a.modalidad.etiqueta),
            if (a.modalidad == ModalidadAlimento.ventaDescuento)
              FilaDato('Precio', valor: '${mxn(a.precioUnitario)} / ${a.unidad.simbolo}'),
          ]),
          if (reservadoPorMi)
            const SeccionLista(children: [
              Etiqueta('Lo reservaste. Pasa por él en el horario indicado.', icono: Icons.check_circle_rounded, color: Eco.verde),
            ]),
        ],
      ),
      bottomNavigationBar: !esPropio && estado == EstadoAlimento.disponible
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(color: Eco.superficie, border: Border(top: BorderSide(color: Eco.borde))),
                child: BotonPrincipal(texto: 'Reservar', color: Eco.verde, cargando: _reservando, alPulsar: () => _reservar(a.id)),
              ),
            )
          : null,
    );
  }
}
