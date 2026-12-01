// Piezas de formulario (equivalentes a Form, TextField, Picker, Toggle y DatePicker de iOS).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/formato.dart';
import '../tema/tema.dart';

/// Formulario a pantalla completa con «Cancelar» y la acción principal arriba (las hojas de iOS).
class HojaFormulario extends StatelessWidget {
  const HojaFormulario({
    super.key,
    required this.titulo,
    required this.accion,
    required this.alConfirmar,
    required this.children,
    this.enviando = false,
    this.inferior,
  });
  final String titulo;
  final String accion;
  final VoidCallback? alConfirmar;
  final List<Widget> children;
  final bool enviando;
  final Widget? inferior;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !enviando,
        child: Scaffold(
          appBar: AppBar(
            leadingWidth: 100,
            leading: TextButton(
              onPressed: enviando ? null : () => Navigator.maybePop(context),
              style: TextButton.styleFrom(foregroundColor: Eco.verde),
              child: const Text('Cancelar', style: TextStyle(fontSize: 16)),
            ),
            title: Text(titulo),
            actions: [
              if (enviando)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)),
                )
              else
                TextButton(
                  onPressed: alConfirmar,
                  style: TextButton.styleFrom(foregroundColor: Eco.verde),
                  child: Text(accion, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              const SizedBox(width: 4),
            ],
          ),
          body: GestureDetector(
            onTap: () => FocusScope.of(context).unfocus(),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [...children, if (inferior != null) inferior!],
            ),
          ),
        ),
      );
}

/// Fila «etiqueta ··· [número]» con teclado decimal.
class CampoNumero extends StatelessWidget {
  const CampoNumero({super.key, required this.etiqueta, required this.controlador, this.pista = '0'});
  final String etiqueta;
  final TextEditingController controlador;
  final String pista;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(etiqueta, style: const TextStyle(fontSize: 16, color: Eco.tinta))),
        SizedBox(
          width: 130,
          child: TextField(
            controller: controlador,
            textAlign: TextAlign.right,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: InputDecoration(hintText: pista),
            style: const TextStyle(fontSize: 16, color: Eco.tinta),
          ),
        ),
      ]);
}

/// Campo de texto libre (una o varias líneas).
class CampoTexto extends StatelessWidget {
  const CampoTexto({super.key, required this.controlador, required this.pista, this.lineas = 1, this.alCambiar});
  final TextEditingController controlador;
  final String pista;
  final int lineas;
  final ValueChanged<String>? alCambiar;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controlador,
        minLines: 1,
        maxLines: lineas,
        onChanged: alCambiar,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: pista),
        style: const TextStyle(fontSize: 16, color: Eco.tinta),
      );
}

/// Fila «etiqueta ··· valor ⌄» que abre un menú de opciones (Picker de iOS).
class FilaSelector<T> extends StatelessWidget {
  const FilaSelector({super.key, required this.etiqueta, required this.valor, required this.opciones, required this.alElegir, this.pista = 'Elige…'});
  final String etiqueta;
  final T? valor;
  final List<(T, String)> opciones;
  final ValueChanged<T> alElegir;
  final String pista;

  @override
  Widget build(BuildContext context) {
    String? textoActual;
    for (final (v, e) in opciones) {
      if (v == valor) textoActual = e;
    }
    return PopupMenuButton<T>(
      onSelected: alElegir,
      color: Eco.superficie,
      itemBuilder: (_) => [
        for (final (v, e) in opciones)
          PopupMenuItem<T>(
            value: v,
            child: Row(children: [
              Expanded(child: Text(e)),
              if (v == valor) const Icon(Icons.check_rounded, color: Eco.verde, size: 20),
            ]),
          ),
      ],
      child: Row(children: [
        Expanded(child: Text(etiqueta, style: const TextStyle(fontSize: 16, color: Eco.tinta))),
        Flexible(
          child: Text(textoActual ?? pista,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, color: textoActual == null ? Eco.tintaSuave : Eco.verde)),
        ),
        const Icon(Icons.unfold_more_rounded, color: Eco.tintaSuave, size: 20),
      ]),
    );
  }
}

/// Selector segmentado compacto dentro de un formulario.
class SegmentosFormulario<T> extends StatelessWidget {
  const SegmentosFormulario({super.key, required this.opciones, required this.valor, required this.alCambiar});
  final List<(T, String)> opciones;
  final T valor;
  final ValueChanged<T> alCambiar;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: SegmentedButton<T>(
          showSelectedIcon: false,
          segments: [for (final (v, e) in opciones) ButtonSegment<T>(value: v, label: Text(e))],
          selected: {valor},
          onSelectionChanged: (s) => alCambiar(s.first),
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: Eco.menta,
            selectedForegroundColor: Eco.profundo,
            foregroundColor: Eco.tintaSuave,
            side: const BorderSide(color: Eco.borde),
          ),
        ),
      );
}

/// Fila con interruptor (Toggle de iOS).
class FilaInterruptor extends StatelessWidget {
  const FilaInterruptor({super.key, required this.etiqueta, required this.valor, required this.alCambiar});
  final String etiqueta;
  final bool valor;
  final ValueChanged<bool> alCambiar;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(etiqueta, style: const TextStyle(fontSize: 16, color: Eco.tinta))),
        Switch(value: valor, onChanged: alCambiar),
      ]);
}

/// Fila de fecha (y opcionalmente hora) con selector nativo de Android.
class FilaFecha extends StatelessWidget {
  const FilaFecha({super.key, required this.etiqueta, required this.fecha, required this.alCambiar, this.conHora = false});
  final String etiqueta;
  final DateTime fecha;
  final ValueChanged<DateTime> alCambiar;
  final bool conHora;

  Future<void> _elegir(BuildContext context) async {
    final dia = await showDatePicker(
      context: context,
      initialDate: fecha,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (dia == null || !context.mounted) return;
    if (!conHora) {
      alCambiar(dia);
      return;
    }
    final hora = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(fecha));
    alCambiar(DateTime(dia.year, dia.month, dia.day, hora?.hour ?? fecha.hour, hora?.minute ?? fecha.minute));
  }

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => _elegir(context),
        child: Row(children: [
          Expanded(child: Text(etiqueta, style: const TextStyle(fontSize: 16, color: Eco.tinta))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: Eco.campo, borderRadius: BorderRadius.circular(8)),
            child: Text(conHora ? fechaHora(fecha) : fechaCorta(fecha), style: const TextStyle(fontSize: 15, color: Eco.tinta)),
          ),
        ]),
      );
}

/// Mensaje de error de un campo.
class MensajeCampo extends StatelessWidget {
  const MensajeCampo(this.mensaje, {super.key});
  final String mensaje;

  @override
  Widget build(BuildContext context) => Etiqueta(mensaje, icono: Icons.error_outline, color: Eco.alerta, tamano: 13);
}
