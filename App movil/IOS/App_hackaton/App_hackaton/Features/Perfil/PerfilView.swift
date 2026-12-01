//
//  PerfilView.swift
//  LÜMA (EcoCircular)
//
//  Tarjeta de perfil, empresa asociada, actividad y configuración.
//

import SwiftUI

struct PerfilView: View {
    @Environment(AppStore.self) private var store
    /// Cambia de pestaña (Mis publicaciones viven en Publicar).
    var irA: (MainTabView.Pestana) -> Void = { _ in }
    @State private var confirmandoSalida = false
    @State private var aviso: String?
    @State private var mostrandoMembresia = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                EncabezadoEco(titulo: "Perfil")
                if let usuario = store.usuario {
                    tarjetaUsuario(usuario)
                    if let empresa = usuario.empresa {
                        filaEmpresa(empresa)
                    }

                    Text("Mi actividad").estiloSeccion().padding(.top, 6)
                    VStack(spacing: 0) {
                        NavigationLink(value: Ruta.estadisticas) {
                            FilaMenu(icono: "chart.bar", titulo: "Estadísticas personales", detalle: "Impacto, recursos y operaciones")
                        }
                        Divider().overlay(Color.ecoBorde)
                        Button { irAPublicar() } label: {
                            FilaMenu(icono: "shippingbox", titulo: "Mis publicaciones",
                                     detalle: "\(store.misPublicaciones.count) publicaciones")
                        }
                        Divider().overlay(Color.ecoBorde)
                        Button { aviso = "Las facturas (CFDI) se consultan en la web mientras se conecta la API." } label: {
                            FilaMenu(icono: "doc.text", titulo: "Facturas", detalle: "XML, PDF y estados")
                        }
                    }
                    .buttonStyle(.plain)
                    .background(Color.ecoSuperficie, in: .rect(cornerRadius: 22))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.ecoBorde))

                    Text("Configuración").estiloSeccion().padding(.top, 6)
                    VStack(spacing: 0) {
                        if let m = usuario.membresia, m.requerida {
                            Button { mostrandoMembresia = true } label: {
                                if m.activa {
                                    FilaMenu(icono: "checkmark.seal", titulo: "Membresía mensual",
                                             detalle: m.vigenteHasta.map { "Activa hasta el \($0.formatted(date: .abbreviated, time: .omitted)) · \(m.diasRestantes) días" } ?? "Activa")
                                } else {
                                    FilaMenu(icono: "gift", titulo: "Plan gratuito",
                                             detalle: m.pendiente != nil ? "Pago en revisión" : "Activa la membresía", color: .ecoNaranja)
                                }
                            }
                            Divider().overlay(Color.ecoBorde)
                        }
                        NavigationLink(value: Ruta.centros) {
                            FilaMenu(icono: "map", titulo: "Centros de acopio", detalle: "Mapa de Hidalgo y CDMX")
                        }
                        Divider().overlay(Color.ecoBorde)
                        NavigationLink(value: Ruta.notificaciones) {
                            FilaMenu(icono: "bell", titulo: "Notificaciones",
                                     detalle: store.notificacionesSinLeer > 0 ? "\(store.notificacionesSinLeer) sin leer" : "Alertas y recordatorios")
                        }
                        Divider().overlay(Color.ecoBorde)
                        Button { aviso = "Escríbenos a soporte desde la web de \(Marca.nombre)." } label: {
                            FilaMenu(icono: "questionmark.circle", titulo: "Ayuda y soporte", detalle: "Centro de ayuda y contacto")
                        }
                        Divider().overlay(Color.ecoBorde)
                        Button { confirmandoSalida = true } label: {
                            FilaMenu(icono: "rectangle.portrait.and.arrow.right", titulo: "Cerrar sesión",
                                     detalle: "Cambiar de cuenta", color: .ecoAlerta)
                        }
                    }
                    .buttonStyle(.plain)
                    .background(Color.ecoSuperficie, in: .rect(cornerRadius: 22))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.ecoBorde))

                    Text(Marca.pie)
                        .font(.caption)
                        .foregroundStyle(Color.ecoTintaSuave)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color.ecoFondo)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $mostrandoMembresia) { MembresiaView() }
        .confirmationDialog("¿Cerrar sesión?", isPresented: $confirmandoSalida, titleVisibility: .visible) {
            Button("Cerrar sesión", role: .destructive) { store.cerrarSesion() }
        }
        .alert("Próximamente", isPresented: Binding(get: { aviso != nil }, set: { if !$0 { aviso = nil } })) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text(aviso ?? "")
        }
    }

    private func irAPublicar() { irA(.publicar) }

    private func tarjetaUsuario(_ usuario: Usuario) -> some View {
        HStack(spacing: 16) {
            Text(iniciales(usuario.nombre))
                .font(.title2.bold())
                .foregroundStyle(Color.ecoProfundo)
                .frame(width: 72, height: 72)
                .background(Color.ecoMenta, in: .rect(cornerRadius: 20))
            VStack(alignment: .leading, spacing: 6) {
                Text(usuario.nombre)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(usuario.roles.map(\.nombre).joined(separator: " y "))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(2)
                Text(usuario.email)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.14), in: .capsule)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .background(Color.ecoProfundo, in: .rect(cornerRadius: 26))
    }

    private func filaEmpresa(_ empresa: Empresa) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "building.2")
                .font(.title3)
                .foregroundStyle(Color.ecoTinta)
            VStack(alignment: .leading, spacing: 4) {
                Text(empresa.nombreComercial)
                    .font(.headline)
                    .foregroundStyle(Color.ecoTinta)
                Text("Empresa asociada · \(empresa.municipio), \(empresa.estado)")
                    .font(.footnote)
                    .foregroundStyle(Color.ecoTintaSuave)
            }
            Spacer()
            StatusBadge(empresa.verificacion)
        }
        .tarjetaEco()
    }

    private func iniciales(_ nombre: String) -> String {
        nombre.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}

/// Fila de menú con ícono, título, detalle y flecha.
private struct FilaMenu: View {
    let icono: String
    let titulo: String
    let detalle: String
    var color: Color = .ecoVerde

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icono)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(titulo)
                    .font(.headline)
                    .foregroundStyle(color == .ecoAlerta ? color : Color.ecoTinta)
                Text(detalle)
                    .font(.footnote)
                    .foregroundStyle(Color.ecoTintaSuave)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ecoVerde)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .contentShape(.rect)
    }
}

#Preview {
    NavigationStack { PerfilView().destinosEco() }
        .environment(AppStore.preview())
}
