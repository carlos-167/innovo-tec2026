// Sistema de diseño LÜMA: mismo que DesignSystem/Tema.swift en iOS.
// Fondo crema, verde profundo, tarjetas claras con borde suave y etiquetas de estado de color.
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../pantallas/navegacion.dart';

class Eco {
  /// Verde profundo: encabezados, tarjeta de actividad, botón principal.
  static const profundo = Color(0xFF173F35);

  /// Verde de acción: textos destacados, íconos, botón «Continuar».
  static const verde = Color(0xFF1F6B53);

  /// Menta: fondos de íconos, chips de precio y avisos positivos.
  static const menta = Color(0xFFDFEDE5);
  static const fondo = Color(0xFFF4F3EE);
  static const superficie = Color(0xFFFCFBF7);
  static const campo = Color(0xFFF0EBDF);
  static const borde = Color(0xFFE2E1D9);
  static const tinta = Color(0xFF1E2A25);
  static const tintaSuave = Color(0xFF6B746F);
  static const naranja = Color(0xFFB5651D);
  static const naranjaSuave = Color(0xFFFBEBD9);
  static const azul = Color(0xFF4A6F86);
  static const azulSuave = Color(0xFFE3EEF4);
  static const alerta = Color(0xFFC4503A);
}

Color colorTono(Tono t) => switch (t) {
      Tono.neutro => Eco.tintaSuave,
      Tono.info => Eco.azul,
      Tono.aviso => Eco.naranja,
      Tono.exito => Eco.verde,
      Tono.peligro => Eco.alerta,
    };

Color fondoTono(Tono t) => switch (t) {
      Tono.neutro => Eco.borde.withValues(alpha: 0.7),
      Tono.info => Eco.azulSuave,
      Tono.aviso => Eco.naranjaSuave,
      Tono.exito => Eco.menta,
      Tono.peligro => Eco.alerta.withValues(alpha: 0.12),
    };

ThemeData temaEco() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: Eco.verde, primary: Eco.verde, surface: Eco.superficie),
    scaffoldBackgroundColor: Eco.fondo,
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: Eco.fondo,
      foregroundColor: Eco.tinta,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Eco.tinta),
    ),
    dividerTheme: const DividerThemeData(color: Eco.borde, thickness: 1, space: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Eco.superficie,
      indicatorColor: Eco.menta,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? Eco.verde : Eco.tintaSuave,
          )),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? Eco.verde : Eco.tintaSuave)),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: InputBorder.none,
      hintStyle: TextStyle(color: Eco.tintaSuave),
      isDense: true,
    ),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: Eco.verde),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Eco.verde),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Eco.verde : null),
    ),
  );
}

// ---------------------------------------------------------------------------
// Etiquetas
// ---------------------------------------------------------------------------

/// Etiqueta de estado en mayúsculas («EN NEGOCIACIÓN», «PROGRAMADA»).
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.texto, {super.key, required this.tono});
  StatusBadge.de(EstadoMostrable estado, {super.key})
      : texto = estado.etiqueta,
        tono = estado.tono;

  final String texto;
  final Tono tono;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: fondoTono(tono), borderRadius: BorderRadius.circular(999)),
        child: Text(
          texto.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: colorTono(tono)),
        ),
      );
}

/// Chip de precio o modalidad sobre la portada de una tarjeta.
class ChipEtiqueta extends StatelessWidget {
  const ChipEtiqueta(this.texto, {super.key, this.tono = Tono.exito});
  final String texto;
  final Tono tono;

  @override
  Widget build(BuildContext context) {
    final aviso = tono == Tono.aviso;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: aviso ? Eco.naranjaSuave : Eco.menta, borderRadius: BorderRadius.circular(999)),
      child: Text(texto,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: aviso ? Eco.naranja : Eco.profundo)),
    );
  }
}

// ---------------------------------------------------------------------------
// Tarjetas, íconos y logo
// ---------------------------------------------------------------------------

