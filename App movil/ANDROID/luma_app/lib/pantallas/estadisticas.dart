// Seis cantidades separadas (publicado ≠ … ≠ aprovechado) y resumen comercial.
// Las cifras se calculan, nunca se capturan a mano.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/dominio.dart';
import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'formulario.dart';

enum _Alcance { mio, plataforma }

class EstadisticasPantalla extends StatefulWidget {
  const EstadisticasPantalla({super.key});

  @override
  State<EstadisticasPantalla> createState() => _EstadisticasPantallaState();
}

class _EstadisticasPantallaState extends State<EstadisticasPantalla> {
  _Alcance _alcance = _Alcance.mio;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final id = store.usuario?.id;
    final mio = _alcance == _Alcance.mio;

    final etapas = mio
        ? (id == null
            ? <CantidadEtapa>[]
            : Estadisticas.cantidadesPorEtapa(
                publicaciones: store.publicaciones.where((p) => p.usuarioId == id).toList(),
                solicitudes: store.solicitudes.where((s) => s.solicitanteId == id || s.generadorId == id).toList(),
                operaciones: store.misOperaciones,
              ))
        : Estadisticas.cantidadesPorEtapa(
            publicaciones: store.publicaciones, solicitudes: store.solicitudes, operaciones: store.operaciones);
    final resumen =
        mio ? Estadisticas.resumen(store.misOperaciones, usuarioId: id) : Estadisticas.resumen(store.operaciones);

    double kg(EtapaPeso e) => etapas.where((x) => x.etapa == e).firstOrNull?.kg ?? 0;
    final maximo = etapas.fold<double>(0, (m, e) => e.kg > m ? e.kg : m);

    return Scaffold(
      appBar: AppBar(title: const Text('Estadísticas')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SegmentosFormulario<_Alcance>(
            opciones: const [(_Alcance.mio, 'Mis cifras'), (_Alcance.plataforma, 'Plataforma')],
            valor: _alcance,
            alCambiar: (a) => setState(() => _alcance = a),
          ),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(
                child: MetricaCard(
                    titulo: 'kg publicados', valor: numero(kg(EtapaPeso.publicada)), icono: Icons.inventory_outlined, tono: Tono.neutro)),
            const SizedBox(width: 12),
            Expanded(
                child: MetricaCard(titulo: 'kg aprovechados', valor: numero(kg(EtapaPeso.aprovechada)), icono: Icons.eco)),
          ]),
          const SizedBox(height: 22),
          SeccionLista(
            titulo: 'Del publicado al aprovechado',
            pie: 'Cada barra sale de su propio registro: publicar 1,000 kg no es recuperar 1,000 kg. '
                'Solo se suman unidades de masa (kg y t).',
            separar: false,
            children: [
              for (final e in etapas)
                _Barra(
                  etiqueta: e.etapa.etiqueta,
                  valor: e.kg,
                  fraccion: maximo > 0 ? e.kg / maximo : 0,
                  destacada: e.etapa == EtapaPeso.aprovechada,
                ),
            ],
          ),
          SeccionLista(titulo: 'Resumen comercial', children: [
            FilaDato('Operaciones', valor: '${resumen.operacionesTotal}'),
            FilaDato('Activas', valor: '${resumen.operacionesActivas}'),
            FilaDato('Completadas', valor: '${resumen.operacionesCompletadas}'),
            FilaDato('Tasa de cancelación', valor: porcentaje(resumen.tasaCancelacion)),
            FilaDato('Valor intermediado (completadas)', valor: mxn(resumen.valorIntermediado)),
            FilaDato(mio ? 'Mis comisiones' : 'Comisiones vigentes', valor: mxn(resumen.comisionesVigentes)),
          ]),
        ],
      ),
    );
  }
}

/// Barra horizontal con su etiqueta y el valor al final (como el Chart de iOS).
class _Barra extends StatelessWidget {
  const _Barra({required this.etiqueta, required this.valor, required this.fraccion, required this.destacada});
  final String etiqueta;
  final double valor;
  final double fraccion;
  final bool destacada;

  @override
  Widget build(BuildContext context) => Row(children: [
        SizedBox(width: 96, child: Text(etiqueta, style: const TextStyle(fontSize: 13, color: Eco.tinta))),
        Expanded(
          child: LayoutBuilder(
            builder: (_, c) => Row(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                height: 22,
                width: (c.maxWidth - 64) * fraccion.clamp(0, 1),
                decoration: BoxDecoration(
                  color: destacada ? Eco.verde : Eco.verde.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(width: 6),
              Text(numero(valor), style: const TextStyle(fontSize: 11, color: Eco.tintaSuave)),
            ]),
          ),
        ),
      ]);
}
