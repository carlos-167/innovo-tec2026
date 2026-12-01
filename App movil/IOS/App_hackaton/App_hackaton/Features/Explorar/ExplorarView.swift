//
//  ExplorarView.swift
//  LÜMA (EcoCircular)
//
//  Buscador, selector Materiales · Productos · Alimentos, filtros y tarjetas.
//

import SwiftUI

struct ExplorarView: View {
    enum Seccion: String, CaseIterable, Identifiable {
        case materiales = "Materiales"
        case productos = "Productos"
        case alimentos = "Alimentos"
        var id: String { rawValue }
    }

    enum Orden: String, CaseIterable, Identifiable {
        case recientes = "Más recientes"
        case menorPrecio = "Menor precio"
        case mayorCantidad = "Mayor cantidad"
        var id: String { rawValue }
    }

    @Environment(AppStore.self) private var store
    @State private var seccion: Seccion = .materiales
    @State private var busqueda = ""
    @State private var modalidad: Modalidad?
    @State private var municipio: String?
    @State private var orden: Orden = .recientes

    private var municipios: [String] {
        Array(Set(store.publicacionesVisibles.map(\.municipio).filter { !$0.isEmpty })).sorted()
    }

    private var publicacionesFiltradas: [Publicacion] {
        let lista = store.publicacionesVisibles.filter { pub in
            let esProducto = pub.material.clasificacion == .reutilizable
            return (seccion == .productos) == esProducto
                && (modalidad == nil || pub.modalidad == modalidad)
                && (municipio == nil || pub.municipio == municipio)
                && coincide(pub.titulo, pub.material.nombre, pub.material.categoria, pub.municipio, pub.oferente)
        }
        switch orden {
        case .recientes: return lista.sorted { $0.creadaEn > $1.creadaEn }
        case .menorPrecio: return lista.sorted { $0.precioUnitario < $1.precioUnitario }
        case .mayorCantidad: return lista.sorted { $0.cantidadDisponible > $1.cantidadDisponible }
        }
    }

    private var alimentosFiltrados: [PublicacionAlimento] {
        store.alimentos
            .filter { $0.estado != .borrador && $0.estado != .cancelado }
            .filter { coincide($0.nombre, $0.categoria, $0.establecimiento) }
            // Disponibles primero; vencidos al final.
            .sorted { $0.puedeSolicitarse() && !$1.puedeSolicitarse() }
    }

    private var totalResultados: Int {
        seccion == .alimentos ? alimentosFiltrados.count : publicacionesFiltradas.count
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                EncabezadoEco(titulo: "Explorar")
                if store.usuario?.planGratuito == true {
                    AvisoPlanGratuito(texto: "Plan gratuito: aquí ves solo donaciones.")
                }
                buscador
                SelectorSegmentado(opciones: Seccion.allCases, seleccion: $seccion) { $0.rawValue }
                if seccion != .alimentos { filtros }

                HStack {
                    Text(totalResultados == 1 ? "1 resultado" : "\(totalResultados) resultados")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ecoTinta)
                    Spacer()
                    if seccion != .alimentos {
                        Text(orden.rawValue)
                            .font(.footnote)
                            .foregroundStyle(Color.ecoTintaSuave)
                    }
                }

