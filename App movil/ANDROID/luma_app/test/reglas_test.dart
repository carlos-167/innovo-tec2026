import 'package:flutter_test/flutter_test.dart';
import 'package:luma_app/core/dominio.dart';
import 'package:luma_app/core/formato.dart';
import 'package:luma_app/core/mapeo.dart';
import 'package:luma_app/core/modelos.dart';

void main() {
  test('V = Q × P y comisión con redondeo a centavos', () {
    expect(Comisiones.valorComercial(950, 5), 4750);
    expect(Comisiones.comision(4750, 5), 237.5);
    expect(redondear(0.125), 0.13);
  });

  test('solo kg y t se suman como peso', () {
    expect(Unidad.ton.factorKg, 1000);
    expect(Unidad.pza.factorKg, isNull);
  });

  test('la API usa "lt" para litros y "pendiente" para revisión', () {
    expect(Mapeo.unidad('lt'), Unidad.l);
    expect(Mapeo.codigoUnidad(Unidad.l), 'lt');
    expect(Mapeo.estadoPublicacion('pendiente'), EstadoPublicacion.pendienteRevision);
  });

  test('números escritos por la persona', () {
    expect(leerNumero('1,250.5'), 1250.5);
    expect(leerNumero('12,5'), 12.5);
    expect(textoApi(370), '370');
    expect(textoApi(8.5), '8.5');
  });

  test('un alimento con caducidad pasada se trata como vencido', () {
    final ayer = DateTime.now().subtract(const Duration(days: 1));
    final a = NuevoAlimento()
      ..nombre = 'Pan'
      ..categoria = 'Panadería'
      ..cantidad = 3
      ..conservacion = Conservacion.ambiente
      ..fechaCaducidad = ayer;
    expect(a.validar()[CampoAlimento.fechas], contains('vencido'));
  });
}
