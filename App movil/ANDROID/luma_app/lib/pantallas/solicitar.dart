// Solicitud del comprador y aceptación del generador. Ambas muestran la estimación
// con la misma fórmula del backend: la comisión real se calcula sobre la cantidad ACEPTADA.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/dominio.dart';
import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'formulario.dart';

class SolicitarHoja extends StatefulWidget {
  const SolicitarHoja({super.key, required this.publicacion});
  final Publicacion publicacion;

  @override
  State<SolicitarHoja> createState() => _SolicitarHojaState();
}

class _SolicitarHojaState extends State<SolicitarHoja> {
  final _cantidad = TextEditingController();
  late final _precio = TextEditingController(
      text: widget.publicacion.precioUnitario > 0 ? textoApi(widget.publicacion.precioUnitario) : '');
  final _mensaje = TextEditingController();
  bool _enviando = false;

  Publicacion get _pub => widget.publicacion;
  bool get _esVenta => _pub.modalidad == Modalidad.venta;
  double get _cant => leerNumero(_cantidad.text) ?? 0;
  double get _prec => leerNumero(_precio.text) ?? 0;

  List<String> get _errores => [
        if (_cant <= 0) 'Indica una cantidad mayor que cero.',
        if (_cant > _pub.cantidadDisponible) 'Solo hay ${conUnidad(_pub.cantidadDisponible, _pub.unidad)} disponibles.',
        if (_esVenta && _prec <= 0) 'Indica un precio mayor que cero.',
      ];

  @override
  void initState() {
    super.initState();
    for (final c in [_cantidad, _precio]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _cantidad.dispose();
    _precio.dispose();
    _mensaje.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    setState(() => _enviando = true);
    final store = context.read<AppStore>();
    final ok = await ejecutarConError(
        context, () => store.enviarSolicitud(_pub.id, _cant, _esVenta ? _prec : 0, _mensaje.text));
    if (!mounted) return;
    setState(() => _enviando = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => HojaFormulario(
        titulo: 'Solicitar',
        accion: 'Enviar',
        enviando: _enviando,
        alConfirmar: _errores.isEmpty ? _enviar : null,
        children: [
          SeccionLista(titulo: _pub.titulo, children: [
            FilaDato('Disponible', valor: conUnidad(_pub.cantidadDisponible, _pub.unidad)),
            CampoNumero(etiqueta: 'Cantidad (${_pub.unidad.simbolo})', controlador: _cantidad),
            if (_esVenta) CampoNumero(etiqueta: 'Precio propuesto (\$/${_pub.unidad.simbolo})', controlador: _precio),
            CampoTexto(controlador: _mensaje, pista: 'Mensaje para el oferente (opcional)', lineas: 3),
          ]),
          if (_esVenta)
            EstimacionSeccion(cantidad: _cant, precio: _prec, porcentaje: Tarifas.comprador)
          else
            SeccionLista(children: [Etiqueta('${_pub.modalidad.etiqueta}: no genera comisión.', icono: Icons.card_giftcard)]),
          if (_errores.isNotEmpty && _cantidad.text.isNotEmpty)
            SeccionLista(children: [for (final e in _errores) Text(e, style: const TextStyle(color: Eco.alerta))]),
        ],
      );
}

// ---------------------------------------------------------------------------
// Aceptar solicitud (generador)
// ---------------------------------------------------------------------------

class AceptarSolicitudHoja extends StatefulWidget {
  const AceptarSolicitudHoja({super.key, required this.solicitud});
  final Solicitud solicitud;

  @override
  State<AceptarSolicitudHoja> createState() => _AceptarSolicitudHojaState();
}

class _AceptarSolicitudHojaState extends State<AceptarSolicitudHoja> {
  ModalidadCobro _cobro = ModalidadCobro.directo;
  bool _enviando = false;

  Future<void> _aceptar() async {
    setState(() => _enviando = true);
    final store = context.read<AppStore>();
    final ok = await ejecutarConError(context, () => store.aceptarSolicitud(widget.solicitud.id, _cobro));
    if (!mounted) return;
    setState(() => _enviando = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.solicitud;
    final pub = context.watch<AppStore>().publicacion(s.publicacionId);
    final precio = s.precioPropuesto > 0 ? s.precioPropuesto : (pub?.precioUnitario ?? 0);
    return HojaFormulario(
      titulo: 'Aceptar solicitud',
      accion: 'Aceptar',
      enviando: _enviando,
      alConfirmar: _aceptar,
      children: [
        SeccionLista(titulo: 'Solicitud', children: [
          FilaDato('Solicitante', valor: s.solicitanteNombre),
          FilaDato('Cantidad', valor: conUnidad(s.cantidadSolicitada, s.unidad)),
          if (pub != null) FilaDato('Disponible hoy', valor: conUnidad(pub.cantidadDisponible, pub.unidad)),
        ]),
        if (pub?.modalidad == Modalidad.venta) ...[
          SeccionLista(
            titulo: '¿Cómo se paga el material?',
            pie: _cobro.explicacion,
            children: [
              for (final m in ModalidadCobro.values)
                InkWell(
                  onTap: () => setState(() => _cobro = m),
                  child: Row(children: [
                    Expanded(child: Text(m.etiqueta, style: const TextStyle(fontSize: 16, color: Eco.tinta))),
                    if (_cobro == m) const Icon(Icons.check_rounded, color: Eco.verde),
                  ]),
                ),
            ],
          ),
          EstimacionSeccion(cantidad: s.cantidadSolicitada, precio: precio, porcentaje: Tarifas.generador),
        ],
        SeccionLista(children: [
          Etiqueta(
            'Aceptar reserva ${conUnidad(s.cantidadSolicitada, s.unidad)} y crea la operación con folio. '
            'Es un compromiso comercial, todavía no una entrega.',
            icono: Icons.info_outline,
            tamano: 13,
          ),
        ]),
      ],
    );
  }
}

/// V = Q × P y comisión = V × % de la parte. Solo informativo.
class EstimacionSeccion extends StatelessWidget {
  const EstimacionSeccion({super.key, required this.cantidad, required this.precio, required this.porcentaje});
  final double cantidad;
  final double precio;
  final double porcentaje;

  @override
  Widget build(BuildContext context) {
    final valor = Comisiones.valorComercial(cantidad < 0 ? 0 : cantidad, precio < 0 ? 0 : precio);
    final comision = Comisiones.comision(valor, porcentaje);
    return SeccionLista(
      titulo: 'Estimación',
      pie: 'La tarifa se congela al aceptar. La comisión definitiva se calcula con la cantidad que el comprador '
          'acepte al recibir, no con la solicitada.',
      children: [
        FilaDato('Valor estimado (Q × P)', valor: mxn(valor)),
        FilaDato('Tu comisión estimada (${porcentaje.toStringAsFixed(0)} %)', valor: mxn(comision)),
      ],
    );
  }
}
