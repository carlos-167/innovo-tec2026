// Raíz: pantalla de carga, inicio de sesión o pestañas principales (ContentView + MainTabView).
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/store.dart';
import '../tema/tema.dart';
import 'inicio.dart';
import 'explorar.dart';
import 'login.dart';
import 'operaciones.dart';
import 'perfil.dart';
import 'publicar.dart';

class Raiz extends StatelessWidget {
  const Raiz({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final Widget pantalla;
    if (store.restaurandoSesion) {
      pantalla = const _Carga(key: ValueKey('carga'));
    } else if (store.usuario == null) {
      pantalla = const LoginPantalla(key: ValueKey('login'));
    } else {
      pantalla = PestanasPrincipales(key: ValueKey('tabs-${store.usuario!.id}'));
    }
    return AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: pantalla);
  }
}

class _Carga extends StatelessWidget {
  const _Carga({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: Eco.profundo,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            LogoMarca(tamano: 64),
            SizedBox(height: 16),
            CircularProgressIndicator(color: Colors.white),
          ]),
        ),
      );
}

enum Pestana { inicio, explorar, publicar, operaciones, perfil }

class PestanasPrincipales extends StatefulWidget {
  const PestanasPrincipales({super.key});

  @override
  State<PestanasPrincipales> createState() => _PestanasPrincipalesState();
}

class _PestanasPrincipalesState extends State<PestanasPrincipales> {
  Pestana _actual = Pestana.inicio;

  void _irA(Pestana p) => setState(() => _actual = p);

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final pendientes = store.solicitudesPorResponder.length + store.entregasPorConfirmar.length;
    return PopScope(
      // El botón «atrás» de Android regresa a Inicio antes de salir.
      canPop: _actual == Pestana.inicio,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _irA(Pestana.inicio);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _actual.index,
          children: [
            InicioPantalla(irA: _irA),
            const ExplorarPantalla(),
            const PublicarPantalla(),
            const OperacionesPantalla(),
            PerfilPantalla(irA: _irA),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _actual.index,
          onDestinationSelected: (i) => _irA(Pestana.values[i]),
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Inicio'),
            const NavigationDestination(icon: Icon(Icons.search_rounded), label: 'Explorar'),
            const NavigationDestination(
                icon: Icon(Icons.add_circle_outline_rounded), selectedIcon: Icon(Icons.add_circle_rounded), label: 'Publicar'),
            NavigationDestination(
              icon: Badge(isLabelVisible: pendientes > 0, label: Text('$pendientes'), child: const Icon(Icons.swap_horiz_rounded)),
              label: 'Operaciones',
            ),
            const NavigationDestination(
                icon: Icon(Icons.account_circle_outlined), selectedIcon: Icon(Icons.account_circle), label: 'Perfil'),
          ],
        ),
      ),
    );
  }
}
