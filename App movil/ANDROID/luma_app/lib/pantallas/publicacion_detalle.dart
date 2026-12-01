// Ficha de una publicación. Si es ajena: solicitar. Si es propia: responder solicitudes y pausar/reanudar.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'navegacion.dart';
import 'solicitar.dart';

class PublicacionDetallePantalla extends StatefulWidget {
  const PublicacionDetallePantalla({super.key, required this.publicacionId});
  final int publicacionId;

  @override
  State<PublicacionDetallePantalla> createState() => _PublicacionDetallePantallaState();
}

class _PublicacionDetallePantallaState extends State<PublicacionDetallePantalla> {
  bool _trabajando = false;

  Future<void> _ejecutar(Future<void> Function() accion) async {
    setState(() => _trabajando = true);
    await ejecutarConError(context, accion);
    if (mounted) setState(() => _trabajando = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final pub = store.publicacion(widget.publicacionId);
    if (pub == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const VistaVacia(titulo: 'Publicación no encontrada', icono: Icons.folder_off_outlined),
      );
    }
    final usuario = store.usuario;
    final esPropia = pub.usuarioId == usuario?.id;
    final puedeSolicitar = !esPropia && pub.esVisible && (usuario?.puedeSolicitar ?? false);

    return Scaffold(
      appBar: AppBar(title: Text(pub.material.nombre)),
      body: AbsorbPointer(
        absorbing: _trabajando,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            SeccionLista(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  StatusBadge.de(pub.estado),
                  StatusBadge(pub.modalidad.etiqueta, tono: Tono.neutro),
                ]),
                const SizedBox(height: 8),
                Text(pub.titulo, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Eco.tinta)),
                if (pub.descripcion.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(pub.descripcion, style: const TextStyle(fontSize: 16, color: Eco.tintaSuave)),
                ],
              ]),
            ]),
            SeccionLista(titulo: 'Cantidad', children: [
              FilaCantidad('Publicada', cantidad: pub.cantidadTotal, unidad: pub.unidad),
              FilaCantidad('Reservada', cantidad: pub.cantidadReservada, unidad: pub.unidad),
              FilaCantidad('Disponible', cantidad: pub.cantidadDisponible, unidad: pub.unidad, destacada: true),
            ]),
            SeccionLista(titulo: 'Condiciones', children: [
              if (pub.modalidad == Modalidad.venta) FilaDato('Precio', valor: '${mxn(pub.precioUnitario)} / ${pub.unidad.simbolo}'),
              FilaDato('Material', valor: pub.material.nombre),
              FilaDato('Categoría', valor: pub.material.categoria),
              FilaDato('Clasificación', valor: pub.material.clasificacion.etiqueta),
              FilaDato('Estado físico', valor: pub.estadoFisico.etiqueta),
              FilaDato('Recolección', valor: pub.recoleccion.etiqueta),
              FilaDato('Frecuencia', valor: pub.frecuencia.etiqueta),
            ]),
            SeccionLista(titulo: 'Oferente', children: [
              FilaDato('Publica', valor: pub.oferente),
              FilaDato('Ubicación', valor: pub.ubicacion.isEmpty ? 'Sin indicar' : pub.ubicacion),
              FilaDato('Publicado', valor: fechaRelativa(pub.creadaEn)),
            ]),
            if (esPropia) ..._seccionesPropias(store, pub)
            else if (!pub.esVisible)
              const SeccionLista(children: [
                Etiqueta('Esta publicación no recibe solicitudes por ahora.', icono: Icons.info_outline),
              ])
            else if (!(usuario?.puedeSolicitar ?? false))
              const SeccionLista(children: [
                Etiqueta('Tu rol no permite solicitar materiales.', icono: Icons.key_outlined),
              ]),
          ],
        ),
      ),
      bottomNavigationBar: puedeSolicitar
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(color: Eco.superficie, border: Border(top: BorderSide(color: Eco.borde))),
                child: BotonPrincipal(
                  texto: 'Solicitar',
                  color: Eco.verde,
                  alPulsar: () => abrirHoja(context, SolicitarHoja(publicacion: pub)),
                ),
              ),
            )
          : null,
    );
  }

  List<Widget> _seccionesPropias(AppStore store, Publicacion pub) {
    final abiertas = store.solicitudesAbiertas(pub.id);
    return [
      SeccionLista(titulo: 'Solicitudes recibidas', children: [
        if (abiertas.isEmpty) const Text('Sin solicitudes pendientes.', style: TextStyle(color: Eco.tintaSuave)),
        for (final s in abiertas)
          SolicitudRecibidaFila(
            solicitud: s,
            alAceptar: () => abrirHoja(context, AceptarSolicitudHoja(solicitud: s)),
            alRechazar: () => _ejecutar(() => store.rechazarSolicitud(s.id)),
          ),
      ]),
      SeccionLista(
        titulo: 'Gestión',
        pie: pub.estado == EstadoPublicacion.pendienteRevision
            ? 'Un administrador la aprobará desde el panel web; después aparecerá en Explorar.'
            : null,
        children: [
          switch (pub.estado) {
            EstadoPublicacion.publicada || EstadoPublicacion.reservadaParcial => _BotonFila(
                texto: 'Pausar publicación',
                icono: Icons.pause_circle_outline,
                alPulsar: () => _ejecutar(() => store.alternarPausa(pub.id))),
            EstadoPublicacion.pausada => _BotonFila(
                texto: 'Reanudar publicación',
                icono: Icons.play_circle_outline,
                alPulsar: () => _ejecutar(() => store.alternarPausa(pub.id))),
            EstadoPublicacion.pendienteRevision =>
              const Etiqueta('En revisión por administración', icono: Icons.hourglass_empty_rounded),
            _ => const Text('Sin acciones disponibles.', style: TextStyle(color: Eco.tintaSuave)),
          },
        ],
      ),
    ];
  }
}

