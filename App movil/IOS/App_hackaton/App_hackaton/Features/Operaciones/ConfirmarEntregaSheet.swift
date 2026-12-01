//
//  ConfirmarEntregaSheet.swift
//  EcoCircular
//
//  El comprador registra lo que llegó (entregado) y lo que acepta.
//  Aquí se calculan las dos comisiones sobre la cantidad ACEPTADA.
//  Requiere conexión: no se confirma nada sin respuesta del servidor.
//

import SwiftUI

struct ConfirmarEntregaSheet: View {
    let operacion: Operacion

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var entregada: Decimal = 0
    @State private var aceptada: Decimal = 0
    @State private var enviando = false
    @State private var error: String?

    private var errores: [String] {
        var lista: [String] = []
        if entregada <= 0 || aceptada <= 0 { lista.append("Las cantidades deben ser mayores que cero.") }
        if entregada > operacion.cantidadAcordada {
            lista.append("Lo entregado no puede superar lo acordado (\(operacion.cantidadAcordada.con(operacion.unidad))).")
        }
        if aceptada > entregada { lista.append("Lo aceptado no puede ser mayor que lo entregado.") }
        return lista
    }

    /// Vista previa con las mismas reglas del dominio.
    private var vistaPrevia: Operacion {
        var copia = operacion
        copia.cantidadEntregada = entregada
        copia.cantidadAceptada = aceptada
        copia.comisiones = Comisiones.calcular(para: copia)
        return copia
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Acordado", value: operacion.cantidadAcordada.con(operacion.unidad))
                    LabeledContent("Entregado (\(operacion.unidad.simbolo))") {
                        TextField("0", value: $entregada, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Aceptado (\(operacion.unidad.simbolo))") {
                        TextField("0", value: $aceptada, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    if entregada > 0 && entregada < operacion.cantidadAcordada {
                        Label("Faltan \((operacion.cantidadAcordada - entregada).con(operacion.unidad)) respecto a lo acordado.",
                              systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                    if aceptada > 0 && aceptada < entregada {
                        Label("Rechazas \((entregada - aceptada).con(operacion.unidad)) por calidad o condición.",
                              systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                } header: {
                    Text(operacion.folio)
                } footer: {
                    Text("Registra el peso real de la báscula. Lo aceptado es lo que cuenta como recuperado y la base del cobro.")
                }

                if operacion.modalidad == .venta, errores.isEmpty {
                    Section("Resultado") {
                        LabeledContent("Valor comercial", value: vistaPrevia.valorComercial?.mxn ?? "—")
                        ForEach(vistaPrevia.comisiones, id: \.parte) { comision in
                            LabeledContent("Comisión \(comision.parte.etiqueta.lowercased()) (\(comision.porcentaje.porcentaje))",
                                           value: comision.monto.mxn)
                        }
                    }
                }

                if !errores.isEmpty && (entregada != 0 || aceptada != 0) {
                    Section {
                        ForEach(errores, id: \.self) { Text($0).foregroundStyle(.red) }
                    }
                }
            }
            .navigationTitle("Confirmar entrega")
            .navigationBarTitleDisplayMode(.inline)
            .fondoEco()
            .onAppear {
                if entregada == 0 { entregada = operacion.cantidadAcordada }
                if aceptada == 0 { aceptada = operacion.cantidadAcordada }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if enviando {
                        ProgressView()
                    } else {
                        Button("Confirmar", action: confirmar).disabled(!errores.isEmpty)
                    }
                }
            }
            .alertaError($error)
            .interactiveDismissDisabled(enviando)
        }
    }

    private func confirmar() {
        enviando = true
        Task {
            defer { enviando = false }
            do {
                try await store.confirmarEntrega(operacion.id, entregada: entregada, aceptada: aceptada)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

// MARK: - Aprovechamiento

struct AprovechamientoSheet: View {
    let operacion: Operacion

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var cantidad: Decimal = 0
    @State private var enviando = false
    @State private var error: String?

    private var maximo: Decimal { operacion.cantidadAceptada ?? 0 }
    private var valida: Bool { cantidad > 0 && cantidad <= maximo }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Aceptado", value: maximo.con(operacion.unidad))
                    LabeledContent("Aprovechado (\(operacion.unidad.simbolo))") {
                        TextField("0", value: $cantidad, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                } footer: {
                    Text("Cantidad que realmente se recicló, reutilizó o transformó. No puede superar lo aceptado.")
                }
                if cantidad > maximo {
                    Text("Lo aprovechado no puede superar lo aceptado.").foregroundStyle(.red)
                }
            }
            .navigationTitle("Aprovechamiento")
            .navigationBarTitleDisplayMode(.inline)
            .fondoEco()
            .onAppear { if cantidad == 0 { cantidad = maximo } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if enviando {
                        ProgressView()
                    } else {
                        Button("Guardar", action: guardar).disabled(!valida)
                    }
                }
            }
            .alertaError($error)
        }
        .presentationDetents([.medium])
    }

    private func guardar() {
        enviando = true
        Task {
            defer { enviando = false }
            do {
                try await store.registrarAprovechamiento(operacion.id, cantidad: cantidad)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

#Preview {
    var operacion = MockData.operaciones[0]
    operacion.estado = .aceptada
    operacion.cantidadEntregada = nil
    operacion.cantidadAceptada = nil
    return ConfirmarEntregaSheet(operacion: operacion)
        .environment(AppStore.preview(como: MockData.comprador))
}
