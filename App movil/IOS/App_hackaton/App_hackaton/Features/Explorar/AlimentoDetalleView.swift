//
//  AlimentoDetalleView.swift
//  EcoCircular
//
//  Caducidad y conservación ocupan el primer lugar, para que no se
//  confunda con una oferta ordinaria. Un alimento vencido no se puede pedir.
//

import SwiftUI

struct AlimentoDetalleView: View {
    let alimentoId: Int

    @Environment(AppStore.self) private var store
    @State private var reservando = false
    @State private var error: String?

    var body: some View {
        if let alimento = store.alimento(id: alimentoId) {
            contenido(alimento)
        } else {
            ContentUnavailableView("Alimento no encontrado", systemImage: "fork.knife")
        }
    }

    private func contenido(_ alimento: PublicacionAlimento) -> some View {
        let estado = alimento.estadoEfectivo()
        let esPropio = alimento.publicadoPorId == store.usuario?.id
        let reservadoPorMi = alimento.reservadoPorId != nil && alimento.reservadoPorId == store.usuario?.id

        return List {
            if alimento.fotoURL != nil {
                Section {
                    PortadaFoto(url: alimento.fotoURL, categoria: alimento.categoria, alto: 200)
                        .listRowInsets(EdgeInsets())
                }
            }
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    StatusBadge(estado)
                    Text(alimento.nombre).font(.title2.bold())
                    Text("\(alimento.categoria) · \(alimento.establecimiento)")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            if estado == .vencido {
                Section {
                    Label("Este alimento superó su fecha de caducidad y no puede entregarse como apto para consumo.",
                          systemImage: "exclamationmark.octagon.fill")
                        .foregroundStyle(.red)
                }
            }

            Section("Seguridad alimentaria") {
                LabeledContent("Caducidad") {
                    Text(alimento.fechaCaducidad?.formatted(date: .long, time: .omitted) ?? "No aplica")
                        .foregroundStyle(alimento.estaCaducado() ? Color.red : Color.primary)
                }
                LabeledContent("Consumo preferente",
                               value: alimento.fechaConsumoPreferente?.formatted(date: .long, time: .omitted) ?? "No aplica")
                LabeledContent("Conservación") {
                    Label(alimento.conservacion?.etiqueta ?? "Sin indicar",
                          systemImage: alimento.conservacion?.icono ?? "questionmark")
                }
                if !alimento.instrucciones.isEmpty {
                    Text(alimento.instrucciones).font(.footnote)
                }
            }

            Section("Entrega") {
                FilaCantidad(titulo: "Cantidad", cantidad: alimento.cantidad, unidad: alimento.unidad, destacada: true)
                LabeledContent("Modalidad", value: alimento.modalidad.etiqueta)
                if alimento.modalidad == .ventaDescuento {
                    LabeledContent("Precio", value: "\(alimento.precioUnitario.mxn) / \(alimento.unidad.simbolo)")
                }
                if let inicio = alimento.ventanaInicio, let fin = alimento.ventanaFin, inicio < fin {
                    LabeledContent("Horario", value: (inicio..<fin).formatted(date: .abbreviated, time: .shortened))
                }
            }

            if reservadoPorMi {
                Section {
                    Label("Lo reservaste. Pasa por él en el horario indicado.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color.ecoVerde)
                }
            }
        }
        .navigationTitle("Alimento")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if !esPropio && estado == .disponible {
                Button {
                    reservar(alimento.id)
                } label: {
                    Group {
                        if reservando { ProgressView() } else { Text("Reservar").bold() }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(reservando)
                .padding()
                .background(.bar)
            }
        }
        .alertaError($error)
    }

    private func reservar(_ id: Int) {
        reservando = true
        Task {
            defer { reservando = false }
            do { try await store.reservarAlimento(id) } catch { self.error = error.localizedDescription }
        }
    }
}

#Preview("Disponible") {
    NavigationStack { AlimentoDetalleView(alimentoId: 1) }
        .environment(AppStore.preview())
}

#Preview("Vencido") {
    NavigationStack { AlimentoDetalleView(alimentoId: 3) }
        .environment(AppStore.preview())
}
