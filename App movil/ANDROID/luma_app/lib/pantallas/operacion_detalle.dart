// Detalle de operación: separa el compromiso comercial (acordado) de la entrega real
// (entregado, aceptado, aprovechado) y muestra solo la comisión propia (RNF-013).
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/dominio.dart';
import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'confirmar_entrega.dart';
import 'navegacion.dart';

class OperacionDetallePantalla extends StatefulWidget {
  const OperacionDetallePantalla({super.key, required this.operacionId});
  final int operacionId;

  @override
  State<OperacionDetallePantalla> createState() => _OperacionDetallePantallaState();
}

class _OperacionDetallePantallaState extends State<OperacionDetallePantalla> {
  bool _trabajando = false;

  Future<void> _ejecutar(Future<void> Function() accion) async {
    setState(() => _trabajando = true);
    await ejecutarConError(context, accion);
    if (mounted) setState(() => _trabajando = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final op = store.operacion(widget.operacionId);
    final usuario = store.usuario;
    if (op == null || usuario == null) {
      return Scaffold(appBar: AppBar(), body: const VistaVacia(titulo: 'Operación no encontrada', icono: Icons.find_in_page_outlined));
    }
    final miParte = op.parteDe(usuario.id);
    final comision = op.comisionVisible(usuario.id);
    final valor = op.valorComercial;

    return Scaffold(
      appBar: AppBar(title: Text(op.folio)),
      body: AbsorbPointer(
        absorbing: _trabajando,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            SeccionLista(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(op.folio,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, fontFamily: 'monospace', color: Eco.tinta)),
                  ),
                  StatusBadge.de(op.estado),
                ]),
                const SizedBox(height: 6),
                Text(op.publicacionTitulo, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Eco.tinta)),
                const SizedBox(height: 4),
                Text('${op.modalidad.etiqueta} · ${fechaCorta(op.creadaEn)}', style: const TextStyle(fontSize: 15, color: Eco.tintaSuave)),
              ]),
              FilaDato('Generador', valor: op.generadorNombre),
              FilaDato('Comprador', valor: op.compradorNombre),
            ]),
            SeccionLista(
              titulo: 'Cantidades',
              pie: 'Aceptar la solicitud es un compromiso; lo que cuenta como recuperado es lo entregado y aceptado.',
              children: [
                FilaCantidad('Acordada', cantidad: op.cantidadAcordada, unidad: op.unidad),
                FilaCantidad('Entregada', cantidad: op.cantidadEntregada, unidad: op.unidad),
                FilaCantidad('Aceptada', cantidad: op.cantidadAceptada, unidad: op.unidad, destacada: true),
                FilaCantidad('Aprovechada', cantidad: op.cantidadEn(EtapaPeso.aprovechada), unidad: op.unidad),
              ],
            ),
            if (op.modalidad == Modalidad.venta)
              SeccionLista(
                titulo: 'Comisión EcoCircular',
                pie: op.modalidadCobro.explicacion,
                children: [
                  FilaDato('Precio acordado', valor: '${mxn(op.precioUnitario)} / ${op.unidad.simbolo}'),
                  if (valor != null)
                    FilaDato('Valor comercial (aceptada × precio)', valor: mxn(valor))
                  else
                    FilaDato('Valor estimado (acordada × precio)', valor: mxn(op.valorEstimado)),
                  if (miParte != null) FilaDato('Tu tarifa (congelada)', valor: porcentaje(op.porcentajeDe(miParte))),
                  if (comision != null)
                    FilaDato('Tu comisión',
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(mxn(comision.monto),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Eco.tinta)),
                          const SizedBox(width: 8),
                          StatusBadge.de(comision.estado),
                        ]))
                  else
                    const FilaDato('Tu comisión', valor: 'Se calcula al confirmar la entrega'),
                ],
              )
            else
              SeccionLista(children: [Etiqueta('${op.modalidad.etiqueta}: no genera comisión.', icono: Icons.card_giftcard)]),
            SeccionLista(titulo: 'Historial', children: [
              if (op.historial.isEmpty) const Text('Sin movimientos.', style: TextStyle(color: Eco.tintaSuave)),
              for (final c in op.historial)
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    StatusBadge.de(c.nuevo),
                    const Spacer(),
                    Text(fechaHora(c.fecha), style: const TextStyle(fontSize: 12, color: Eco.tintaSuave)),
                  ]),
                  if (c.nota.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(c.nota, style: const TextStyle(fontSize: 13, color: Eco.tinta)),
                  ],
                ]),
            ]),
            ..._acciones(store, op, soyComprador: op.compradorId == usuario.id),
          ],
        ),
      ),
    );
  }

  List<Widget> _acciones(AppStore store, Operacion op, {required bool soyComprador}) {
    final avances = ReglasOperacion.avancesManuales(op);
    final puedeAprovechar =
        op.cantidadAceptada != null && op.cantidadEn(EtapaPeso.aprovechada) == null && op.estado != EstadoOperacion.cancelada;
    if (!(op.puedeRegistrarEntrega || puedeAprovechar || avances.isNotEmpty || op.puedeCancelar)) return [];

    Widget boton(String texto, IconData icono, VoidCallback accion, {Color color = Eco.verde, bool negrita = false}) => InkWell(
          onTap: accion,
          child: Etiqueta(texto, icono: icono, color: color, tamano: 16, peso: negrita ? FontWeight.w700 : FontWeight.w500),
        );

    return [
      SeccionLista(titulo: 'Acciones', children: [
        if (op.puedeRegistrarEntrega)
          soyComprador
              ? boton('Confirmar entrega con peso real', Icons.scale_outlined,
                  () => abrirHoja(context, ConfirmarEntregaHoja(operacion: op)), negrita: true)
              : const Etiqueta('El comprador confirmará lo recibido.', icono: Icons.hourglass_empty_rounded),
        if (puedeAprovechar)
          boton('Registrar cantidad aprovechada', Icons.eco_outlined, () => abrirHoja(context, AprovechamientoHoja(operacion: op))),
        for (final e in avances)
          boton('Marcar como «${e.etiqueta}»', Icons.arrow_circle_right_outlined, () => _ejecutar(() => store.avanzar(op.id, e))),
        if (op.puedeCancelar)
          boton('Cancelar operación', Icons.cancel_outlined, () async {
            final si = await confirmar(context, '¿Cancelar ${op.folio}?',
                mensaje: 'Se libera la cantidad reservada y no se cobran comisiones.', accion: 'Cancelar operación');
            if (si) await _ejecutar(() => store.cancelarOperacion(op.id, 'Cancelada desde la app'));
          }, color: Eco.alerta),
      ]),
    ];
  }
}
