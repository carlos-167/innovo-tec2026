// Inicio de sesión: encabezado verde con la marca y tarjeta clara con el formulario.
// Igual que en la web: nombre de usuario y contraseña.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';
import '../core/store.dart';
import '../tema/tema.dart';

class LoginPantalla extends StatefulWidget {
  const LoginPantalla({super.key});

  @override
  State<LoginPantalla> createState() => _LoginPantallaState();
}

class _LoginPantallaState extends State<LoginPantalla> {
  final _usuario = TextEditingController();
  final _contrasena = TextEditingController();
  final _focoContrasena = FocusNode();
  bool _mostrar = false;
  bool _recordarme = true;
  bool _enviando = false;

  bool get _valido => _usuario.text.trim().isNotEmpty && _contrasena.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        _recordarme = p.getBool('login.recordarme') ?? true;
        if (_usuario.text.isEmpty) _usuario.text = p.getString('login.usuario') ?? '';
      });
    });
    _usuario.addListener(() => setState(() {}));
    _contrasena.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _usuario.dispose();
    _contrasena.dispose();
    _focoContrasena.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (!_valido || _enviando) return;
    FocusScope.of(context).unfocus();
    setState(() => _enviando = true);
    final store = context.read<AppStore>();
    try {
      await store.iniciarSesion(_usuario.text.trim(), _contrasena.text);
      final p = await SharedPreferences.getInstance();
      await p.setBool('login.recordarme', _recordarme);
      await p.setString('login.usuario', _recordarme ? _usuario.text.trim() : '');
    } catch (e) {
      if (mounted) await mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Eco.fondo,
        body: Stack(
          children: [
            Container(height: 340, color: Eco.profundo),
            SafeArea(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    _encabezado(),
                    Transform.translate(
                      offset: const Offset(0, -28),
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _tarjeta()),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 24),
                      child: Text(Marca.pie, style: TextStyle(fontSize: 12, color: Eco.tintaSuave)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  Widget _encabezado() => SizedBox(
        width: double.infinity,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          alignment: Alignment.center,
          children: [
            // Círculos decorativos del mockup
            Positioned(right: -110, top: -100, child: _circulo(260)),
            Positioned(left: -120, bottom: -40, child: _circulo(180)),
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 36, 32, 64),
              child: Column(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.eco, color: Eco.menta, size: 28),
                    SizedBox(width: 10),
                    Text(Marca.nombre, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Colors.white)),
                  ]),
                ),
                const SizedBox(height: 18),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 18, height: 3, decoration: _capsula(Eco.menta)),
                  const SizedBox(width: 6),
                  Container(width: 8, height: 3, decoration: _capsula(Eco.naranja)),
                ]),
                const SizedBox(height: 18),
                Text(Marca.lema,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.85))),
              ]),
            ),
          ],
        ),
      );

  static BoxDecoration _capsula(Color c) => BoxDecoration(color: c, borderRadius: BorderRadius.circular(2));

  Widget _circulo(double d) => Container(
        width: d,
        height: d,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: 0.06))),
      );

  Widget _tarjeta() => Container(
        decoration: BoxDecoration(
          color: Eco.superficie,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Eco.borde),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Center(
                child: Column(children: [
                  Text('Bienvenido a ${Marca.nombre}',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Eco.tinta)),
                  SizedBox(height: 6),
                  Text('Accede a tu cuenta para continuar', style: TextStyle(fontSize: 15, color: Eco.tintaSuave)),
                ]),
              ),
              const SizedBox(height: 22),
              CampoEco(
                etiqueta: 'Usuario',
                icono: Icons.person_outline,
                child: TextField(
                  controller: _usuario,
                  autofillHints: const [AutofillHints.username],
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _focoContrasena.requestFocus(),
                  decoration: const InputDecoration(hintText: 'Tu nombre de usuario'),
                ),
              ),
              const SizedBox(height: 18),
              CampoEco(
                etiqueta: 'Contraseña',
                icono: Icons.lock_outline,
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _contrasena,
                      focusNode: _focoContrasena,
                      obscureText: !_mostrar,
                      autofillHints: const [AutofillHints.password],
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.go,
                      onSubmitted: (_) => _entrar(),
                      decoration: const InputDecoration(hintText: 'Contraseña'),
                    ),
                  ),
                  IconButton(
                    tooltip: _mostrar ? 'Ocultar contraseña' : 'Mostrar contraseña',
                    onPressed: () => setState(() => _mostrar = !_mostrar),
                    icon: Icon(_mostrar ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: Eco.tintaSuave),
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              Row(children: [
                GestureDetector(
                  onTap: () => setState(() => _recordarme = !_recordarme),
                  child: Row(children: [
                    Icon(_recordarme ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                        color: _recordarme ? Eco.verde : Eco.borde),
                    const SizedBox(width: 8),
                    const Text('Recordarme', style: TextStyle(fontSize: 15, color: Eco.tintaSuave)),
                  ]),
                ),
                const Spacer(),
                Flexible(
                  child: TextButton(
                    onPressed: () => mostrarAviso(context, 'Próximamente',
                        'La recuperación de contraseña se hará desde la web de ${Marca.nombre}.', boton: 'Entendido'),
                    style: TextButton.styleFrom(foregroundColor: Eco.tinta, padding: EdgeInsets.zero),
                    child: const Text('¿Olvidaste tu contraseña?',
                        textAlign: TextAlign.right, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ),
              ]),
              const SizedBox(height: 18),
              BotonPrincipal(texto: 'Iniciar sesión', cargando: _enviando, alPulsar: _valido ? _entrar : null),
            ]),
          ),
          Container(
            width: double.infinity,
            color: Eco.campo.withValues(alpha: 0.6),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Text('¿No tienes una cuenta?', style: TextStyle(fontSize: 15, color: Eco.tintaSuave)),
              TextButton(
                onPressed: () => mostrarAviso(context, 'Próximamente',
                    'Las empresas solicitan acceso desde la web; los particulares podrán registrarse aquí al conectar la API.',
                    boton: 'Entendido'),
                style: TextButton.styleFrom(foregroundColor: Eco.tinta),
                child: const Text('Solicitar acceso', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ]),
      );
}
