// Publicar alimento: fechas y conservación van primero y se validan antes de enviar.
// Si la caducidad ya pasó, la publicación se bloquea.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'formulario.dart';

class PublicarAlimentoHoja extends StatefulWidget {
  const PublicarAlimentoHoja({super.key});

  @override
  State<PublicarAlimentoHoja> createState() => _PublicarAlimentoHojaState();
}

class _PublicarAlimentoHojaState extends State<PublicarAlimentoHoja> {
  final _b = NuevoAlimento();
  final _nombre = TextEditingController();
  final _categoria = TextEditingController();
  final _cantidad = TextEditingController();
  final _precio = TextEditingController();
  final _instrucciones = TextEditingController();

  bool _tieneCaducidad = false;
  bool _tieneConsumoPreferente = true;
  bool _tieneHorario = false;
  DateTime _caducidad = DateTime.now();
  DateTime _consumoPreferente = DateTime.now().add(const Duration(days: 1));
  DateTime _horarioInicio = DateTime.now();
  DateTime _horarioFin = DateTime.now().add(const Duration(hours: 3));

  bool _enviando = false;
  bool _intentoEnviar = false;

  @override
  void dispose() {
    for (final c in [_nombre, _categoria, _cantidad, _precio, _instrucciones]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Borrador con las fechas que la persona activó.
  NuevoAlimento _final() => _b
    ..nombre = _nombre.text
    ..categoria = _categoria.text
    ..cantidad = leerNumero(_cantidad.text) ?? 0
    ..precioUnitario = leerNumero(_precio.text) ?? 0
    ..instrucciones = _instrucciones.text
    ..fechaCaducidad = _tieneCaducidad ? _caducidad : null
    ..fechaConsumoPreferente = _tieneConsumoPreferente ? _consumoPreferente : null
    ..ventanaInicio = _tieneHorario ? _horarioInicio : null
    ..ventanaFin = _tieneHorario ? _horarioFin : null;

  Future<void> _publicar() async {
    setState(() => _intentoEnviar = true);
    if (_final().validar().isNotEmpty) return;
    setState(() => _enviando = true);
    final store = context.read<AppStore>();
    final ok = await ejecutarConError(context, () => store.publicarAlimento(_final()));
    if (!mounted) return;
    setState(() => _enviando = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final errores = _final().validar();

    /// Error de un campo después del primer intento (la caducidad vencida se avisa de inmediato).
    Widget? error(CampoAlimento campo) {
      final m = errores[campo];
      final caducidadVencida = campo == CampoAlimento.fechas && _tieneCaducidad && m != null;
      return m != null && (_intentoEnviar || caducidadVencida) ? MensajeCampo(m) : null;
    }

    return HojaFormulario(
      titulo: 'Publicar alimento',
      accion: 'Publicar',
      enviando: _enviando,
      alConfirmar: _publicar,
      children: [
        SeccionLista(
          titulo: 'Seguridad alimentaria',
          pie: 'La caducidad vencida bloquea la publicación. El consumo preferente vencido no la bloquea, '
              'pero se muestra al receptor.',
          children: [
            FilaInterruptor(
                etiqueta: 'Tiene fecha de caducidad',
                valor: _tieneCaducidad,
                alCambiar: (v) => setState(() => _tieneCaducidad = v)),
            if (_tieneCaducidad)
              FilaFecha(etiqueta: 'Caducidad', fecha: _caducidad, alCambiar: (f) => setState(() => _caducidad = f)),
            FilaInterruptor(
                etiqueta: 'Tiene consumo preferente',
                valor: _tieneConsumoPreferente,
                alCambiar: (v) => setState(() => _tieneConsumoPreferente = v)),
            if (_tieneConsumoPreferente)
              FilaFecha(
                  etiqueta: 'Consumo preferente',
                  fecha: _consumoPreferente,
                  alCambiar: (f) => setState(() => _consumoPreferente = f)),
            FilaSelector<Conservacion>(
              etiqueta: 'Conservación',
              valor: _b.conservacion,
              opciones: [for (final c in Conservacion.values) (c, c.etiqueta)],
              alElegir: (c) => setState(() => _b.conservacion = c),
            ),
            CampoTexto(controlador: _instrucciones, pista: 'Instrucciones de conservación (opcional)', lineas: 3),
            if (error(CampoAlimento.fechas) case final w?) w,
            if (error(CampoAlimento.conservacion) case final w?) w,
          ],
        ),
        SeccionLista(titulo: 'Alimento', children: [
          CampoTexto(controlador: _nombre, pista: 'Nombre, p. ej. «Pan del día»', alCambiar: (_) => setState(() {})),
          if (error(CampoAlimento.nombre) case final w?) w,
          CampoTexto(
              controlador: _categoria, pista: 'Categoría (panadería, lácteos, frutas…)', alCambiar: (_) => setState(() {})),
          if (error(CampoAlimento.categoria) case final w?) w,
          Row(children: [
            Expanded(child: CampoNumero(etiqueta: 'Cantidad', controlador: _cantidad)),
            const SizedBox(width: 8),
            DropdownButton<Unidad>(
              value: _b.unidad,
              underline: const SizedBox.shrink(),
              items: [for (final u in Unidad.values) DropdownMenuItem(value: u, child: Text(u.simbolo))],
              onChanged: (u) => setState(() => _b.unidad = u ?? _b.unidad),
            ),
          ]),
          if (error(CampoAlimento.cantidad) case final w?) w,
        ]),
        SeccionLista(titulo: 'Entrega', children: [
          SegmentosFormulario<ModalidadAlimento>(
            opciones: [for (final m in ModalidadAlimento.values) (m, m.etiqueta)],
            valor: _b.modalidad,
            alCambiar: (m) => setState(() => _b.modalidad = m),
          ),
          if (_b.modalidad == ModalidadAlimento.ventaDescuento) ...[
            CampoNumero(etiqueta: 'Precio por ${_b.unidad.simbolo}', controlador: _precio, pista: r'$0.00'),
            if (error(CampoAlimento.precio) case final w?) w,
          ],
          FilaInterruptor(
              etiqueta: 'Horario de entrega', valor: _tieneHorario, alCambiar: (v) => setState(() => _tieneHorario = v)),
          if (_tieneHorario) ...[
            FilaFecha(
                etiqueta: 'Desde', fecha: _horarioInicio, conHora: true, alCambiar: (f) => setState(() => _horarioInicio = f)),
            FilaFecha(etiqueta: 'Hasta', fecha: _horarioFin, conHora: true, alCambiar: (f) => setState(() => _horarioFin = f)),
            if (error(CampoAlimento.ventana) case final w?) w,
          ],
        ]),
      ],
    );
  }
}
