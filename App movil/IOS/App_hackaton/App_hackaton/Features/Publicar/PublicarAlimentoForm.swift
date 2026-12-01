//
//  PublicarAlimentoForm.swift
//  EcoCircular
//
//  Fechas y conservación van primero y se validan antes de enviar.
//  Si la caducidad ya pasó, la publicación se bloquea.
//

import SwiftUI

struct PublicarAlimentoForm: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var borrador = NuevoAlimento()
    @State private var tieneCaducidad = false
    @State private var tieneConsumoPreferente = true
    @State private var tieneHorario = false
    @State private var caducidad = Date.now
    @State private var consumoPreferente = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
    @State private var horarioInicio = Date.now
    @State private var horarioFin = Date.now.addingTimeInterval(3 * 3600)

    @State private var enviando = false
    @State private var intentoEnviar = false
    @State private var error: String?

    /// Borrador con las fechas que el usuario activó.
    private var borradorFinal: NuevoAlimento {
        var b = borrador
        b.fechaCaducidad = tieneCaducidad ? caducidad : nil
        b.fechaConsumoPreferente = tieneConsumoPreferente ? consumoPreferente : nil
        b.ventanaInicio = tieneHorario ? horarioInicio : nil
        b.ventanaFin = tieneHorario ? horarioFin : nil
        return b
    }

    private var errores: [NuevoAlimento.Campo: String] { borradorFinal.validar() }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Tiene fecha de caducidad", isOn: $tieneCaducidad.animation())
                    if tieneCaducidad {
                        DatePicker("Caducidad", selection: $caducidad, displayedComponents: .date)
                    }
                    Toggle("Tiene consumo preferente", isOn: $tieneConsumoPreferente.animation())
                    if tieneConsumoPreferente {
                        DatePicker("Consumo preferente", selection: $consumoPreferente, displayedComponents: .date)
                    }
                    Picker("Conservación", selection: $borrador.conservacion) {
                        Text("Elige…").tag(PublicacionAlimento.Conservacion?.none)
                        ForEach(PublicacionAlimento.Conservacion.allCases) {
                            Label($0.etiqueta, systemImage: $0.icono).tag(Optional($0))
                        }
                    }
                    TextField("Instrucciones de conservación (opcional)", text: $borrador.instrucciones, axis: .vertical)
                    mensajeCampo(.fechas)
                    mensajeCampo(.conservacion)
                } header: {
                    Text("Seguridad alimentaria")
                } footer: {
                    Text("La caducidad vencida bloquea la publicación. El consumo preferente vencido no la bloquea, pero se muestra al receptor.")
                }

                Section("Alimento") {
                    TextField("Nombre, p. ej. «Pan del día»", text: $borrador.nombre)
                    mensajeCampo(.nombre)
                    TextField("Categoría (panadería, lácteos, frutas…)", text: $borrador.categoria)
                    mensajeCampo(.categoria)
                    HStack {
                        TextField("Cantidad", value: $borrador.cantidad, format: .number)
                            .keyboardType(.decimalPad)
                        Picker("Unidad", selection: $borrador.unidad) {
                            ForEach(Unidad.allCases) { Text($0.simbolo).tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    mensajeCampo(.cantidad)
                }

                Section("Entrega") {
                    Picker("Modalidad", selection: $borrador.modalidad) {
                        ForEach(store.usuario?.planGratuito == true ? [.donacion] : PublicacionAlimento.Modalidad.allCases) {
                            Text($0.etiqueta).tag($0)
                        }
                    }
                    .pickerStyle(.segmented)
                    if borrador.modalidad == .ventaDescuento {
                        LabeledContent("Precio por \(borrador.unidad.simbolo)") {
                            TextField("$0.00", value: $borrador.precioUnitario, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                        }
                        mensajeCampo(.precio)
                    }
                    Toggle("Horario de entrega", isOn: $tieneHorario.animation())
                    if tieneHorario {
                        DatePicker("Desde", selection: $horarioInicio)
                        DatePicker("Hasta", selection: $horarioFin)
                        mensajeCampo(.ventana)
                    }
                }
            }
            .navigationTitle("Publicar alimento")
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
                        Button("Publicar", action: publicar)
                    }
                }
            }
            .alertaError($error)
            .interactiveDismissDisabled(enviando)
        }
    }

    /// Muestra el error de un campo después del primer intento de envío
    /// (salvo el de alimento vencido, que se avisa de inmediato).
    @ViewBuilder
    private func mensajeCampo(_ campo: NuevoAlimento.Campo) -> some View {
        let caducidadVencida = campo == .fechas && tieneCaducidad && errores[.fechas] != nil
        if let mensaje = errores[campo], intentoEnviar || caducidadVencida {
            Label(mensaje, systemImage: "exclamationmark.circle")
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }

    private func publicar() {
        intentoEnviar = true
        guard errores.isEmpty else { return }
        enviando = true
        Task {
            defer { enviando = false }
            do {
                try await store.publicarAlimento(borradorFinal)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

#Preview {
    PublicarAlimentoForm()
        .environment(AppStore.preview())
}
