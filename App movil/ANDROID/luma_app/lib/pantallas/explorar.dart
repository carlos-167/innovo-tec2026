// Explorar: buscador, selector Materiales · Productos · Alimentos, filtros y tarjetas.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'navegacion.dart';

enum _Seccion { materiales, productos, alimentos }

const _nombresSeccion = {_Seccion.materiales: 'Materiales', _Seccion.productos: 'Productos', _Seccion.alimentos: 'Alimentos'};

enum _Orden {
  recientes('Más recientes'),
  menorPrecio('Menor precio'),
  mayorCantidad('Mayor cantidad');

  const _Orden(this.etiqueta);
  final String etiqueta;
}

class ExplorarPantalla extends StatefulWidget {
  const ExplorarPantalla({super.key});

  @override
  State<ExplorarPantalla> createState() => _ExplorarPantallaState();
}

class _ExplorarPantallaState extends State<ExplorarPantalla> {
  _Seccion _seccion = _Seccion.materiales;
  final _busqueda = TextEditingController();
  String _modalidad = ''; // '' = todas
  String _municipio = ''; // '' = todas
  _Orden _orden = _Orden.recientes;

  @override
  void initState() {
    super.initState();
    _busqueda.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  bool _coincide(List<String> textos) {
    final t = _busqueda.text.trim().toLowerCase();
    if (t.isEmpty) return true;
    return textos.any((x) => x.toLowerCase().contains(t));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final visibles = store.publicacionesVisibles;
    final municipios = visibles.map((p) => p.municipio).where((m) => m.isNotEmpty).toSet().toList()..sort();

    final publicaciones = visibles.where((p) {
      final esProducto = p.material.clasificacion == Clasificacion.reutilizable;
      return (_seccion == _Seccion.productos) == esProducto &&
          (_modalidad.isEmpty || p.modalidad.name == _modalidad) &&
          (_municipio.isEmpty || p.municipio == _municipio) &&
          _coincide([p.titulo, p.material.nombre, p.material.categoria, p.municipio, p.oferente]);
    }).toList();
    switch (_orden) {
      case _Orden.recientes:
        publicaciones.sort((a, b) => b.creadaEn.compareTo(a.creadaEn));
      case _Orden.menorPrecio:
        publicaciones.sort((a, b) => a.precioUnitario.compareTo(b.precioUnitario));
      case _Orden.mayorCantidad:
        publicaciones.sort((a, b) => b.cantidadDisponible.compareTo(a.cantidadDisponible));
    }

    final alimentos = store.alimentos
        .where((a) => a.estado != EstadoAlimento.borrador && a.estado != EstadoAlimento.cancelado)
        .where((a) => _coincide([a.nombre, a.categoria, a.establecimiento]))
        .toList()
      // Disponibles primero; vencidos al final.
      ..sort((a, b) => (b.puedeSolicitarse ? 1 : 0) - (a.puedeSolicitarse ? 1 : 0));

    final total = _seccion == _Seccion.alimentos ? alimentos.length : publicaciones.length;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Eco.verde,
        onRefresh: store.refrescar,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const EncabezadoEco(titulo: 'Explorar'),
            const SizedBox(height: 18),
            _buscador(),
            const SizedBox(height: 18),
            SelectorSegmentado<_Seccion>(
              opciones: _Seccion.values,
              seleccion: _seccion,
              alCambiar: (s) => setState(() => _seccion = s),
              titulo: (s) => _nombresSeccion[s]!,
            ),
            if (_seccion != _Seccion.alimentos) ...[
              const SizedBox(height: 18),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  ChipFiltro<String>(
                    texto: _municipio.isEmpty ? 'Ubicación' : _municipio,
                    activo: _municipio.isNotEmpty,
                    opciones: [('', 'Todas'), for (final m in municipios) (m, m)],
                    alElegir: (v) => setState(() => _municipio = v),
                  ),
                  const SizedBox(width: 10),
                  ChipFiltro<String>(
                    texto: _modalidad.isEmpty ? 'Modalidad' : Modalidad.values.byName(_modalidad).etiqueta,
                    activo: _modalidad.isNotEmpty,
                    opciones: [('', 'Todas'), for (final m in Modalidad.values) (m.name, m.etiqueta)],
                    alElegir: (v) => setState(() => _modalidad = v),
                  ),
                  const SizedBox(width: 10),
                  ChipFiltro<_Orden>(
                    texto: 'Ordenar',
                    activo: _orden != _Orden.recientes,
                    opciones: [for (final o in _Orden.values) (o, o.etiqueta)],
                    alElegir: (v) => setState(() => _orden = v),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: Text(total == 1 ? '1 resultado' : '$total resultados',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Eco.tinta)),
              ),
              if (_seccion != _Seccion.alimentos)
                Text(_orden.etiqueta, style: const TextStyle(fontSize: 13, color: Eco.tintaSuave)),
            ]),
            const SizedBox(height: 18),
            if (total == 0)
              _busqueda.text.isEmpty
                  ? const VistaVacia(
                      titulo: 'Sin resultados por ahora',
                      icono: Icons.inventory_2_outlined,
                      descripcion: 'Prueba con otros filtros o vuelve más tarde.')
                  : VistaVacia(
                      titulo: 'Sin resultados para «${_busqueda.text}»',
                      icono: Icons.search_off_rounded,
                      descripcion: 'Revisa la ortografía o busca otra palabra.'),
            if (_seccion == _Seccion.alimentos)
              for (final a in alimentos) ...[
                TarjetaAlimento(alimento: a, alPulsar: () => abrirAlimento(context, a.id)),
                const SizedBox(height: 18),
              ]
            else
              for (final p in publicaciones) ...[
                TarjetaPublicacion(publicacion: p, alPulsar: () => abrirPublicacion(context, p.id)),
                const SizedBox(height: 18),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buscador() => Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: Eco.superficie,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Eco.borde),
        ),
        child: Row(children: [
          const Icon(Icons.search_rounded, color: Eco.tintaSuave, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _busqueda,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(hintText: '¿Qué recurso buscas?'),
            ),
          ),
          if (_busqueda.text.isNotEmpty)
            IconButton(
              tooltip: 'Borrar búsqueda',
              onPressed: _busqueda.clear,
              icon: const Icon(Icons.cancel_rounded, color: Eco.tintaSuave),
            ),
          const Icon(Icons.tune_rounded, color: Eco.verde),
        ]),
      );
}

