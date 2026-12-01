//
//  PublicarMaterialForm.swift
//  EcoCircular
//
//  Formulario guiado. "Enviar a revisión" la manda a moderación;
//  "Guardar borrador" la conserva sin enviar.
//  Con una foto (cámara o galería) la IA reconoce el material y llena el formulario.
//

import PhotosUI
import SwiftUI

struct PublicarMaterialForm: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var borrador = NuevaPublicacion()
    @State private var enviando = false
    @State private var intentoEnviar = false
    @State private var error: String?

    // Foto y detección con IA
    @State private var seleccionGaleria: PhotosPickerItem?
    @State private var mostrandoCamara = false
    @State private var detectando = false
    @State private var deteccion: DeteccionMaterial?
    @State private var avisoIA: String?

    private var errores: [String] {
        var lista = borrador.validar()
        if let u = store.usuario, borrador.empresaId == nil, !u.puedePublicarSinEmpresa {
            lista.insert(u.empresas.isEmpty
                         ? "Para publicar necesitas pertenecer a una empresa verificada (regístrala en la web)."
                         : "Elige la empresa a nombre de la cual publicas.", at: 0)
        }
        return lista
    }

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

    private var planGratuito: Bool { store.usuario?.planGratuito == true }
    /// Plan gratuito: solo donaciones.
    private var modalidadesPermitidas: [Modalidad] { planGratuito ? [.donacion] : Modalidad.allCases }

    var body: some View {
        NavigationStack {
            Form {
                seccionFoto
                seccionEmpresa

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
                        ForEach(modalidadesPermitidas) { Text($0.etiqueta).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if planGratuito {
                        Text("Con el plan gratuito publicas donaciones. La membresía habilita venta e intercambio.")
                            .font(.footnote)
                            .foregroundStyle(Color.ecoTintaSuave)
                    }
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
            .onAppear { if planGratuito { borrador.modalidad = .donacion } }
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
            .onChange(of: seleccionGaleria) { _, item in
                guard let item else { return }
                Task {
                    if let datos = try? await item.loadTransferable(type: Data.self), let imagen = UIImage(data: datos) {
                        procesar(imagen)
                    } else {
                        avisoIA = "No se pudo abrir esa imagen."
                    }
                    seleccionGaleria = nil
                }
            }
            .fullScreenCover(isPresented: $mostrandoCamara) {
                CamaraView(alTomar: { procesar($0) }, alCerrar: { mostrandoCamara = false })
                    .ignoresSafeArea()
            }
            .alertaError($error)
            .interactiveDismissDisabled(enviando || detectando)
        }
    }

    // MARK: - Empresa

    @ViewBuilder
    private var seccionEmpresa: some View {
        if let usuario = store.usuario {
            let verificadas = usuario.empresasVerificadas
            Section {
                if verificadas.isEmpty && !usuario.puedePublicarSinEmpresa {
                    if usuario.empresas.isEmpty {
                        Label("Tu cuenta no pertenece a ninguna empresa. Regístrala desde la web para poder publicar.",
                              systemImage: "building.2")
                            .foregroundStyle(Color.ecoNaranja)
                    } else {
                        ForEach(usuario.empresas) { empresa in
                            HStack {
                                Text(empresa.nombreComercial)
                                Spacer()
                                StatusBadge(empresa.verificacion)
                            }
                        }
                        Label("Un administrador debe verificar tu empresa en el panel web antes de que puedas publicar.",
                              systemImage: "hourglass")
                            .font(.footnote)
                            .foregroundStyle(Color.ecoNaranja)
                    }
                } else {
                    Picker("Publicar como", selection: $borrador.empresaId) {
                        if usuario.puedePublicarSinEmpresa {
                            Text("A mi nombre").tag(Int?.none)
                        }
                        ForEach(verificadas) { Text($0.nombreComercial).tag(Optional($0.id)) }
                    }
                }
            } header: {
                Text("Empresa")
            }
            .onAppear {
                if borrador.empresaId == nil, !usuario.puedePublicarSinEmpresa {
                    borrador.empresaId = verificadas.first?.id
                }
            }
        }
    }

    // MARK: - Foto + IA

    @ViewBuilder
    private var seccionFoto: some View {
        Section {
            if let foto = borrador.foto, let imagen = UIImage(data: foto) {
                Image(uiImage: imagen)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 190)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(alignment: .topTrailing) {
                        Button("Quitar foto", systemImage: "xmark.circle.fill") {
                            borrador.foto = nil
                            deteccion = nil
                            avisoIA = nil
                        }
                        .labelStyle(.iconOnly)
                        .font(.title2)
                        .foregroundStyle(.white, .black.opacity(0.45))
                        .padding(8)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }

            HStack(spacing: 10) {
                if CamaraView.disponible {
                    Button("Tomar foto", systemImage: "camera") { mostrandoCamara = true }
                        .frame(maxWidth: .infinity)
                }
                PhotosPicker(selection: $seleccionGaleria, matching: .images) {
                    Label("Galería", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .disabled(detectando)

            if detectando {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("La IA está reconociendo el material…")
                        .foregroundStyle(.secondary)
                }
            } else if let deteccion {
                resultadoIA(deteccion)
            } else if let avisoIA {
                Label(avisoIA, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .font(.subheadline)
            }
        } header: {
            Text("Foto del material")
        } footer: {
            Text("Toma o elige una foto y la IA elegirá el material y su categoría, y sugerirá título y descripción. Revisa los datos antes de enviar.")
        }
    }

    @ViewBuilder
    private func resultadoIA(_ d: DeteccionMaterial) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if d.materialId != nil {
                Label {
                    Text("\(d.material) · \(d.categoria)").fontWeight(.semibold)
                } icon: {
                    Image(systemName: "sparkles").foregroundStyle(Color.ecoVerde)
                }
                Text("Confianza \(d.confianza.etiqueta)").font(.caption).foregroundStyle(.secondary)
            } else {
                Label("No encontré un material del catálogo que coincida"
                      + (d.categoriaSugerida.isEmpty ? "." : " (parece \(d.categoriaSugerida))."),
                      systemImage: "questionmark.circle")
                    .foregroundStyle(.orange)
                Text("Elige el material manualmente.").font(.caption).foregroundStyle(.secondary)
            }
            if !d.queSeVe.isEmpty {
                Text(d.queSeVe).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func procesar(_ imagen: UIImage) {
        guard let jpeg = imagen.jpegParaSubir() else {
            avisoIA = "No se pudo preparar la foto."
            return
        }
        borrador.foto = jpeg
        deteccion = nil
        avisoIA = nil
        detectando = true
        Task {
            defer { detectando = false }
            do {
                let d = try await store.detectarMaterial(foto: jpeg)
                aplicar(d)
                deteccion = d
            } catch {
                #if DEBUG
                print("[IA] Detección por foto falló: \(error)")
                #endif
                avisoIA = "\(error.localizedDescription) Puedes llenar el formulario manualmente; la foto se conserva."
            }
        }
    }

    /// Llena el formulario sin pisar lo que el usuario ya escribió.
    private func aplicar(_ d: DeteccionMaterial) {
        if let id = d.materialId, store.materiales.contains(where: { $0.id == id }) {
            borrador.materialId = id
            if let unidad = d.unidad { borrador.unidad = unidad }
        }
        if borrador.titulo.trimmingCharacters(in: .whitespaces).isEmpty { borrador.titulo = d.titulo }
        if borrador.descripcion.trimmingCharacters(in: .whitespaces).isEmpty { borrador.descripcion = d.descripcion }
        if let estado = d.estadoFisico { borrador.estadoFisico = estado }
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
