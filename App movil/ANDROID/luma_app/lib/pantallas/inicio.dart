// Inicio: saludo, actividad circular, acciones rápidas, publicaciones cercanas e impacto.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/dominio.dart';
import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'explorar.dart';
import 'navegacion.dart';
import 'raiz.dart';

class InicioPantalla extends StatelessWidget {
  const InicioPantalla({super.key, required this.irA});
  final ValueChanged<Pestana> irA;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final usuario = store.usuario;
    final activas = store.misOperaciones.where((o) => o.estado.esActiva).length;
    final pendientes = store.solicitudesPorResponder.length + store.entregasPorConfirmar.length;
    final kg = Estadisticas.cantidadesPorEtapa(operaciones: store.misOperaciones)
        .firstWhere((e) => e.etapa == EtapaPeso.aprovechada)
        .kg;
    final cercanas = store.publicacionesVisibles.where((p) => p.usuarioId != usuario?.id).take(3).toList();
    final nombre = (usuario?.nombre ?? '').split(' ').first;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Eco.verde,
        onRefresh: store.refrescar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            EncabezadoEco(titulo: 'Hola, $nombre', supertitulo: fechaSaludo(DateTime.now())),
            const SizedBox(height: 22),
            _estadoConexion(store),
            const SizedBox(height: 22),
            _tarjetaActividad(context, activas, pendientes, kg),
            const SizedBox(height: 22),
            const Text('¿Qué necesitas hacer?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Eco.tinta)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _AccionRapida(titulo: 'Publicar\nmaterial', icono: Icons.add, alPulsar: () => irA(Pestana.publicar))),
              const SizedBox(width: 12),
              Expanded(
                  child: _AccionRapida(titulo: 'Encontrar\nmateriales', icono: Icons.search, alPulsar: () => irA(Pestana.explorar))),
              const SizedBox(width: 12),
              Expanded(
                child: _AccionRapida(
                  titulo: 'Rescate de\nalimentos',
                  icono: Icons.restaurant,
                  color: Eco.naranja,
                  fondo: Eco.naranjaSuave,
                  alPulsar: () => irA(Pestana.explorar),
                ),
              ),
            ]),
            if (cercanas.isNotEmpty) ...[
              const SizedBox(height: 22),
              Row(children: [
                const Expanded(
                  child: Text('Cerca de ti', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Eco.tinta)),
                ),
                TextButton(
                  onPressed: () => irA(Pestana.explorar),
                  style: TextButton.styleFrom(foregroundColor: Eco.verde),
                  child: const Text('Ver todo', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ]),
              const SizedBox(height: 6),
              for (final p in cercanas) ...[
                TarjetaPublicacion(publicacion: p, alPulsar: () => abrirPublicacion(context, p.id)),
                const SizedBox(height: 14),
              ],
            ],
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: Eco.menta.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(20)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.eco_outlined, color: Eco.profundo),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Tu impacto', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Eco.profundo)),
                    const SizedBox(height: 4),
                    Text('Has evitado que ${numero(kg)} kg de recursos lleguen a disposición final.',
                        style: const TextStyle(fontSize: 13, color: Eco.tintaSuave)),
                  ]),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _estadoConexion(AppStore store) {
    final ok = store.errorDeCarga == null;
    final color = ok ? Eco.profundo : Eco.naranja;
    return Material(
      color: ok ? Eco.menta : Eco.naranjaSuave,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: store.refrescar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Icon(ok ? Icons.wifi : Icons.wifi_off_rounded, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                store.cargando
                    ? 'Actualizando…'
                    : ok
                        ? 'Conectada · Todo está actualizado'
                        : 'Sin conexión · Toca para reintentar',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: color),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: color),
          ]),
        ),
      ),
    );
  }

  Widget _tarjetaActividad(BuildContext context, int activas, int pendientes, double kg) => GestureDetector(
        onTap: () => abrirEstadisticas(context),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Eco.profundo,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [BoxShadow(color: Eco.profundo.withValues(alpha: 0.25), blurRadius: 14, offset: const Offset(0, 8))],
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('TU ACTIVIDAD CIRCULAR',
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.8, color: Colors.white.withValues(alpha: 0.7))),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('$activas operaciones activas',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: Colors.white)),
                ),
                const SizedBox(height: 8),
                Text(pendientes == 1 ? '1 acción espera tu respuesta' : '$pendientes acciones esperan tu respuesta',
                    style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.8))),
              ]),
            ),
            const SizedBox(width: 12),
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.15), width: 8),
              ),
              child: Container(
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: 0.6))),
                padding: const EdgeInsets.all(8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(kg.toStringAsFixed(0),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white)),
                    const Text('kg', style: TextStyle(fontSize: 11, color: Colors.white)),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      );
}

/// Tarjeta de acción rápida (Publicar, Encontrar, Rescate).
class _AccionRapida extends StatelessWidget {
  const _AccionRapida({required this.titulo, required this.icono, required this.alPulsar, this.color = Eco.verde, this.fondo = Eco.menta});
  final String titulo;
  final IconData icono;
  final VoidCallback alPulsar;
  final Color color;
  final Color fondo;

  @override
  Widget build(BuildContext context) => TarjetaEco(
        padding: 14,
        radio: 20,
        onTap: alPulsar,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconoCuadro(icono, color: color, fondo: fondo),
          const SizedBox(height: 14),
          Text(titulo, maxLines: 2, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Eco.tinta)),
        ]),
      );
}