// ---------------------------------------------------------------------------
// Tarjetas
// ---------------------------------------------------------------------------

/// Ilustración de la tarjeta: color e ícono por categoría.
class PortadaCategoria extends StatelessWidget {
  const PortadaCategoria({super.key, required this.categoria, this.alto = 150});
  final String categoria;
  final double alto;

  IconData get _icono => switch (categoria) {
        'Plásticos' => Icons.local_drink_outlined,
        'Papel y cartón' => Icons.inventory_2_outlined,
        'Metales' => Icons.hardware_outlined,
        'Vidrio' => Icons.wine_bar_outlined,
        'Textiles' => Icons.checkroom_outlined,
        'Madera' => Icons.layers_outlined,
        'Electrónicos' => Icons.desktop_windows_outlined,
        'Orgánicos' => Icons.eco_outlined,
        'Construcción' => Icons.apartment_outlined,
        'Panadería' => Icons.bakery_dining_outlined,
        'Frutas' || 'Frutas y verduras' => Icons.spa_outlined,
        'Lácteos' => Icons.water_drop_outlined,
        _ => Icons.recycling_rounded,
      };

  @override
  Widget build(BuildContext context) => Container(
        height: alto,
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Eco.menta, Eco.menta.withValues(alpha: 0.45)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Icon(_icono, size: alto * 0.36, color: Eco.verde.withValues(alpha: 0.55)),
      );
}

class _TarjetaBase extends StatelessWidget {
  const _TarjetaBase({required this.portada, required this.cuerpo, required this.alPulsar, this.opacidad = 1});
  final Widget portada;
  final Widget cuerpo;
  final VoidCallback alPulsar;
  final double opacidad;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: opacidad,
        child: Material(
          color: Eco.superficie,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: Eco.borde)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: alPulsar,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              portada,
              Padding(padding: const EdgeInsets.all(18), child: cuerpo),
            ]),
          ),
        ),
      );
}

