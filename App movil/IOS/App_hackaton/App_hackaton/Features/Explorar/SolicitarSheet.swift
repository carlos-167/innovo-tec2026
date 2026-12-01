//
//  SolicitarSheet.swift
//  EcoCircular
//
//  Solicitud del comprador y aceptación del generador.
//  Ambas hojas muestran la estimación con la misma fórmula del backend,
//  aclarando que la comisión real se calcula sobre la cantidad ACEPTADA.
//

import SwiftUI

struct SolicitarSheet: View {
    let publicacion: Publicacion

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var cantidad: Decimal = 0
    @State private var precio: Decimal = 0
    @State private var mensaje = ""
    @State private var enviando = false
    @State private var error: String?

    private var esVenta: Bool { publicacion.modalidad == .venta }

    private var errores: [String] {
        var lista: [String] = []
        if cantidad <= 0 { lista.append("Indica una cantidad mayor que cero.") }
        if cantidad > publicacion.cantidadDisponible {
            lista.append("Solo hay \(publicacion.cantidadDisponible.con(publicacion.unidad)) disponibles.")
        }
        if esVenta && precio <= 0 { lista.append("Indica un precio mayor que cero.") }
        return lista
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Disponible", value: publicacion.cantidadDisponible.con(publicacion.unidad))
                    LabeledContent("Cantidad (\(publicacion.unidad.simbolo))") {
                        TextField("0", value: $cantidad, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    if esVenta {
                        LabeledContent("Precio propuesto ($/\(publicacion.unidad.simbolo))") {
                            TextField("0", value: $precio, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                    TextField("Mensaje para el oferente (opcional)", text: $mensaje, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    Text(publicacion.titulo)
                }

                if esVenta {
                    EstimacionSection(cantidad: cantidad, precio: precio, parte: .comprador,
                                      porcentaje: Tarifas.comprador)
                } else {
                    Section {
                        Label("\(publicacion.modalidad.etiqueta): no genera comisión.", systemImage: "gift")
                    }
                }

                if !errores.isEmpty && cantidad != 0 {
                    Section {
                        ForEach(errores, id: \.self) { Text($0).foregroundStyle(.red) }
                    }
                }
            }
            .navigationTitle("Solicitar")
            .navigationBarTitleDisplayMode(.inline)
            .fondoEco()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if enviando {
                        ProgressView()
                    } else {
                        Button("Enviar", action: enviar).disabled(!errores.isEmpty)
                    }
                }
            }
            .onAppear {
                if precio == 0 { precio = publicacion.precioUnitario }
            }
            .alertaError($error)
            .interactiveDismissDisabled(enviando)
        }
    }

    private func enviar() {
        enviando = true
        Task {
            defer { enviando = false }
            do {
                try await store.enviarSolicitud(publicacionId: publicacion.id, cantidad: cantidad,
                                                precio: esVenta ? precio : 0, mensaje: mensaje)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

// MARK: - Aceptar solicitud (generador)

struct AceptarSolicitudSheet: View {
    let solicitud: Solicitud

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var modalidadCobro: Operacion.ModalidadCobro = .directo
    @State private var enviando = false
    @State private var error: String?

    private var publicacion: Publicacion? { store.publicacion(id: solicitud.publicacionId) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Solicitud") {
                    LabeledContent("Solicitante", value: solicitud.solicitanteNombre)
                    LabeledContent("Cantidad", value: solicitud.cantidadSolicitada.con(solicitud.unidad))
                    if let publicacion {
                        LabeledContent("Disponible hoy", value: publicacion.cantidadDisponible.con(publicacion.unidad))
                    }
                }

                if publicacion?.modalidad == .venta {
                    Section {
                        Picker("Cobro del material", selection: $modalidadCobro) {
                            ForEach(Operacion.ModalidadCobro.allCases) { Text($0.etiqueta).tag($0) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        Text("¿Cómo se paga el material?")
                    } footer: {
                        Text(modalidadCobro.explicacion)
                    }

                    EstimacionSection(cantidad: solicitud.cantidadSolicitada,
                                      precio: solicitud.precioPropuesto > 0 ? solicitud.precioPropuesto : (publicacion?.precioUnitario ?? 0),
                                      parte: .generador, porcentaje: Tarifas.generador)
                }

                Section {
                    Label("Aceptar reserva \(solicitud.cantidadSolicitada.con(solicitud.unidad)) y crea la operación con folio. Es un compromiso comercial, todavía no una entrega.",
                          systemImage: "info.circle")
                        .font(.footnote)
                }
            }
            .navigationTitle("Aceptar solicitud")
            .navigationBarTitleDisplayMode(.inline)
            .fondoEco()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if enviando {
                        ProgressView()
                    } else {
                        Button("Aceptar", action: aceptar)
                    }
                }
            }
            .alertaError($error)
            .interactiveDismissDisabled(enviando)
        }
    }

    private func aceptar() {
        enviando = true
        Task {
            defer { enviando = false }
            do {
                try await store.aceptarSolicitud(solicitud.id, modalidadCobro: modalidadCobro)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

// MARK: - Estimación de valor y comisión

/// V = Q × P y comisión = V × % de la parte. Solo informativo.
struct EstimacionSection: View {
    let cantidad: Decimal
    let precio: Decimal
    let parte: Comision.Parte
    let porcentaje: Decimal

    private var valor: Decimal { Comisiones.valorComercial(cantidad: max(cantidad, 0), precio: max(precio, 0)) }
    private var comision: Decimal { Comisiones.comision(valor: valor, porcentaje: porcentaje) }

    var body: some View {
        Section {
            LabeledContent("Valor estimado (Q × P)", value: valor.mxn)
            LabeledContent("Tu comisión estimada (\(porcentaje.porcentaje))", value: comision.mxn)
        } header: {
            Text("Estimación")
        } footer: {
            Text("La tarifa se congela al aceptar. La comisión definitiva se calcula con la cantidad que el comprador acepte al recibir, no con la solicitada.")
        }
    }
}

#Preview {
    SolicitarSheet(publicacion: MockData.publicaciones[4])
        .environment(AppStore.preview(como: MockData.comprador))
}
