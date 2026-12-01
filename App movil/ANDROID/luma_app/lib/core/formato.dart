import 'package:intl/intl.dart';

import 'modelos.dart';

/// Formatos en español de México, iguales a los de la app de iOS.
const _locale = 'es_MX';

/// Redondeo a [escala] decimales, mitad hacia arriba (como ROUND_HALF_UP de Django).
double redondear(double valor, [int escala = 2]) {
  final factor = _potencia10(escala);
  return (valor * factor).round() / factor;
}

double _potencia10(int n) {
  var r = 1.0;
  for (var i = 0; i < n; i++) {
    r *= 10;
  }
  return r;
}

/// "$3,145.00"
String mxn(double valor) => NumberFormat.currency(locale: _locale, symbol: r'$', decimalDigits: 2).format(valor);

/// "1,000", "12.5" (hasta 3 decimales).
String numero(double valor) {
  final f = NumberFormat.decimalPattern(_locale)
    ..minimumFractionDigits = 0
    ..maximumFractionDigits = 3;
  return f.format(valor);
}

/// "370 kg"
String conUnidad(double valor, Unidad unidad) => '${numero(valor)} ${unidad.simbolo}';

/// "5 %"
String porcentaje(double valor) => '${numero(valor)} %';

/// "1 dic 2026"
String fechaCorta(DateTime f) => DateFormat('d MMM y', _locale).format(f.toLocal());

/// "1 de diciembre de 2026"
String fechaLarga(DateTime f) => DateFormat("d 'de' MMMM 'de' y", _locale).format(f.toLocal());

/// "1 dic 2026, 14:30"
String fechaHora(DateTime f) => DateFormat('d MMM y, HH:mm', _locale).format(f.toLocal());

/// "martes, 1 de diciembre"
String fechaSaludo(DateTime f) => DateFormat("EEEE, d 'de' MMMM", _locale).format(f);

/// "hace 3 horas", "ayer", "hace 2 días".
String fechaRelativa(DateTime f) {
  final d = DateTime.now().difference(f);
  if (d.inMinutes < 1) return 'ahora';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  if (d.inHours < 24) return d.inHours == 1 ? 'hace 1 hora' : 'hace ${d.inHours} horas';
  if (d.inDays == 1) return 'ayer';
  if (d.inDays < 30) return 'hace ${d.inDays} días';
  return fechaCorta(f);
}

/// Texto con punto decimal para la API ("370", "8.5").
String textoApi(double valor) {
  final r = redondear(valor, 3);
  if (r == r.roundToDouble()) return r.toInt().toString();
  return r.toString();
}

/// Lee números escritos por la persona ("1,250.5" o "1250,5").
double? leerNumero(String texto) {
  var t = texto.trim().replaceAll(' ', '');
  if (t.isEmpty) return null;
  if (t.contains(',') && t.contains('.')) {
    t = t.replaceAll(',', '');
  } else if (t.contains(',')) {
    t = t.replaceAll(',', '.');
  }
  return double.tryParse(t);
}
