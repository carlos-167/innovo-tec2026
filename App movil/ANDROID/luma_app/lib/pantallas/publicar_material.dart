// Publicar material. Con una foto (cámara o galería) la IA reconoce el material y llena el formulario.
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/formato.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'formulario.dart';

class PublicarMaterialHoja extends StatefulWidget {
  const PublicarMaterialHoja({super.key});

  @override
  State<PublicarMaterialHoja> createState() => _PublicarMaterialHojaState();
}

class _PublicarMaterialHojaState extends State<PublicarMaterialHoja> {
  final _b = NuevaPublicacion();
  final _titulo = TextEditingController();
  final _descripcion = TextEditingController();
  final _cantidad = TextEditingController();
  final _precio = TextEditingController();
  final _municipio = TextEditingController();
  final _estado = TextEditingController();

  bool _enviando = false;
  bool _intentoEnviar = false;

  // Foto y detección con IA
  Uint8List? _foto;
  bool _detectando = false;
  DeteccionMaterial? _deteccion;
  String? _avisoIA;

  @override
  void dispose() {
    for (final c in [_titulo, _descripcion, _cantidad, _precio, _municipio, _estado]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Copia los campos de texto al borrador.
  NuevaPublicacion _borrador() => _b
    ..titulo = _titulo.text
    ..descripcion = _descripcion.text
    ..cantidad = leerNumero(_cantidad.text) ?? 0
    ..precioUnitario = leerNumero(_precio.text) ?? 0
    ..municipio = _municipio.text.trim()
    ..estadoEntidad = _estado.text.trim()
    ..foto = _foto;

  Future<void> _guardar() async {
    setState(() => _intentoEnviar = true);
    if (_borrador().validar().isNotEmpty) return;
    setState(() => _enviando = true);
    final store = context.read<AppStore>();
    final ok = await ejecutarConError(context, () => store.crearPublicacion(_borrador()));
    if (!mounted) return;
    setState(() => _enviando = false);
    if (ok) Navigator.pop(context);
  }

  void _elegirMaterial(int id, List<MaterialCatalogo> materiales) {
    setState(() {
      _b.materialId = id;
      final m = materiales.where((m) => m.id == id).firstOrNull;
      if (m != null) _b.unidad = m.unidad;
    });
  }

  // --- Foto + IA ---

  Future<void> _tomarFoto(ImageSource origen) async {
    try {
      final archivo = await ImagePicker().pickImage(source: origen, maxWidth: 1280, maxHeight: 1280, imageQuality: 80);
      if (archivo == null) return;
      final bytes = await archivo.readAsBytes();
      await _procesar(bytes);
    } catch (e) {
      setState(() => _avisoIA = 'No se pudo abrir la ${origen == ImageSource.camera ? 'cámara' : 'galería'}.');
    }
  }

  Future<void> _procesar(Uint8List jpeg) async {
    final store = context.read<AppStore>();
    setState(() {
      _foto = jpeg;
      _deteccion = null;
      _avisoIA = null;
      _detectando = true;
    });
    try {
      final d = await store.detectarMaterial(jpeg);
      if (!mounted) return;
      _aplicar(d, store.materiales);
      setState(() => _deteccion = d);
    } catch (e) {
      if (kDebugMode) debugPrint('[IA] Detección por foto falló: $e');
      if (mounted) setState(() => _avisoIA = '$e Puedes llenar el formulario manualmente; la foto se conserva.');
    } finally {
      if (mounted) setState(() => _detectando = false);
    }
  }

  /// Llena el formulario sin pisar lo que la persona ya escribió.
  void _aplicar(DeteccionMaterial d, List<MaterialCatalogo> materiales) {
    final id = d.materialId;
    if (id != null && materiales.any((m) => m.id == id)) {
      _elegirMaterial(id, materiales);
      if (d.unidad != null) _b.unidad = d.unidad!;
    }
    if (_titulo.text.trim().isEmpty) _titulo.text = d.titulo;
    if (_descripcion.text.trim().isEmpty) _descripcion.text = d.descripcion;
    if (d.estadoFisico != null) _b.estadoFisico = d.estadoFisico!;
  }

  @override
  Widget build(BuildContext context) {
    final materiales = context.watch<AppStore>().materiales;
    final errores = _intentoEnviar ? _borrador().validar() : const <String>[];

    return HojaFormulario(
      titulo: 'Publicar material',
      accion: 'Enviar',
      enviando: _enviando,
      alConfirmar: _detectando ? null : _guardar,
      children: [
        _seccionFoto(),
        SeccionLista(titulo: 'Qué ofreces', children: [
          FilaSelector<int>(
            etiqueta: 'Material',
            valor: _b.materialId,
            opciones: [for (final m in materiales) (m.id, '${m.nombre} · ${m.categoria}')],
            alElegir: (id) => _elegirMaterial(id, materiales),
          ),
          CampoTexto(controlador: _titulo, pista: 'Título, p. ej. «500 kg de cartón limpio»'),
          CampoTexto(controlador: _descripcion, pista: 'Descripción (opcional)', lineas: 5),
          FilaSelector<EstadoFisico>(
            etiqueta: 'Estado físico',
            valor: _b.estadoFisico,
            opciones: [for (final e in EstadoFisico.values) (e, e.etiqueta)],
            alElegir: (e) => setState(() => _b.estadoFisico = e),
          ),
        ]),
        SeccionLista(titulo: 'Cantidad y precio', children: [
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
          SegmentosFormulario<Modalidad>(
            opciones: [for (final m in Modalidad.values) (m, m.etiqueta)],
            valor: _b.modalidad,
            alCambiar: (m) => setState(() => _b.modalidad = m),
          ),
          if (_b.modalidad == Modalidad.venta)
            CampoNumero(etiqueta: 'Precio por ${_b.unidad.simbolo}', controlador: _precio, pista: r'$0.00'),
        ]),
        SeccionLista(titulo: 'Recolección y ubicación', children: [
          FilaSelector<Recoleccion>(
            etiqueta: 'Recolección',
            valor: _b.recoleccion,
            opciones: [for (final r in Recoleccion.values) (r, r.etiqueta)],
            alElegir: (r) => setState(() => _b.recoleccion = r),
          ),
          FilaSelector<Frecuencia>(
            etiqueta: 'Frecuencia',
            valor: _b.frecuencia,
            opciones: [for (final f in Frecuencia.values) (f, f.etiqueta)],
            alElegir: (f) => setState(() => _b.frecuencia = f),
          ),
          CampoTexto(controlador: _municipio, pista: 'Municipio'),
          CampoTexto(controlador: _estado, pista: 'Estado'),
        ]),
        if (errores.isNotEmpty) SeccionLista(children: [for (final e in errores) MensajeCampo(e)]),
        SeccionLista(
          pie: 'Al enviar, la publicación pasa a revisión y aparece en Explorar cuando se aprueba.',
          children: [
            InkWell(
              onTap: _enviando || _detectando ? null : _guardar,
              child: const Text('Guardar borrador', style: TextStyle(fontSize: 16, color: Eco.verde)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _seccionFoto() {
    final foto = _foto;
    final d = _deteccion;
    return SeccionLista(
      titulo: 'Foto del material',
      pie: 'Toma o elige una foto y la IA elegirá el material y su categoría, y sugerirá título y descripción. '
          'Revisa los datos antes de enviar.',
      children: [
        if (foto != null)
          Stack(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.memory(foto, height: 190, width: double.infinity, fit: BoxFit.cover),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton.filled(
                tooltip: 'Quitar foto',
                style: IconButton.styleFrom(backgroundColor: Colors.black.withValues(alpha: 0.45)),
                onPressed: () => setState(() {
                  _foto = null;
                  _deteccion = null;
                  _avisoIA = null;
                }),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ]),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _detectando ? null : () => _tomarFoto(ImageSource.camera),
              style: OutlinedButton.styleFrom(foregroundColor: Eco.verde, side: const BorderSide(color: Eco.borde)),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Tomar foto'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _detectando ? null : () => _tomarFoto(ImageSource.gallery),
              style: OutlinedButton.styleFrom(foregroundColor: Eco.verde, side: const BorderSide(color: Eco.borde)),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Galería'),
            ),
          ),
        ]),
        if (_detectando)
          const Row(children: [
            SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4)),
            SizedBox(width: 10),
            Expanded(child: Text('La IA está reconociendo el material…', style: TextStyle(color: Eco.tintaSuave))),
          ])
        else if (d != null)
          _resultadoIA(d)
        else if (_avisoIA != null)
          Etiqueta(_avisoIA!, icono: Icons.warning_amber_rounded, color: Eco.naranja),
      ],
    );
  }

  Widget _resultadoIA(DeteccionMaterial d) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (d.materialId != null) ...[
          Etiqueta('${d.material} · ${d.categoria}',
              icono: Icons.auto_awesome_rounded, color: Eco.verde, peso: FontWeight.w600, tamano: 16),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.only(left: 27),
            child: Text('Confianza ${d.confianza}', style: const TextStyle(fontSize: 12, color: Eco.tintaSuave)),
          ),
        ] else ...[
          Etiqueta(
            'No encontré un material del catálogo que coincida'
            '${d.categoriaSugerida.isEmpty ? '.' : ' (parece ${d.categoriaSugerida}).'}',
            icono: Icons.help_outline_rounded,
            color: Eco.naranja,
          ),
          const Padding(
            padding: EdgeInsets.only(left: 27),
            child: Text('Elige el material manualmente.', style: TextStyle(fontSize: 12, color: Eco.tintaSuave)),
          ),
        ],
        if (d.queSeVe.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(d.queSeVe, style: const TextStyle(fontSize: 15, color: Eco.tintaSuave)),
        ],
      ]);
}
