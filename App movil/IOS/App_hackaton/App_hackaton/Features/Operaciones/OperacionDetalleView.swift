//
//  OperacionDetalleView.swift
//  EcoCircular
//
//  Detalle de operación: separa el compromiso comercial (acordado) de la
//  entrega real (entregado, aceptado, aprovechado) y muestra solo la
//  comisión propia (RNF-013).
//

import SwiftUI

struct OperacionDetalleView: View {
    let operacionId: Int

    @Environment(AppStore.self) private var store
    @State private var mostrandoEntrega = false
    @State private var mostrandoAprovechamiento = false
    @State private var confirmandoCancelacion = false
    @State private var trabajando = false
    @State private var error: String?

    var body: some View {
        if let operacion = store.operacion(id: operacionId), let usuario = store.usuario {
            contenido(operacion, usuario: usuario)
        } else {
            ContentUnavailableView("Operación no encontrada", systemImage: "doc.questionmark")
        }
    }

    private func contenido(_ op: Operacion, usuario: Usuario) -> some View {
        let soyComprador = op.compradorId == usuario.id
        let miParte = op.parte(de: usuario.id)

        return List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(op.folio).font(.headline.monospaced())
                        Spacer()
                        StatusBadge(op.estado)
                    }
                    Text(op.publicacionTitulo).font(.title3.bold())
                    Text("\(op.modalidad.etiqueta) · \(op.creadaEn.formatted(date: .abbreviated, time: .omitted))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                LabeledContent("Generador", value: op.generadorNombre)
                LabeledContent("Comprador", value: op.compradorNombre)
            }

            Section {
                FilaCantidad(titulo: "Acordada", cantidad: op.cantidadAcordada, unidad: op.unidad)
                FilaCantidad(titulo: "Entregada", cantidad: op.cantidadEntregada, unidad: op.unidad)
                FilaCantidad(titulo: "Aceptada", cantidad: op.cantidadAceptada, unidad: op.unidad, destacada: true)
                FilaCantidad(titulo: "Aprovechada", cantidad: op.cantidad(en: .aprovechada), unidad: op.unidad)
            } header: {
                Text("Cantidades")
            } footer: {
                Text("Aceptar la solicitud es un compromiso; lo que cuenta como recuperado es lo entregado y aceptado.")
            }

            if op.modalidad == .venta {
                Section {
                    LabeledContent("Precio acordado", value: "\(op.precioUnitario.mxn) / \(op.unidad.simbolo)")
                    if let valor = op.valorComercial {
                        LabeledContent("Valor comercial (aceptada × precio)", value: valor.mxn)
                    } else {
                        LabeledContent("Valor estimado (acordada × precio)", value: op.valorEstimado.mxn)
                    }
                    if let miParte {
                        LabeledContent("Tu tarifa (congelada)", value: op.porcentaje(de: miParte).porcentaje)
                    }
                    if let comision = op.comisionVisible(para: usuario.id) {
                        LabeledContent("Tu comisión") {
                            HStack {
                                Text(comision.monto.mxn).monospacedDigit().bold()
                                StatusBadge(comision.estado)
                            }
                        }
                    } else {
                        LabeledContent("Tu comisión", value: "Se calcula al confirmar la entrega")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Comisión EcoCircular")
                } footer: {
                    Text(op.modalidadCobro.explicacion)
                }
            } else {
                Section {
                    Label("\(op.modalidad.etiqueta): no genera comisión.", systemImage: "gift")
                }
            }

            Section("Historial") {
                ForEach(Array(op.historial.enumerated()), id: \.offset) { _, cambio in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            StatusBadge(cambio.nuevo)
                            Spacer()
                            Text(cambio.fecha.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if !cambio.nota.isEmpty {
                            Text(cambio.nota).font(.footnote)
                        }
                    }
                }
            }

            acciones(op, soyComprador: soyComprador)
        }
        .navigationTitle(op.folio)
        .navigationBarTitleDisplayMode(.inline)
        .disabled(trabajando)
        .sheet(isPresented: $mostrandoEntrega) { ConfirmarEntregaSheet(operacion: op) }
        .sheet(isPresented: $mostrandoAprovechamiento) { AprovechamientoSheet(operacion: op) }
        .confirmationDialog("¿Cancelar \(op.folio)?", isPresented: $confirmandoCancelacion, titleVisibility: .visible) {
            Button("Cancelar operación", role: .destructive) {
                ejecutar { try await store.cancelarOperacion(op.id, motivo: "Cancelada desde la app") }
            }
        } message: {
            Text("Se libera la cantidad reservada y no se cobran comisiones.")
        }
        .alertaError($error)
    }

    @ViewBuilder
    private func acciones(_ op: Operacion, soyComprador: Bool) -> some View {
        let avances = ReglasOperacion.avancesManuales(de: op)
        let puedeAprovechar = op.cantidadAceptada != nil
            && op.cantidad(en: .aprovechada) == nil
            && op.estado != .cancelada

        if op.estado.permiteConfirmarEntrega || puedeAprovechar || !avances.isEmpty || op.estado.siguientes.contains(.cancelada) {
            Section("Acciones") {
                if op.estado.permiteConfirmarEntrega {
                    if soyComprador {
                        Button("Confirmar entrega con peso real", systemImage: "scalemass") {
                            mostrandoEntrega = true
                        }
                        .bold()
                    } else {
                        Label("El comprador confirmará lo recibido.", systemImage: "hourglass")
                            .foregroundStyle(.secondary)
                    }
                }
                if puedeAprovechar {
                    Button("Registrar cantidad aprovechada", systemImage: "leaf") {
                        mostrandoAprovechamiento = true
                    }
                }
                ForEach(avances, id: \.self) { estado in
                    Button("Marcar como «\(estado.etiqueta)»", systemImage: "arrow.forward.circle") {
                        ejecutar { try await store.avanzar(op.id, a: estado) }
                    }
                }
                if op.estado.siguientes.contains(.cancelada) {
                    Button("Cancelar operación", systemImage: "xmark.circle", role: .destructive) {
                        confirmandoCancelacion = true
                    }
                }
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

#Preview("Comprador") {
    NavigationStack { OperacionDetalleView(operacionId: 1) }
        .environment(AppStore.preview(como: MockData.comprador))
}