/// Tarjeta clara con borde suave.
class TarjetaEco extends StatelessWidget {
  const TarjetaEco({super.key, required this.child, this.padding = 18, this.radio = 22, this.onTap, this.color = Eco.superficie});
  final Widget child;
  final double padding;
  final double radio;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radio),
      side: const BorderSide(color: Eco.borde),
    );
    return Material(
      color: color,
      shape: forma,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(width: double.infinity, padding: EdgeInsets.all(padding), child: child),
      ),
    );
  }
}

/// Ícono dentro de un cuadro redondeado.
class IconoCuadro extends StatelessWidget {
  const IconoCuadro(this.icono, {super.key, this.color = Eco.verde, this.fondo = Eco.menta, this.tamano = 48});
  final IconData icono;
  final Color color;
  final Color fondo;
  final double tamano;

  @override
  Widget build(BuildContext context) => Container(
        width: tamano,
        height: tamano,
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(tamano * 0.3)),
        child: Icon(icono, color: color, size: tamano * 0.46),
      );
}

/// Logo cuadrado verde con la hoja.
class LogoMarca extends StatelessWidget {
  const LogoMarca({super.key, this.tamano = 44});
  final double tamano;

  @override
  Widget build(BuildContext context) => Container(
        width: tamano,
        height: tamano,
        decoration: BoxDecoration(color: Eco.profundo, borderRadius: BorderRadius.circular(tamano * 0.28)),
        child: Icon(Icons.eco_outlined, color: Colors.white, size: tamano * 0.5),
      );
}

/// Encabezado de las pestañas: logo, título y campana con contador.
class EncabezadoEco extends StatelessWidget {
  const EncabezadoEco({super.key, required this.titulo, this.supertitulo});
  final String titulo;
  final String? supertitulo;

  @override
  Widget build(BuildContext context) {
    final sinLeer = context.watch<AppStore>().notificacionesSinLeer;
    return Row(
      children: [
        const LogoMarca(),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (supertitulo != null) TituloSeccion(supertitulo!),
              Text(titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600, color: Eco.tinta)),
            ],
          ),
        ),
        Semantics(
          label: 'Notificaciones, $sinLeer sin leer',
          button: true,
          child: GestureDetector(
            onTap: () => abrirNotificaciones(context),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Eco.superficie,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Eco.borde),
                  ),
                  child: const Icon(Icons.notifications_none_rounded, color: Eco.tinta),
                ),
                if (sinLeer > 0)
                  Positioned(
                    right: -6,
                    top: -6,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(color: Eco.alerta, borderRadius: BorderRadius.circular(10)),
                      alignment: Alignment.center,
                      child: Text('$sinLeer',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Título de sección en mayúsculas («MI ACTIVIDAD»).
class TituloSeccion extends StatelessWidget {
  const TituloSeccion(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) => Text(
        texto.toUpperCase(),
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.8, color: Eco.tintaSuave),
      );
}

// ---------------------------------------------------------------------------
// Selector segmentado y chips de filtro
// ---------------------------------------------------------------------------

/// Selector tipo píldora (Materiales · Productos · Alimentos).
class SelectorSegmentado<T> extends StatelessWidget {
  const SelectorSegmentado({super.key, required this.opciones, required this.seleccion, required this.alCambiar, required this.titulo});
  final List<T> opciones;
  final T seleccion;
  final ValueChanged<T> alCambiar;
  final String Function(T) titulo;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Eco.menta.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(18)),
        child: Row(
          children: [
            for (final o in opciones)
              Expanded(
                child: GestureDetector(
                  onTap: () => alCambiar(o),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: o == seleccion ? Eco.superficie : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: o == seleccion
                          ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))]
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      titulo(o),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: o == seleccion ? Eco.profundo : Eco.tintaSuave,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// Chip de filtro con menú («Ubicación ⌄»).
class ChipFiltro<T> extends StatelessWidget {
  const ChipFiltro({super.key, required this.texto, required this.activo, required this.opciones, required this.alElegir});
  final String texto;
  final bool activo;
  final List<(T, String)> opciones;
  final ValueChanged<T> alElegir;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
        onSelected: alElegir,
        color: Eco.superficie,
        itemBuilder: (_) => [for (final (valor, etiqueta) in opciones) PopupMenuItem<T>(value: valor, child: Text(etiqueta))],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: activo ? Eco.verde : Eco.superficie,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: activo ? Colors.transparent : Eco.borde),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(texto, style: TextStyle(fontSize: 15, color: activo ? Colors.white : Eco.tinta)),
            const SizedBox(width: 4),
            Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: activo ? Colors.white : Eco.tinta),
          ]),
        ),
      );
}