/// Tarjeta de publicación: portada, precio, favorito, título, lugar, cantidad y oferente.
class TarjetaPublicacion extends StatelessWidget {
  const TarjetaPublicacion({super.key, required this.publicacion, required this.alPulsar});
  final Publicacion publicacion;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final p = publicacion;
    final esVenta = p.modalidad == Modalidad.venta;
    return _TarjetaBase(
      alPulsar: alPulsar,
      portada: Stack(children: [
        PortadaCategoria(categoria: p.material.categoria),
        Positioned(
          left: 14,
          bottom: 14,
          child: ChipEtiqueta(esVenta ? '${mxn(p.precioUnitario)} / ${p.unidad.simbolo}' : p.modalidad.etiqueta,
              tono: esVenta ? Tono.exito : Tono.aviso),
        ),
        Positioned(
          right: 12,
          top: 12,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.9), shape: BoxShape.circle),
            child: const Icon(Icons.favorite_border_rounded, color: Eco.tinta),
          ),
        ),
      ]),
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text(p.titulo,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Eco.tinta)),
          ),
          const Icon(Icons.chevron_right_rounded, color: Eco.tinta),
        ]),
        const SizedBox(height: 8),
        Etiqueta(p.ubicacion.isEmpty ? p.material.nombre : p.ubicacion, icono: Icons.place_outlined),
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider()),
        Row(children: [
          Text(conUnidad(p.cantidadDisponible, p.unidad),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Eco.verde)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(p.oferente,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, color: Eco.tintaSuave)),
          ),
        ]),
      ]),
    );
  }
}

/// Tarjeta de alimento: la caducidad se destaca y los vencidos se ven bloqueados.
class TarjetaAlimento extends StatelessWidget {
  const TarjetaAlimento({super.key, required this.alimento, required this.alPulsar});
  final PublicacionAlimento alimento;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final a = alimento;
    final estado = a.estadoEfectivo();
    final vencido = estado == EstadoAlimento.vencido;
    final donacion = a.modalidad == ModalidadAlimento.donacion;
    Widget portada = Stack(children: [
      PortadaCategoria(categoria: a.categoria, alto: 120),
      Positioned(
        left: 14,
        bottom: 14,
        child: ChipEtiqueta(donacion ? 'Donación' : '${mxn(a.precioUnitario)} / ${a.unidad.simbolo}',
            tono: donacion ? Tono.aviso : Tono.exito),
      ),
      Positioned(right: 12, top: 12, child: StatusBadge.de(estado)),
    ]);
    if (vencido) {
      portada = ColorFiltered(colorFilter: const ColorFilter.mode(Colors.grey, BlendMode.saturation), child: portada);
    }
    return _TarjetaBase(
      alPulsar: alPulsar,
      opacidad: vencido ? 0.75 : 1,
      portada: portada,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a.nombre, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Eco.tinta)),
        const SizedBox(height: 8),
        FechasAlimento(alimento: a),
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider()),
        Row(children: [
          Text(conUnidad(a.cantidad, a.unidad), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Eco.verde)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(a.establecimiento,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, color: Eco.tintaSuave)),
          ),
        ]),
      ]),
    );
  }
}

IconData iconoConservacion(Conservacion? c) => switch (c) {
      Conservacion.ambiente => Icons.thermostat_outlined,
      Conservacion.refrigerado => Icons.kitchen_outlined,
      Conservacion.congelado => Icons.ac_unit_rounded,
      null => Icons.restaurant,
    };

/// Fila compacta de alimento («Mis alimentos»).
class AlimentoFila extends StatelessWidget {
  const AlimentoFila({super.key, required this.alimento});
  final PublicacionAlimento alimento;

  @override
  Widget build(BuildContext context) {
    final a = alimento;
    final estado = a.estadoEfectivo();
    final vencido = estado == EstadoAlimento.vencido;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      IconoCuadro(iconoConservacion(a.conservacion),
          color: vencido ? Eco.alerta : Eco.naranja,
          fondo: vencido ? Eco.alerta.withValues(alpha: 0.12) : Eco.naranjaSuave,
          tamano: 44),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(a.nombre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Eco.tinta))),
            StatusBadge.de(estado),
          ]),
          const SizedBox(height: 4),
          Text('${conUnidad(a.cantidad, a.unidad)} · ${a.modalidad.etiqueta}',
              style: const TextStyle(fontSize: 15, color: Eco.tintaSuave)),
          const SizedBox(height: 4),
          FechasAlimento(alimento: a, tamano: 13),
        ]),
      ),
    ]);
  }
}

/// La caducidad se destaca; el consumo preferente se muestra como dato informativo.
class FechasAlimento extends StatelessWidget {
  const FechasAlimento({super.key, required this.alimento, this.tamano = 15});
  final PublicacionAlimento alimento;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final c = alimento.fechaCaducidad;
    final p = alimento.fechaConsumoPreferente;
    if (c != null) {
      return Etiqueta('Caduca: ${fechaCorta(c)}',
          icono: Icons.warning_amber_rounded, color: alimento.estaCaducado() ? Eco.alerta : Eco.naranja, tamano: tamano);
    }
    if (p != null) {
      return Etiqueta('Consumo preferente: ${fechaCorta(p)}', icono: Icons.calendar_today_outlined, tamano: tamano);
    }
    return const SizedBox.shrink();
  }
}
