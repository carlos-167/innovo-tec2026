import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'config.dart';

/// Errores de la API con un mensaje listo para mostrar.
class ErrorApi implements Exception {
  const ErrorApi(this.mensaje, {this.noAutorizado = false});
  final String mensaje;
  final bool noAutorizado;

  static const sinConexion = ErrorApi(
      'No se pudo conectar con el servidor. Revisa tu conexión; si el servidor estuvo inactivo, tarda hasta un minuto en despertar.');
  static const sesionVencida = ErrorApi('Tu sesión expiró. Vuelve a iniciar sesión.', noAutorizado: true);
  static const respuestaInvalida = ErrorApi('El servidor respondió algo inesperado.');

  @override
  String toString() => mensaje;
}

/// Token en el almacenamiento seguro del teléfono (Keystore de Android).
class AlmacenToken {
  static const _clave = 'luma.api.token';
  static const _almacen = FlutterSecureStorage();

  static Future<String?> leer() => _almacen.read(key: _clave);
  static Future<void> guardar(String token) => _almacen.write(key: _clave, value: token);
  static Future<void> borrar() => _almacen.delete(key: _clave);
}

/// Cliente HTTP de la API de Django REST Framework (`/api/v1/`).
class ClienteApi {
  ClienteApi({http.Client? cliente}) : _http = cliente ?? http.Client();

  final http.Client _http;
  String? token;

  static const _tiempo = Duration(seconds: 60); // Render gratuito tarda en despertar.

  Uri _uri(String ruta, [Map<String, String> consulta = const {}]) {
    final base = Uri.parse(ConfiguracionApi.urlBase).resolve(ruta);
    return consulta.isEmpty ? base : base.replace(queryParameters: {...base.queryParameters, ...consulta});
  }

  Map<String, String> _encabezados([Map<String, String> extra = const {}]) => {
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Token $token',
        ...extra,
      };

  Future<dynamic> get(String ruta, {Map<String, String> consulta = const {}}) =>
      _enviar(() => _http.get(_uri(ruta, consulta), headers: _encabezados()));

  Future<dynamic> post(String ruta, {Map<String, dynamic> cuerpo = const {}, Map<String, String> encabezados = const {}}) =>
      _enviar(() => _http.post(
            _uri(ruta),
            headers: _encabezados({'Content-Type': 'application/json', ...encabezados}),
            body: jsonEncode(cuerpo),
          ));

  /// POST cuyo resultado no se usa.
  Future<void> ejecutar(String ruta, {Map<String, dynamic> cuerpo = const {}}) async {
    await post(ruta, cuerpo: cuerpo);
  }

  /// Recorre todas las páginas de una lista paginada (máximo 20).
  Future<List<Map<String, dynamic>>> todas(String ruta, {Map<String, String> consulta = const {}}) async {
    final resultados = <Map<String, dynamic>>[];
    dynamic pagina = await get(ruta, consulta: consulta);
    var vueltas = 0;
    while (true) {
      if (pagina is List) {
        resultados.addAll(pagina.cast<Map<String, dynamic>>());
        break;
      }
      if (pagina is! Map) throw ErrorApi.respuestaInvalida;
      resultados.addAll(((pagina['results'] as List?) ?? const []).cast<Map<String, dynamic>>());
      final siguiente = pagina['next'] as String?;
      vueltas++;
      if (siguiente == null || vueltas >= 20) break;
      pagina = await _enviar(() => _http.get(Uri.parse(siguiente), headers: _encabezados()));
    }
    return resultados;
  }

  /// POST multipart: campos de texto y, opcionalmente, una imagen JPEG.
  Future<dynamic> subir(String ruta, {Map<String, String> campos = const {}, List<int>? imagen, String nombreCampo = 'foto'}) {
    return _enviar(() async {
      final req = http.MultipartRequest('POST', _uri(ruta))
        ..headers.addAll(_encabezados())
        ..fields.addAll(campos);
      if (imagen != null) {
        req.files.add(http.MultipartFile.fromBytes(nombreCampo, imagen, filename: 'foto.jpg'));
      }
      return http.Response.fromStream(await _http.send(req));
    });
  }

  Future<dynamic> _enviar(Future<http.Response> Function() peticion) async {
    final http.Response r;
    try {
      r = await peticion().timeout(_tiempo);
    } on SocketException {
      throw ErrorApi.sinConexion;
    } on TimeoutException {
      throw ErrorApi.sinConexion;
    } on http.ClientException {
      throw ErrorApi.sinConexion;
    }

    final texto = utf8.decode(r.bodyBytes);
    dynamic datos;
    if (texto.isNotEmpty) {
      try {
        datos = jsonDecode(texto);
      } catch (_) {
        datos = null;
      }
    }

    if (r.statusCode >= 200 && r.statusCode < 300) return datos;
    if (r.statusCode == 401) throw ErrorApi.sesionVencida;
    final mensaje = _mensajeDeError(datos);
    if (kDebugMode) debugPrint('[API] ${r.request?.url} → ${r.statusCode}: ${mensaje ?? texto}');
    if (r.statusCode < 500 || mensaje != null) {
      throw ErrorApi(mensaje ?? 'No se pudo completar la acción (${r.statusCode}).');
    }
    throw ErrorApi('El servidor tuvo un problema (${r.statusCode}). Intenta de nuevo.');
  }

  /// Convierte {"detalle": "..."} o {"campo": ["..."]} en texto legible.
  static String? _mensajeDeError(dynamic datos) {
    if (datos is! Map) return null;
    final detalle = datos['detalle'] ?? datos['detail'];
    if (detalle is String) return detalle;
    final claves = datos.keys.map((k) => k.toString()).toList()..sort();
    final partes = <String>[];
    for (final clave in claves) {
      final valor = datos[clave];
      final texto = valor is List ? valor.join(' ') : (valor is String ? valor : null);
      if (texto == null) continue;
      partes.add(clave == 'non_field_errors' ? texto : '$clave: $texto');
    }
    return partes.isEmpty ? null : partes.join('\n');
  }
}
