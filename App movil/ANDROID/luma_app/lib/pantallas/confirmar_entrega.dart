// El comprador registra lo que llegó (entregado) y lo que acepta. Las dos comisiones
// se calculan sobre la cantidad ACEPTADA. Requiere conexión: no se confirma nada sin el servidor.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/dominio.dart';
import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'formulario.dart';

class ConfirmarEntregaHoja extends StatefulWidget {
  const ConfirmarEntregaHoja({super.key, required this.operacion});
  final Operacion operacion;

  @override
  State<ConfirmarEntregaHoja> createState() => _ConfirmarEntregaHojaState();
}

class _ConfirmarEntregaHojaState extends State<ConfirmarEntregaHoja> {
  late final _entregada = TextEditingController(text: textoApi(widget.operacion.cantidadAcordada));
  late final _aceptada = TextEditingController(text: textoApi(widget.operacion.cantidadAcordada));
  bool _enviando = false;

  Operacion get _op => widget.operacion;
  double get _ent => leerNumero(_entregada.text) ?? 0;
  double get _acep => leerNumero(_aceptada.text) ?? 0;

  List<String> get _errores => [
        if (_ent <= 0 || _acep <= 0) 'Las cantidades deben ser mayores que cero.',
        if (_ent > _op.cantidadAcordada)
          'Lo entregado no puede superar lo acordado (${conUnidad(_op.cantidadAcordada, _op.unidad)}).',
        if (_acep > _ent) 'Lo aceptado no puede ser mayor que lo entregado.',
      ];

  @override
  void initState() {
    super.initState();
    _entregada.addListener(() => setState(() {}));
    _aceptada.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _entregada.dispose();
    _aceptada.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    setState(() => _enviando = true);
    final store = context.read<AppStore>();
    final ok = await ejecutarConError(context, () => store.confirmarEntrega(_op.id, _ent, _acep));
    if (!mounted) return;
    setState(() => _enviando = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final errores = _errores;
    // Vista previa con las mismas reglas del dominio.
    final copia = _op.copiar(cantidadEntregada: _ent, cantidadAceptada: _acep);
    final previa = copia.copiar(comisiones: Comisiones.calcular(copia));
    final u = _op.unidad;

    return HojaFormulario(
      titulo: 'Confirmar entrega',
      accion: 'Confirmar',
      enviando: _enviando,
      alConfirmar: errores.isEmpty ? _confirmar : null,
      children: [
        SeccionLista(
          titulo: _op.folio,
          pie: 'Registra el peso real de la báscula. Lo aceptado es lo que cuenta como recuperado y la base del cobro.',
          children: [
            FilaDato('Acordado', valor: conUnidad(_op.cantidadAcordada, u)),
            CampoNumero(etiqueta: 'Entregado (${u.simbolo})', controlador: _entregada),
            CampoNumero(etiqueta: 'Aceptado (${u.simbolo})', controlador: _aceptada),
            if (_ent > 0 && _ent < _op.cantidadAcordada)
              Etiqueta('Faltan ${conUnidad(_op.cantidadAcordada - _ent, u)} respecto a lo acordado.',
                  icono: Icons.info_outline, color: Eco.naranja, tamano: 13),
            if (_acep > 0 && _acep < _ent)
              Etiqueta('Rechazas ${conUnidad(_ent - _acep, u)} por calidad o condición.',
                  icono: Icons.info_outline, color: Eco.naranja, tamano: 13),
          ],
        ),
        if (_op.modalidad == Modalidad.venta && errores.isEmpty)
          SeccionLista(titulo: 'Resultado', children: [
            FilaDato('Valor comercial', valor: previa.valorComercial == null ? '—' : mxn(previa.valorComercial!)),
            for (final c in previa.comisiones)
              FilaDato('Comisión ${c.parte.etiqueta.toLowerCase()} (${porcentaje(c.porcentaje)})', valor: mxn(c.monto)),
          ]),
        if (errores.isNotEmpty) SeccionLista(children: [for (final e in errores) Text(e, style: const TextStyle(color: Eco.alerta))]),
      ],
    );
  }
}

/// Lo aprovechado es la última etapa y nunca supera lo aceptado.
class AprovechamientoHoja extends StatefulWidget {
  const AprovechamientoHoja({super.key, required this.operacion});
  final Operacion operacion;

  @override
  State<AprovechamientoHoja> createState() => _AprovechamientoHojaState();
}

class _AprovechamientoHojaState extends State<AprovechamientoHoja> {
  late final _cantidad = TextEditingController(text: textoApi(widget.operacion.cantidadAceptada ?? 0));
  bool _enviando = false;

  double get _maximo => widget.operacion.cantidadAceptada ?? 0;
  double get _valor => leerNumero(_cantidad.text) ?? 0;
  bool get _valida => _valor > 0 && _valor <= _maximo;

  @override
  void initState() {
    super.initState();
    _cantidad.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _cantidad.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() => _enviando = true);
    final store = context.read<AppStore>();
    final ok = await ejecutarConError(context, () => store.registrarAprovechamiento(widget.operacion.id, _valor));
    if (!mounted) return;
    setState(() => _enviando = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.operacion.unidad;
    return HojaFormulario(
      titulo: 'Aprovechamiento',
      accion: 'Guardar',
      enviando: _enviando,
      alConfirmar: _valida ? _guardar : null,
      children: [
        SeccionLista(
          pie: 'Cantidad que realmente se recicló, reutilizó o transformó. No puede superar lo aceptado.',
          children: [
            FilaDato('Aceptado', valor: conUnidad(_maximo, u)),
            CampoNumero(etiqueta: 'Aprovechado (${u.simbolo})', controlador: _cantidad),
          ],
        ),
        if (_valor > _maximo)
          const Text('Lo aprovechado no puede superar lo aceptado.', style: TextStyle(color: Eco.alerta)),
      ],
    );
  }
}
