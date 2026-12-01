// Perfil: tarjeta del usuario, empresa asociada, actividad y configuración.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/config.dart';
import '../core/modelos.dart';
import '../core/store.dart';
import '../tema/tema.dart';
import 'navegacion.dart';
import 'raiz.dart';

class PerfilPantalla extends StatelessWidget {
  const PerfilPantalla({super.key, required this.irA});
  final ValueChanged<Pestana> irA;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final usuario = store.usuario;
    final sinLeer = store.notificacionesSinLeer;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const EncabezadoEco(titulo: 'Perfil'),
          const SizedBox(height: 20),
          if (usuario != null) ...[
            _tarjetaUsuario(usuario),
            if (usuario.empresa != null) ...[const SizedBox(height: 20), _filaEmpresa(usuario.empresa!)],
            const SizedBox(height: 26),
            const TituloSeccion('Mi actividad'),
            const SizedBox(height: 12),
            _Menu(filas: [
              _FilaMenu(
                  icono: Icons.bar_chart_rounded,
                  titulo: 'Estadísticas personales',
                  detalle: 'Impacto, recursos y comisiones',
                  alPulsar: () => abrirEstadisticas(context)),
              _FilaMenu(
                  icono: Icons.inventory_2_outlined,
                  titulo: 'Mis publicaciones',
                  detalle: '${store.misPublicaciones.length} publicaciones',
                  alPulsar: () => irA(Pestana.publicar)),
            ]),
            const SizedBox(height: 26),
            const TituloSeccion('Configuración'),
            const SizedBox(height: 12),
            _Menu(filas: [
              _FilaMenu(
                  icono: Icons.notifications_none_rounded,
                  titulo: 'Notificaciones',
                  detalle: sinLeer > 0 ? '$sinLeer sin leer' : 'Alertas y recordatorios',
                  alPulsar: () => abrirNotificaciones(context)),
              _FilaMenu(
                  icono: Icons.help_outline_rounded,
                  titulo: 'Ayuda y soporte',
                  detalle: 'Centro de ayuda y contacto',
                  alPulsar: () => mostrarAviso(context, 'Próximamente', 'Escríbenos a soporte desde la web de ${Marca.nombre}.',
                      boton: 'Entendido')),
              _FilaMenu(
                icono: Icons.logout_rounded,
                titulo: 'Cerrar sesión',
                detalle: 'Cambiar de cuenta',
                color: Eco.alerta,
                alPulsar: () async {
                  if (await confirmar(context, '¿Cerrar sesión?', accion: 'Cerrar sesión')) store.cerrarSesion();
                },
              ),
            ]),
            const SizedBox(height: 18),
            const Center(child: Text(Marca.pie, style: TextStyle(fontSize: 12, color: Eco.tintaSuave))),
          ],
        ],
      ),
    );
  }

  static String _iniciales(String nombre) =>
      nombre.split(' ').where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();

  Widget _tarjetaUsuario(Usuario u) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: Eco.profundo, borderRadius: BorderRadius.circular(26)),
        child: Row(children: [
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Eco.menta, borderRadius: BorderRadius.circular(20)),
            child: Text(_iniciales(u.nombre),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Eco.profundo)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(u.nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.white)),
              const SizedBox(height: 6),
              Text(u.roles.map((r) => r.nombre).join(' y '),
                  maxLines: 2, style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.75))),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999)),
                child: Text(u.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
              ),
            ]),
          ),
        ]),
      );

  Widget _filaEmpresa(Empresa e) => TarjetaEco(
        child: Row(children: [
          const Icon(Icons.apartment_rounded, color: Eco.tinta),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.nombreComercial, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Eco.tinta)),
              const SizedBox(height: 4),
              Text('Empresa asociada · ${e.municipio}, ${e.estado}', style: const TextStyle(fontSize: 13, color: Eco.tintaSuave)),
            ]),
          ),
          StatusBadge.de(e.verificacion),
        ]),
      );
}

class _Menu extends StatelessWidget {
  const _Menu({required this.filas});
  final List<Widget> filas;

  @override
  Widget build(BuildContext context) => Material(
        color: Eco.superficie,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: Eco.borde)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < filas.length; i++) ...[if (i > 0) const Divider(), filas[i]],
        ]),
      );
}

class _FilaMenu extends StatelessWidget {
  const _FilaMenu({required this.icono, required this.titulo, required this.detalle, required this.alPulsar, this.color = Eco.verde});
  final IconData icono;
  final String titulo;
  final String detalle;
  final VoidCallback alPulsar;
  final Color color;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: alPulsar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(children: [
            SizedBox(width: 28, child: Icon(icono, color: color)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo,
                    style: TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w600, color: color == Eco.alerta ? color : Eco.tinta)),
                const SizedBox(height: 3),
                Text(detalle, style: const TextStyle(fontSize: 13, color: Eco.tintaSuave)),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: Eco.verde),
          ]),
        ),
      );
}
