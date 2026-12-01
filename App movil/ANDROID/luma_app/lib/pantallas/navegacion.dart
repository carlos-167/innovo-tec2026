// Navegación: equivalente a `Ruta` en iOS. Las pantallas de detalle reciben un id
// y leen el dato vigente del store, así siempre muestran el estado actual.
import 'package:flutter/material.dart';

import 'alimento_detalle.dart';
import 'estadisticas.dart';
import 'notificaciones.dart';
import 'operacion_detalle.dart';
import 'publicacion_detalle.dart';

Future<T?> _ir<T>(BuildContext context, Widget pantalla) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => pantalla));

void abrirPublicacion(BuildContext context, int id) => _ir(context, PublicacionDetallePantalla(publicacionId: id));
void abrirOperacion(BuildContext context, int id) => _ir(context, OperacionDetallePantalla(operacionId: id));
void abrirAlimento(BuildContext context, int id) => _ir(context, AlimentoDetallePantalla(alimentoId: id));
void abrirEstadisticas(BuildContext context) => _ir(context, const EstadisticasPantalla());
void abrirNotificaciones(BuildContext context) => _ir(context, const NotificacionesPantalla());

/// Formularios a pantalla completa (las «hojas» de iOS).
Future<T?> abrirHoja<T>(BuildContext context, Widget hoja) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => hoja, fullscreenDialog: true));
