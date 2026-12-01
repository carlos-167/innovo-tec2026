// Publicar: punto de entrada para publicar material o alimento y ver lo publicado.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formato.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'explorar.dart';
import 'navegacion.dart';
import 'publicar_alimento.dart';
import 'publicar_material.dart';

class PublicarPantalla extends StatelessWidget {
  const PublicarPantalla({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final usuario = store.usuario;
    final puedeAlimentos = usuario?.puedePublicarAlimentos == true;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Eco.verde,
        onRefresh: store.refrescar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const EncabezadoEco(titulo: 'Publicar'),
            const SizedBox(height: 18),
            if (usuario?.puedePublicar != true)
              const VistaVacia(
                titulo: 'Tu cuenta no publica recursos',
                icono: Icons.key_outlined,
                descripcion: 'Con el rol de comprador puedes explorar y solicitar materiales.',
              )
            else ...[
              _OpcionPublicar(
                icono: Icons.inventory_2_outlined,
                titulo: 'Publicar material',
                detalle: 'Residuos o productos aprovechables',
                alPulsar: () => abrirHoja(context, const PublicarMaterialHoja()),
              ),
              const SizedBox(height: 12),
              _OpcionPublicar(
                icono: Icons.restaurant,
                titulo: 'Publicar alimento',
                detalle: puedeAlimentos ? 'Excedentes para donar o vender con descuento' : 'Requiere un establecimiento verificado',
                color: Eco.naranja,
                fondo: Eco.naranjaSuave,
                alPulsar: puedeAlimentos ? () => abrirHoja(context, const PublicarAlimentoHoja()) : null,
              ),
              const SizedBox(height: 26),
              const TituloSeccion('Mis publicaciones'),
              const SizedBox(height: 12),
              if (store.misPublicaciones.isEmpty)
                const Text('Todavía no publicas nada.', style: TextStyle(fontSize: 15, color: Eco.tintaSuave)),
              for (final p in store.misPublicaciones) ...[
                TarjetaEco(
                  onTap: () => abrirPublicacion(context, p.id),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Text(p.titulo,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Eco.tinta)),
                      ),
                      const SizedBox(width: 8),
                      StatusBadge.de(p.estado),
                    ]),
                    const SizedBox(height: 10),
                    Text('${conUnidad(p.cantidadDisponible, p.unidad)} disponibles de ${conUnidad(p.cantidadTotal, p.unidad)}',
                        style: const TextStyle(fontSize: 15, color: Eco.tintaSuave)),
                    if (store.solicitudesAbiertas(p.id).isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Etiqueta('${store.solicitudesAbiertas(p.id).length} solicitud(es) por responder',
                          icono: Icons.move_to_inbox_outlined, color: Eco.naranja, tamano: 13, peso: FontWeight.w600),
                    ],
                  ]),
                ),
                const SizedBox(height: 14),
              ],
              if (store.misAlimentos.isNotEmpty) ...[
                const SizedBox(height: 12),
                const TituloSeccion('Mis alimentos'),
                const SizedBox(height: 12),
                for (final a in store.misAlimentos) ...[
                  TarjetaEco(onTap: () => abrirAlimento(context, a.id), child: AlimentoFila(alimento: a)),
                  const SizedBox(height: 14),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _OpcionPublicar extends StatelessWidget {
  const _OpcionPublicar({
    required this.icono,
    required this.titulo,
    required this.detalle,
    required this.alPulsar,
    this.color = Eco.verde,
    this.fondo = Eco.menta,
  });
  final IconData icono;
  final String titulo;
  final String detalle;
  final VoidCallback? alPulsar;
  final Color color;
  final Color fondo;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: alPulsar == null ? 0.55 : 1,
        child: TarjetaEco(
          onTap: alPulsar,
          child: Row(children: [
            IconoCuadro(icono, color: color, fondo: fondo, tamano: 52),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Eco.tinta)),
                const SizedBox(height: 4),
                Text(detalle, style: const TextStyle(fontSize: 13, color: Eco.tintaSuave)),
              ]),
            ),
            Icon(Icons.add_circle_rounded, color: color, size: 28),
          ]),
        ),
      );
}