/// Botón con aspecto de fila de lista.
class _BotonFila extends StatelessWidget {
  const _BotonFila({required this.texto, required this.icono, required this.alPulsar});
  final String texto;
  final IconData icono;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: alPulsar,
        child: Etiqueta(texto, icono: icono, color: Eco.verde, tamano: 16, peso: FontWeight.w500),
      );
}

/// Fila de solicitud recibida con Aceptar / Rechazar.
class SolicitudRecibidaFila extends StatelessWidget {
  const SolicitudRecibidaFila({super.key, required this.solicitud, required this.alAceptar, required this.alRechazar});
  final Solicitud solicitud;
  final VoidCallback alAceptar;
  final VoidCallback alRechazar;

  @override
  Widget build(BuildContext context) {
    final s = solicitud;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(s.solicitanteNombre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Eco.tinta))),
        StatusBadge.de(s.estado),
      ]),
      const SizedBox(height: 4),
      Text(s.publicacionTitulo, style: const TextStyle(fontSize: 15, color: Eco.tintaSuave)),
      const SizedBox(height: 4),
      Text(
        conUnidad(s.cantidadSolicitada, s.unidad) +
            (s.precioPropuesto > 0 ? ' · ${mxn(s.precioPropuesto)}/${s.unidad.simbolo}' : ''),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Eco.tinta),
      ),
      if (s.mensaje.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text('“${s.mensaje}”', style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: Eco.tinta)),
      ],
      const SizedBox(height: 10),
      Row(children: [
        FilledButton(
          onPressed: alAceptar,
          style: FilledButton.styleFrom(backgroundColor: Eco.verde, visualDensity: VisualDensity.compact),
          child: const Text('Aceptar'),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: () async {
            if (await confirmar(context, '¿Rechazar la solicitud de ${s.solicitanteNombre}?', accion: 'Rechazar')) {
              alRechazar();
            }
          },
          style: OutlinedButton.styleFrom(foregroundColor: Eco.alerta, visualDensity: VisualDensity.compact),
          child: const Text('Rechazar'),
        ),
      ]),
    ]);
  }
}
