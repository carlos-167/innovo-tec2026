//
//  NotificacionesView.swift
//  EcoCircular
//
//  Cada notificación lleva directo a la operación o publicación relacionada.
//

import SwiftUI

struct NotificacionesView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        List {
            if store.notificaciones.isEmpty {
                ContentUnavailableView("Sin notificaciones", systemImage: "bell.slash")
            }
            ForEach(store.notificaciones) { notificacion in
                if let destino = destino(de: notificacion) {
                    NavigationLink(value: destino) { NotificacionFila(notificacion: notificacion) }
                } else {
                    NotificacionFila(notificacion: notificacion)
                }
            }
        }
        .navigationTitle("Notificaciones")
        .toolbar {
            if store.notificacionesSinLeer > 0 {
                Button("Marcar leídas") {
                    Task { await store.marcarNotificacionesLeidas() }
                }
            }
        }
        .refreshable { await store.refrescar() }
    }

    private func destino(de notificacion: Notificacion) -> Ruta? {
        if let id = notificacion.operacionId { return .operacion(id) }
        if let id = notificacion.publicacionId { return .publicacion(id) }
        return nil
    }
}

private struct NotificacionFila: View {
    let notificacion: Notificacion

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: notificacion.tipo.icono)
                .foregroundStyle(Color.ecoVerde)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(notificacion.titulo).font(.headline)
                    if !notificacion.leida {
                        Circle().fill(Color.ecoVerde).frame(width: 8, height: 8)
                            .accessibilityLabel("Sin leer")
                    }
                }
                Text(notificacion.mensaje).font(.subheadline).foregroundStyle(.secondary)
                Text(notificacion.creadaEn.formatted(.relative(presentation: .named)))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    NavigationStack { NotificacionesView().destinosEco() }
        .environment(AppStore.preview())
}
