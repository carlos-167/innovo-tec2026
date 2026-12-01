import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma_app/core/modelos.dart';
import 'package:luma_app/tema/tema.dart';

void main() {
  testWidgets('la etiqueta de estado se muestra en mayúsculas', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: temaEco(), home: const Scaffold(body: StatusBadge('programada', tono: Tono.info))));
    expect(find.text('PROGRAMADA'), findsOneWidget);
  });
}