                if seccion == .alimentos {
                    if alimentosFiltrados.isEmpty { vacio }
                    ForEach(alimentosFiltrados) { alimento in
                        NavigationLink(value: Ruta.alimento(alimento.id)) {
                            TarjetaAlimento(alimento: alimento)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    if publicacionesFiltradas.isEmpty { vacio }
                    ForEach(publicacionesFiltradas) { pub in
                        NavigationLink(value: Ruta.publicacion(pub.id)) {
                            TarjetaPublicacion(publicacion: pub)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color.ecoFondo)
        .toolbar(.hidden, for: .navigationBar)
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await store.refrescar() }
        .animation(.snappy, value: seccion)
    }

    private var buscador: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.title3)
                .foregroundStyle(Color.ecoTintaSuave)
            TextField("¿Qué recurso buscas?", text: $busqueda)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !busqueda.isEmpty {
                Button { busqueda = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.ecoTintaSuave)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Borrar búsqueda")
            }
            Image(systemName: "line.3.horizontal.decrease")
                .foregroundStyle(Color.ecoVerde)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 58)
        .background(Color.ecoSuperficie, in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.ecoBorde))
    }

    private var filtros: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                Menu {
                    Picker("Ubicación", selection: $municipio) {
                        Text("Todas").tag(String?.none)
                        ForEach(municipios, id: \.self) { Text($0).tag(Optional($0)) }
                    }
                } label: {
                    ChipFiltro(texto: municipio ?? "Ubicación", activo: municipio != nil)
                }
                Menu {
                    Picker("Modalidad", selection: $modalidad) {
                        Text("Todas").tag(Modalidad?.none)
                        ForEach(Modalidad.allCases) { Text($0.etiqueta).tag(Optional($0)) }
                    }
                } label: {
                    ChipFiltro(texto: modalidad?.etiqueta ?? "Modalidad", activo: modalidad != nil)
                }
                Menu {
                    Picker("Ordenar", selection: $orden) {
                        ForEach(Orden.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    ChipFiltro(texto: "Ordenar", activo: orden != .recientes)
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private var vacio: some View {
        Group {
            if busqueda.isEmpty {
                ContentUnavailableView("Sin resultados por ahora", systemImage: "shippingbox",
                                       description: Text("Prueba con otros filtros o vuelve más tarde."))
            } else {
                ContentUnavailableView.search(text: busqueda)
            }
        }
        .padding(.vertical, 24)
    }

    private func coincide(_ textos: String...) -> Bool {
        let termino = busqueda.trimmingCharacters(in: .whitespaces)
        guard !termino.isEmpty else { return true }
        return textos.contains { $0.localizedStandardContains(termino) }
    }
}

// MARK: - Tarjetas

/// Ilustración de la tarjeta: color e ícono por categoría (las fotos llegarán con la API).
struct PortadaCategoria: View {
    let categoria: String
    var alto: CGFloat = 150

    private var icono: String {
        switch categoria {
        case "Plásticos": "waterbottle"
        case "Papel y cartón": "shippingbox"
        case "Metales": "cylinder"
        case "Vidrio": "wineglass"
        case "Textiles": "tshirt"
        case "Madera": "square.stack.3d.up"
        case "Electrónicos": "desktopcomputer"
        case "Orgánicos": "leaf"
        case "Construcción": "building.2"
        case "Panadería": "birthday.cake"
        case "Frutas": "carrot"
        case "Lácteos": "drop"
        default: "arrow.3.trianglepath"
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.ecoMenta, Color.ecoMenta.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: icono)
                .font(.system(size: alto * 0.36, weight: .light))
                .foregroundStyle(Color.ecoVerde.opacity(0.55))
        }
        .frame(height: alto)
        .frame(maxWidth: .infinity)
    }
}

/// Portada de tarjeta: la foto real si existe; mientras carga o si no hay, la ilustración de la categoría.
struct PortadaFoto: View {
    let url: URL?
    let categoria: String
    var alto: CGFloat = 150

    var body: some View {
        PortadaCategoria(categoria: categoria, alto: alto)
            .overlay {
                if let url {
                    AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { fase in
                        if let imagen = fase.image {
                            imagen.resizable().scaledToFill()
                        }
                    }
                }
            }
            .frame(height: alto)
            .frame(maxWidth: .infinity)
            .clipped()
    }
}

/// Tarjeta de publicación de los mockups: portada, precio, favorito, título, lugar, cantidad y oferente.
struct TarjetaPublicacion: View {
    let publicacion: Publicacion

    private var etiqueta: (String, Tono) {
        publicacion.modalidad == .venta
            ? ("\(publicacion.precioUnitario.mxn) / \(publicacion.unidad.simbolo)", .exito)
            : (publicacion.modalidad.etiqueta, .aviso)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PortadaFoto(url: publicacion.fotoURL, categoria: publicacion.material.categoria)
                .overlay(alignment: .bottomLeading) {
                    ChipEtiqueta(texto: etiqueta.0, tono: etiqueta.1).padding(14)
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "heart")
                        .font(.title3)
                        .foregroundStyle(Color.ecoTinta)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.9), in: .circle)
                        .padding(12)
                        .accessibilityHidden(true)
                }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(publicacion.titulo)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.ecoTinta)
                        .lineLimit(2)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Color.ecoTinta)
                }
                Label(publicacion.ubicacion.isEmpty ? publicacion.material.nombre : publicacion.ubicacion,
                      systemImage: "mappin.and.ellipse")
                    .font(.subheadline)
                    .foregroundStyle(Color.ecoTintaSuave)
                Divider().overlay(Color.ecoBorde).padding(.vertical, 6)
                HStack {
                    Text(publicacion.cantidadDisponible.con(publicacion.unidad))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(Color.ecoVerde)
                    Spacer()
                    Text(publicacion.oferente)
                        .font(.subheadline)
                        .foregroundStyle(Color.ecoTintaSuave)
                        .lineLimit(1)
                }
            }
            .padding(18)
        }
        .background(Color.ecoSuperficie)
        .clipShape(.rect(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.ecoBorde))
        .accessibilityElement(children: .combine)
    }
}

