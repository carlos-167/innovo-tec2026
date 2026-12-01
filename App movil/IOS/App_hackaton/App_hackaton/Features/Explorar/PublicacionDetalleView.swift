//
//  PublicacionDetalleView.swift
//  EcoCircular
//
//  Ficha de una publicación. Si es ajena: solicitar. Si es propia:
//  responder solicitudes, pausar/reanudar y (demo) simular la moderación.
//

import SwiftUI

struct PublicacionDetalleView: View {
    let publicacionId: Int

    @Environment(AppStore.self) private var store
    @State private var mostrandoSolicitud = false
    @State private var solicitudPorAceptar: Solicitud?
    @State private var trabajando = false
    @State private var error: String?

    var body: some View {
        if let pub = store.publicacion(id: publicacionId) {
            contenido(pub)
        } else {
            ContentUnavailableView("Publicación no encontrada", systemImage: "questionmark.folder")
        }
    }

    @ViewBuilder
    private func contenido(_ pub: Publicacion) -> some View {
        let esPropia = pub.usuarioId == store.usuario?.id
        let puedeSolicitar = !esPropia && pub.esVisible && (store.usuario?.puedeSolicitar ?? false)

        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        StatusBadge(pub.estado)
                        StatusBadge(pub.modalidad.etiqueta, tono: .neutro)
                    }
                    Text(pub.titulo).font(.title2.bold())
                    if !pub.descripcion.isEmpty {
                        Text(pub.descripcion).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Cantidad") {
                FilaCantidad(titulo: "Publicada", cantidad: pub.cantidadTotal, unidad: pub.unidad)
                FilaCantidad(titulo: "Reservada", cantidad: pub.cantidadReservada, unidad: pub.unidad)
                FilaCantidad(titulo: "Disponible", cantidad: pub.cantidadDisponible, unidad: pub.unidad, destacada: true)
            }

            Section("Condiciones") {
                if pub.modalidad == .venta {
                    LabeledContent("Precio", value: "\(pub.precioUnitario.mxn) / \(pub.unidad.simbolo)")
                }
                LabeledContent("Material", value: pub.material.nombre)
                LabeledContent("Categoría", value: pub.material.categoria)
                LabeledContent("Clasificación", value: pub.material.clasificacion.etiqueta)
                LabeledContent("Estado físico", value: pub.estadoFisico.etiqueta)
                LabeledContent("Recolección", value: pub.recoleccion.etiqueta)
                LabeledContent("Frecuencia", value: pub.frecuencia.etiqueta)
            }

            Section("Oferente") {
                LabeledContent("Publica", value: pub.oferente)
                LabeledContent("Ubicación", value: pub.ubicacion.isEmpty ? "Sin indicar" : pub.ubicacion)
                LabeledContent("Publicado", value: pub.creadaEn.formatted(.relative(presentation: .named)))
            }

            if esPropia {
                seccionesPropias(pub)
            } else if !pub.esVisible {
                Section {
                    Label("Esta publicación no recibe solicitudes por ahora.", systemImage: "info.circle")
                        .foregroundStyle(.secondary)
                }
            } else if !(store.usuario?.puedeSolicitar ?? false) {
                Section {
                    Label("Tu rol no permite solicitar materiales.", systemImage: "person.badge.key")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(pub.material.nombre)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if puedeSolicitar {
                Button {
                    mostrandoSolicitud = true
                } label: {
                    Text("Solicitar").bold().frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding()
                .background(.bar)
            }
        }
        .sheet(isPresented: $mostrandoSolicitud) {
            SolicitarSheet(publicacion: pub)
        }
        .sheet(item: $solicitudPorAceptar) { solicitud in
            AceptarSolicitudSheet(solicitud: solicitud)
        }
        .alertaError($error)
        .disabled(trabajando)
    }

    @ViewBuilder
    private func seccionesPropias(_ pub: Publicacion) -> some View {
        let abiertas = store.solicitudesAbiertas(de: pub.id)
        Section("Solicitudes recibidas") {
            if abiertas.isEmpty {
                Text("Sin solicitudes pendientes.").foregroundStyle(.secondary)
            }
            ForEach(abiertas) { solicitud in
                SolicitudRecibidaFila(solicitud: solicitud) {
                    solicitudPorAceptar = solicitud
                } rechazar: {
                    ejecutar { try await store.rechazarSolicitud(solicitud.id) }
                }
            }
        }

        Section {
            switch pub.estado {
            case .publicada, .reservadaParcial:
                Button("Pausar publicación", systemImage: "pause.circle") {
                    ejecutar { try await store.alternarPausa(pub.id) }
                }
            case .pausada:
                Button("Reanudar publicación", systemImage: "play.circle") {
                    ejecutar { try await store.alternarPausa(pub.id) }
                }
            case .pendienteRevision:
                Button("Simular aprobación", systemImage: "checkmark.seal") {
                    ejecutar { try await store.simularModeracion(pub.id, aprobar: true) }
                }
                Button("Simular rechazo", systemImage: "xmark.seal", role: .destructive) {
                    ejecutar { try await store.simularModeracion(pub.id, aprobar: false) }
                }
            default:
                EmptyView()
            }
        } header: {
            Text("Gestión")
        } footer: {
            if pub.estado == .pendienteRevision {
                Text("La moderación real se hace en la web de administración. Estos botones solo existen mientras usamos datos estáticos.")
            }
        }
    }

    private func ejecutar(_ accion: @escaping () async throws -> Void) {
        trabajando = true
        Task {
            defer { trabajando = false }
            do { try await accion() } catch { self.error = error.localizedDescription }
        }
    }
}

// MARK: - Fila de solicitud recibida

struct SolicitudRecibidaFila: View {
    let solicitud: Solicitud
    var aceptar: () -> Void
    var rechazar: () -> Void

    @State private var confirmandoRechazo = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(solicitud.solicitanteNombre).font(.headline)
                Spacer()
                StatusBadge(solicitud.estado)
            }
            Text(solicitud.publicacionTitulo)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack {
                Text(solicitud.cantidadSolicitada.con(solicitud.unidad)).monospacedDigit()
                if solicitud.precioPropuesto > 0 {
                    Text("· \(solicitud.precioPropuesto.mxn)/\(solicitud.unidad.simbolo)")
                }
            }
            .font(.subheadline.weight(.semibold))
            if !solicitud.mensaje.isEmpty {
                Text("“\(solicitud.mensaje)”").font(.footnote).italic()
            }
            HStack {
                Button("Aceptar", action: aceptar)
                    .buttonStyle(.borderedProminent)
                Button("Rechazar", role: .destructive) { confirmandoRechazo = true }
                    .buttonStyle(.bordered)
            }
            .controlSize(.small)
        }
        .padding(.vertical, 4)
        .confirmationDialog("¿Rechazar la solicitud de \(solicitud.solicitanteNombre)?",
                            isPresented: $confirmandoRechazo, titleVisibility: .visible) {
            Button("Rechazar", role: .destructive, action: rechazar)
        }
    }
}

#Preview("Ajena") {
    NavigationStack { PublicacionDetalleView(publicacionId: 5) }
        .environment(AppStore.preview(como: MockData.comprador))
}

#Preview("Propia") {
    NavigationStack { PublicacionDetalleView(publicacionId: 2) }
        .environment(AppStore.preview(como: MockData.generadora))
}