// ---------------------------------------------------------------------------
// Botones y campos
// ---------------------------------------------------------------------------

/// Botón principal verde (Iniciar sesión, Continuar).
class BotonPrincipal extends StatelessWidget {
  const BotonPrincipal({super.key, required this.texto, required this.alPulsar, this.color = Eco.profundo, this.cargando = false, this.icono});
  final String texto;
  final VoidCallback? alPulsar;
  final Color color;
  final bool cargando;
  final IconData? icono;

  @override
  Widget build(BuildContext context) {
    final habilitado = alPulsar != null && !cargando;
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 4))],
        ),
        child: FilledButton(
          onPressed: habilitado ? alPulsar : null,
          style: FilledButton.styleFrom(
            backgroundColor: color,
            disabledBackgroundColor: color.withValues(alpha: 0.45),
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          child: cargando
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icono != null) ...[Icon(icono, size: 20), const SizedBox(width: 8)],
                  Text(texto),
                ]),
        ),
      ),
    );
  }
}

/// Botón secundario claro con borde.
class BotonSecundario extends StatelessWidget {
  const BotonSecundario({super.key, required this.texto, required this.alPulsar, this.icono, this.color = Eco.profundo});
  final String texto;
  final VoidCallback? alPulsar;
  final IconData? icono;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 54,
        child: OutlinedButton(
          onPressed: alPulsar,
          style: OutlinedButton.styleFrom(
            backgroundColor: Eco.superficie,
            foregroundColor: color,
            side: const BorderSide(color: Eco.borde),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icono != null) ...[Icon(icono, size: 20), const SizedBox(width: 8)],
            Flexible(child: Text(texto, overflow: TextOverflow.ellipsis)),
          ]),
        ),
      );
}

/// Campo con etiqueta arriba e ícono, como en el inicio de sesión.
class CampoEco extends StatelessWidget {
  const CampoEco({super.key, required this.etiqueta, this.icono, required this.child, this.fondo = Eco.campo});
  final String etiqueta;
  final IconData? icono;
  final Widget child;
  final Color fondo;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Eco.tinta)),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: fondo,
              borderRadius: BorderRadius.circular(14),
              border: fondo == Eco.campo ? null : Border.all(color: Eco.borde),
            ),
            child: Row(children: [
              if (icono != null) ...[Icon(icono, color: Eco.tintaSuave), const SizedBox(width: 12)],
              Expanded(child: child),
            ]),
          ),
        ],
      );
}

// ---------------------------------------------------------------------------
// Listas agrupadas (equivalente a List/Form de iOS)
// ---------------------------------------------------------------------------

/// Sección de una lista agrupada: encabezado, tarjeta con filas separadas y pie.
class SeccionLista extends StatelessWidget {
  const SeccionLista({super.key, this.titulo, this.pie, required this.children, this.separar = true});
  final String? titulo;
  final String? pie;
  final List<Widget> children;
  final bool separar;

  @override
  Widget build(BuildContext context) {
    final filas = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0 && separar) filas.add(const Divider(indent: 16));
      filas.add(Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: children[i]));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (titulo != null) Padding(padding: const EdgeInsets.only(left: 16, bottom: 8), child: TituloSeccion(titulo!)),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Eco.superficie,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Eco.borde),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: filas),
          ),
          if (pie != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(pie!, style: const TextStyle(fontSize: 13, color: Eco.tintaSuave)),
            ),
        ],
      ),
    );
  }
}

/// Fila «etiqueta ··· valor» (LabeledContent de iOS).
class FilaDato extends StatelessWidget {
  const FilaDato(this.titulo, {super.key, this.valor, this.trailing, this.colorValor});
  final String titulo;
  final String? valor;
  final Widget? trailing;
  final Color? colorValor;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: Text(titulo, style: const TextStyle(fontSize: 16, color: Eco.tinta))),
          const SizedBox(width: 12),
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: trailing ??
                  Text(valor ?? '',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 16, color: colorValor ?? Eco.tintaSuave)),
            ),
          ),
        ],
      );
}

