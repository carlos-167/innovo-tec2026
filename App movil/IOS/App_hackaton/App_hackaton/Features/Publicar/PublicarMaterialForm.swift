//
//  PublicarMaterialForm.swift
//  EcoCircular
//
//  Formulario guiado. "Enviar a revisión" la manda a moderación;
//  "Guardar borrador" la conserva sin enviar (mismo flujo que la PWA).
//

import SwiftUI

struct PublicarMaterialForm: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var borrador = NuevaPublicacion()
    @State private var enviando = false
    @State private var intentoEnviar = false
    @State private var error: String?

    private var errores: [String] { borrador.validar() }

    /// Materiales agrupados por categoría, conservando el orden del catálogo.
    private var categorias: [(nombre: String, materiales: [Material])] {
        var orden: [String] = []
        var grupos: [String: [Material]] = [:]
        for material in store.materiales {
            if grupos[material.categoria] == nil { orden.append(material.categoria) }
            grupos[material.categoria, default: []].append(material)
        }
        return orden.map { ($0, grupos[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Qué ofreces") {
                    Picker("Material", selection: $borrador.materialId) {
                        Text("Elige…").tag(Int?.none)
                        ForEach(categorias, id: \.nombre) { grupo in
                            Section(grupo.nombre) {
                                ForEach(grupo.materiales) { Text($0.nombre).tag(Optional($0.id)) }
                            }
                        }
                    }
                    TextField("Título, p. ej. «500 kg de cartón limpio»", text: $borrador.titulo)
                    TextField("Descripción (opcional)", text: $borrador.descripcion, axis: .vertical)
                        .lineLimit(2...5)
                    Picker("Estado físico", selection: $borrador.estadoFisico) {
                        ForEach(Publicacion.EstadoFisico.allCases) { Text($0.etiqueta).tag($0) }
                    }
                }

                Section("Cantidad y precio") {
                    HStack {
                        TextField("Cantidad", value: $borrador.cantidad, format: .number)
                            .keyboardType(.decimalPad)
                        Picker("Unidad", selection: $borrador.unidad) {
                            ForEach(Unidad.allCases) { Text($0.simbolo).tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    Picker("Modalidad", selection: $borrador.modalidad) {
                        ForEach(Modalidad.allCases) { Text($0.etiqueta).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if borrador.modalidad == .venta {
                        LabeledContent("Precio por \(borrador.unidad.simbolo)") {
                            TextField("$0.00", value: $borrador.precioUnitario, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }

                Section("Recolección y ubicación") {
                    Picker("Recolección", selection: $borrador.recoleccion) {
                        ForEach(Publicacion.Recoleccion.allCases) { Text($0.etiqueta).tag($0) }
                    }
                    Picker("Frecuencia", selection: $borrador.frecuencia) {
                        ForEach(Publicacion.Frecuencia.allCases) { Text($0.etiqueta).tag($0) }
                    }
                    TextField("Municipio", text: $borrador.municipio)
                    TextField("Estado", text: $borrador.estadoEntidad)
                }

                if intentoEnviar && !errores.isEmpty {
                    Section {
                        ForEach(errores, id: \.self) {
                            Label($0, systemImage: "exclamationmark.circle").foregroundStyle(.red)
                        }
                    }
                }

                Section {
                    Button("Guardar borrador") { guardar(enviar: false) }
                        .disabled(enviando)
                } footer: {
                    Text("Al enviar, la publicación pasa a revisión y aparece en Explorar cuando se aprueba.")
                }
            }
            .navigationTitle("Publicar material")
            .navigationBarTitleDisplayMode(.inline)
            .fondoEco()
            .onChange(of: borrador.materialId) { _, nuevo in
                if let material = store.materiales.first(where: { $0.id == nuevo }) {
                    borrador.unidad = material.unidad
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if enviando {
                        ProgressView()
                    } else {
                        Button("Enviar") { guardar(enviar: true) }
                    }
                }
            }
            .alertaError($error)
            .interactiveDismissDisabled(enviando)
        }
    }

    private func guardar(enviar: Bool) {
        intentoEnviar = true
        guard errores.isEmpty else { return }
        enviando = true
        Task {
            defer { enviando = false }
            do {
                try await store.crearPublicacion(borrador, enviarARevision: enviar)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

#Preview {
    PublicarMaterialForm()
        .environment(AppStore.preview())
}
