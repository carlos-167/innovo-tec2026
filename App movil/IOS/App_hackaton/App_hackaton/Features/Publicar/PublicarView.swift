//
//  PublicarView.swift
//  LÜMA (EcoCircular)
//
//  Punto de entrada para publicar material o alimento y ver lo publicado.
//

import SwiftUI

struct PublicarView: View {
    @Environment(AppStore.self) private var store
    @State private var formulario: Formulario?

    enum Formulario: String, Identifiable {
        case material, alimento
        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                EncabezadoEco(titulo: "Publicar")

                if store.usuario?.puedePublicar == true {
                    opciones
                    misPublicaciones
                    misAlimentos
                } else {
                    ContentUnavailableView(
                        "Tu cuenta no publica recursos",
                        systemImage: "person.badge.key",
                        description: Text("Con el rol de comprador puedes explorar y solicitar materiales.")
                    )
                    .padding(.vertical, 40)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color.ecoFondo)
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await store.refrescar() }
        .sheet(item: $formulario) { tipo in
            switch tipo {
            case .material: PublicarMaterialForm()
            case .alimento: PublicarAlimentoForm()
            }
        }
    }

    private var opciones: some View {
        VStack(spacing: 12) {
            OpcionPublicar(icono: "shippingbox", titulo: "Publicar material",
                           detalle: "Residuos o productos aprovechables") { formulario = .material }
            OpcionPublicar(icono: "fork.knife", titulo: "Publicar alimento",
                           detalle: store.usuario?.puedePublicarAlimentos == true
                               ? "Excedentes para donar o vender con descuento"
                               : "Requiere un establecimiento verificado",
                           color: .ecoNaranja, fondo: .ecoNaranjaSuave) { formulario = .alimento }
                .disabled(store.usuario?.puedePublicarAlimentos != true)
        }
    }

    @ViewBuilder
    private var misPublicaciones: some View {
        Text("Mis publicaciones").estiloSeccion().padding(.top, 8)
        if store.misPublicaciones.isEmpty {
            Text("Todavía no publicas nada.")
                .font(.subheadline)
                .foregroundStyle(Color.ecoTintaSuave)
        }
        ForEach(store.misPublicaciones) { pub in
            NavigationLink(value: Ruta.publicacion(pub.id)) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        Text(pub.titulo)
                            .font(.headline)
                            .foregroundStyle(Color.ecoTinta)
                            .lineLimit(2)
                        Spacer()
                        StatusBadge(pub.estado)
                    }
                    Text("\(pub.cantidadDisponible.con(pub.unidad)) disponibles de \(pub.cantidadTotal.con(pub.unidad))")
                        .font(.subheadline)
                        .foregroundStyle(Color.ecoTintaSuave)
                    let pendientes = store.solicitudesAbiertas(de: pub.id).count
                    if pendientes > 0 {
                        Label("\(pendientes) solicitud(es) por responder", systemImage: "tray.and.arrow.down")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.ecoNaranja)
                    }
                }
                .tarjetaEco()
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var misAlimentos: some View {
        if !store.misAlimentos.isEmpty {
            Text("Mis alimentos").estiloSeccion().padding(.top, 8)
            ForEach(store.misAlimentos) { alimento in
                NavigationLink(value: Ruta.alimento(alimento.id)) {
                    AlimentoFila(alimento: alimento).tarjetaEco()
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct OpcionPublicar: View {
    let icono: String
    let titulo: String
    let detalle: String
    var color: Color = .ecoVerde
    var fondo: Color = .ecoMenta
    let accion: () -> Void

    @Environment(\.isEnabled) private var habilitado

    var body: some View {
        Button(action: accion) {
            HStack(spacing: 16) {
                IconoCuadro(sistema: icono, color: color, fondo: fondo, tamano: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text(titulo)
                        .font(.headline)
                        .foregroundStyle(Color.ecoTinta)
                    Text(detalle)
                        .font(.footnote)
                        .foregroundStyle(Color.ecoTintaSuave)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(color)
            }
            .tarjetaEco()
            .opacity(habilitado ? 1 : 0.55)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    NavigationStack { PublicarView().destinosEco() }
        .environment(AppStore.preview())
}