/// Fila de una cantidad que puede no existir todavía ("—").
class FilaCantidad extends StatelessWidget {
  const FilaCantidad(this.titulo, {super.key, required this.cantidad, required this.unidad, this.destacada = false});
  final String titulo;
  final double? cantidad;
  final Unidad unidad;
  final bool destacada;

  @override
  Widget build(BuildContext context) {
    final c = cantidad;
    return FilaDato(
      titulo,
      trailing: Text(
        c == null ? '—' : conUnidad(c, unidad),
        style: TextStyle(
          fontSize: 16,
          fontFeatures: const [FontFeature.tabularFigures()],
          fontWeight: destacada ? FontWeight.w600 : FontWeight.w400,
          color: c == null ? Eco.tintaSuave : (destacada ? Eco.verde : Eco.tinta),
        ),
      ),
    );
  }
}

/// Texto con ícono a la izquierda (Label de iOS).
class Etiqueta extends StatelessWidget {
  const Etiqueta(this.texto, {super.key, required this.icono, this.color = Eco.tintaSuave, this.tamano = 15, this.peso = FontWeight.w400});
  final String texto;
  final IconData icono;
  final Color color;
  final double tamano;
  final FontWeight peso;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icono, size: tamano + 3, color: color)),
          const SizedBox(width: 8),
          Expanded(child: Text(texto, style: TextStyle(fontSize: tamano, color: color, fontWeight: peso))),
        ],
      );
}

/// Tarjeta de métrica (Estadísticas).
class MetricaCard extends StatelessWidget {
  const MetricaCard({super.key, required this.titulo, required this.valor, required this.icono, this.tono = Tono.exito});
  final String titulo;
  final String valor;
  final IconData icono;
  final Tono tono;

  @override
  Widget build(BuildContext context) => TarjetaEco(
        padding: 16,
        radio: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconoCuadro(icono, color: colorTono(tono), fondo: fondoTono(tono), tamano: 40),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(valor, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Eco.tinta)),
            ),
            const SizedBox(height: 4),
            Text(titulo, maxLines: 2, style: const TextStyle(fontSize: 12, color: Eco.tintaSuave)),
          ],
        ),
      );
}

/// Pantalla o bloque vacío (ContentUnavailableView de iOS).
class VistaVacia extends StatelessWidget {
  const VistaVacia({super.key, required this.titulo, required this.icono, this.descripcion});
  final String titulo;
  final IconData icono;
  final String? descripcion;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
        child: Column(
          children: [
            Icon(icono, size: 48, color: Eco.tintaSuave),
            const SizedBox(height: 12),
            Text(titulo,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Eco.tinta)),
            if (descripcion != null) ...[
              const SizedBox(height: 6),
              Text(descripcion!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Eco.tintaSuave)),
            ],
          ],
        ),
      );
}

// ---------------------------------------------------------------------------
// Diálogos
// ---------------------------------------------------------------------------

/// Alerta estándar para errores de una acción.
Future<void> mostrarError(BuildContext context, Object error) => mostrarAviso(context, 'No se pudo completar', '$error');

Future<void> mostrarAviso(BuildContext context, String titulo, String mensaje, {String boton = 'Aceptar'}) => showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Eco.superficie,
        title: Text(titulo),
        content: Text(mensaje),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(boton))],
      ),
    );

/// Confirmación con acción destructiva.
Future<bool> confirmar(BuildContext context, String titulo, {String? mensaje, required String accion}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: Eco.superficie,
      title: Text(titulo),
      content: mensaje == null ? null : Text(mensaje),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          style: TextButton.styleFrom(foregroundColor: Eco.alerta),
          child: Text(accion),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Ejecuta una acción async y muestra el error si falla. Devuelve true si salió bien.
Future<bool> ejecutarConError(BuildContext context, Future<void> Function() accion) async {
  try {
    await accion();
    return true;
  } catch (e) {
    if (context.mounted) await mostrarError(context, e);
    return false;
  }
}