/// Tarjeta de alimento: la caducidad se destaca y los vencidos se ven bloqueados.
struct TarjetaAlimento: View {
    let alimento: PublicacionAlimento

    var body: some View {
        let estado = alimento.estadoEfectivo()
        VStack(alignment: .leading, spacing: 0) {
            PortadaFoto(url: alimento.fotoURL, categoria: alimento.categoria, alto: 120)
                .overlay(alignment: .bottomLeading) {
                    ChipEtiqueta(texto: alimento.modalidad == .donacion ? "Donación" : "\(alimento.precioUnitario.mxn) / \(alimento.unidad.simbolo)",
                                 tono: alimento.modalidad == .donacion ? .aviso : .exito)
                        .padding(14)
                }
                .overlay(alignment: .topTrailing) {
                    StatusBadge(estado).padding(12)
                }
                .saturation(estado == .vencido ? 0 : 1)

            VStack(alignment: .leading, spacing: 8) {
                Text(alimento.nombre)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.ecoTinta)
                FechasAlimentoTexto(alimento: alimento).font(.subheadline)
                Divider().overlay(Color.ecoBorde).padding(.vertical, 6)
                HStack {
                    Text(alimento.cantidad.con(alimento.unidad))
                        .font(.headline)
                        .foregroundStyle(Color.ecoVerde)
                    Spacer()
                    Text(alimento.establecimiento)
                        .font(.subheadline)
                        .foregroundStyle(Color.ecoTintaSuave)
                        .lineLimit(1)
                }
            }
            .padding(18)
        }
        .background(Color.ecoSuperficie)
        .clipShape(.rect(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.ecoBorde))
        .opacity(estado == .vencido ? 0.75 : 1)
        .accessibilityElement(children: .combine)
    }
}

/// Fila compacta de alimento (listas de «Mis alimentos»).
struct AlimentoFila: View {
    let alimento: PublicacionAlimento

    var body: some View {
        let estado = alimento.estadoEfectivo()
        HStack(alignment: .top, spacing: 12) {
            IconoCuadro(sistema: alimento.conservacion?.icono ?? "fork.knife",
                        color: estado == .vencido ? .ecoAlerta : .ecoNaranja,
                        fondo: estado == .vencido ? Color.ecoAlerta.opacity(0.12) : .ecoNaranjaSuave, tamano: 44)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(alimento.nombre).font(.headline).foregroundStyle(Color.ecoTinta)
                    Spacer()
                    StatusBadge(estado)
                }
                Text("\(alimento.cantidad.con(alimento.unidad)) · \(alimento.modalidad.etiqueta)")
                    .font(.subheadline)
                    .foregroundStyle(Color.ecoTintaSuave)
                FechasAlimentoTexto(alimento: alimento).font(.footnote)
            }
        }
        .padding(.vertical, 2)
    }
}

/// La caducidad se destaca; el consumo preferente se muestra como dato informativo.
struct FechasAlimentoTexto: View {
    let alimento: PublicacionAlimento

    var body: some View {
        if let caducidad = alimento.fechaCaducidad {
            Label("Caduca: \(caducidad.formatted(date: .abbreviated, time: .omitted))", systemImage: "exclamationmark.triangle")
                .foregroundStyle(alimento.estaCaducado() ? Color.ecoAlerta : Color.ecoNaranja)
        } else if let preferente = alimento.fechaConsumoPreferente {
            Label("Consumo preferente: \(preferente.formatted(date: .abbreviated, time: .omitted))", systemImage: "calendar")
                .foregroundStyle(Color.ecoTintaSuave)
        }
    }
}

#Preview {
    NavigationStack { ExplorarView().destinosEco() }
        .environment(AppStore.preview())
}
