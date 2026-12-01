//
//  CentrosMapaView.swift
//  LÜMA (EcoCircular)
//
//  Mapa de centros de acopio: selector de estado (Hidalgo y CDMX primero),
//  filtro por material, pines por tipo y tarjetas deslizables abajo.
//  Disponible también en el plan gratuito.
//

import MapKit
import SwiftUI

struct CentrosMapaView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL

    @State private var estado = "Hidalgo"
    @State private var material: String?
    @State private var seleccion: Int?
    @State private var posicion: MapCameraPosition = .region(Self.region(de: "Hidalgo"))
    @State private var cargando = false
    @State private var error: String?

    private var centrosDelEstado: [CentroAcopio] {
        store.mapaCentros.centros.filter { $0.estadoGeo == estado }
    }

    private var visibles: [CentroAcopio] {
        centrosDelEstado.filter { material == nil || $0.categorias.contains(material!) }
    }

    private var materiales: [String] {
        Array(Set(centrosDelEstado.flatMap(\.categorias))).sorted()
    }

    var body: some View {
        Map(position: $posicion, selection: $seleccion) {
            ForEach(visibles) { centro in
                Annotation(centro.nombre, coordinate: centro.coordenada, anchor: .bottom) {
                    PinCentro(tipo: centro.tipo, seleccionado: seleccion == centro.id)
                }
                .annotationTitles(.hidden)
                .tag(centro.id)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .safeAreaInset(edge: .top) { controles }
        .safeAreaInset(edge: .bottom) { tarjetas }
        .overlay { if cargando && store.mapaCentros.centros.isEmpty { ProgressView().controlSize(.large) } }
        .navigationTitle("Centros de acopio")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.visible, for: .navigationBar)
        .task { await cargar() }
        .onChange(of: estado) { _, _ in
            material = nil
            seleccion = nil
            encuadrar()
        }
        .onChange(of: material) { _, _ in encuadrar() }
        .onChange(of: seleccion) { _, nuevo in
            guard let nuevo, let centro = visibles.first(where: { $0.id == nuevo }) else { return }
            withAnimation(.smooth) {
                posicion = .region(MKCoordinateRegion(center: centro.coordenada,
                                                      latitudinalMeters: 1_800, longitudinalMeters: 1_800))
            }
        }
        .alertaError($error)
    }

    // MARK: - Controles

    private var controles: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.mapaCentros.entidades, id: \.self) { entidad in
                        ChipMapa(titulo: entidad, activo: estado == entidad) { estado = entidad }
                    }
                }
                .padding(.horizontal, 16)
            }
            if !materiales.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ChipMapa(titulo: "Todos", activo: material == nil) { material = nil }
                        ForEach(materiales, id: \.self) { m in
                            ChipMapa(titulo: m, activo: material == m) { material = m }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }

    @ViewBuilder
    private var tarjetas: some View {
        if visibles.isEmpty && !cargando {
            VStack(alignment: .leading, spacing: 6) {
                Label(centrosDelEstado.isEmpty ? "Aún no hay centros en \(estado)" : "Ningún centro recibe ese material",
                      systemImage: "mappin.slash")
                    .font(.headline)
                    .foregroundStyle(Color.ecoTinta)
                Text(centrosDelEstado.isEmpty
                     ? "El equipo de \(Marca.nombre) los irá agregando. Prueba con otro estado."
                     : "Elige otro material o «Todos».")
                    .font(.subheadline)
                    .foregroundStyle(Color.ecoTintaSuave)
            }
            .tarjetaEco()
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        } else {
            ScrollViewReader { lector in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(visibles) { centro in
                            TarjetaCentro(centro: centro, seleccionado: seleccion == centro.id,
                                          comoLlegar: { comoLlegar(centro) },
                                          llamar: { llamar(centro) })
                                .frame(width: 300)
                                .onTapGesture { seleccion = centro.id }
                                .id(centro.id)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, 16)
                }
                .scrollTargetBehavior(.viewAligned)
                .onChange(of: seleccion) { _, nuevo in
                    if let nuevo { withAnimation { lector.scrollTo(nuevo, anchor: .center) } }
                }
            }
            .padding(.bottom, 8)
        }
    }

    // MARK: - Acciones

    private func cargar() async {
        cargando = true
        defer { cargando = false }
        do {
            try await store.cargarCentros()
            if !store.mapaCentros.entidades.contains(estado), let primera = store.mapaCentros.entidades.first {
                estado = primera
            }
            encuadrar()
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Ajusta la cámara a los centros visibles o, si no hay, a la vista del estado.
    private func encuadrar() {
        let puntos = visibles.map(\.coordenada)
        withAnimation(.smooth) {
            if puntos.count == 1 {
                posicion = .region(MKCoordinateRegion(center: puntos[0], latitudinalMeters: 4_000, longitudinalMeters: 4_000))
            } else if puntos.count > 1 {
                let lats = puntos.map(\.latitude), lngs = puntos.map(\.longitude)
                let centro = CLLocationCoordinate2D(latitude: (lats.min()! + lats.max()!) / 2,
                                                    longitude: (lngs.min()! + lngs.max()!) / 2)
                let span = MKCoordinateSpan(latitudeDelta: max((lats.max()! - lats.min()!) * 1.5, 0.02),
                                            longitudeDelta: max((lngs.max()! - lngs.min()!) * 1.5, 0.02))
                posicion = .region(MKCoordinateRegion(center: centro, span: span))
            } else {
                posicion = .region(Self.region(de: estado))
            }
        }
    }

    private func comoLlegar(_ centro: CentroAcopio) {
        let destino = MKMapItem(placemark: MKPlacemark(coordinate: centro.coordenada))
        destino.name = centro.nombre
        destino.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }

    private func llamar(_ centro: CentroAcopio) {
        let numero = centro.telefono.filter { $0.isNumber || $0 == "+" }
        if let url = URL(string: "tel:\(numero)") { openURL(url) }
    }

    /// Vista inicial de los estados en los que se enfoca LÜMA.
    static func region(de estado: String) -> MKCoordinateRegion {
        switch estado {
        case "Ciudad de México":
            MKCoordinateRegion(center: .init(latitude: 19.38, longitude: -99.14),
                               span: .init(latitudeDelta: 0.35, longitudeDelta: 0.35))
        case "Hidalgo":
            MKCoordinateRegion(center: .init(latitude: 20.48, longitude: -98.86),
                               span: .init(latitudeDelta: 2.4, longitudeDelta: 2.4))
        default:
            MKCoordinateRegion(center: .init(latitude: 23.6, longitude: -102.5),
                               span: .init(latitudeDelta: 18, longitudeDelta: 18))
        }
    }
}

// MARK: - Componentes

extension CentroAcopio.Tipo {
    var color: Color {
        switch self {
        case .acopio: .ecoVerde
        case .recicladora: .ecoNaranja
        case .puntoLimpio: .ecoAzul
        case .alimentos: Color(hex: 0xC98A1B)
        }
    }
}

private struct ChipMapa: View {
    let titulo: String
    let activo: Bool
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            Text(titulo)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(activo ? Color.white : Color.ecoTinta)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(activo ? Color.ecoProfundo : Color.ecoSuperficie, in: .capsule)
                .overlay(Capsule().stroke(activo ? Color.clear : Color.ecoBorde))
        }
        .buttonStyle(.plain)
        .animation(.snappy, value: activo)
    }
}

private struct PinCentro: View {
    let tipo: CentroAcopio.Tipo
    let seleccionado: Bool

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: tipo.icono)
                .font(.system(size: seleccionado ? 17 : 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: seleccionado ? 44 : 36, height: seleccionado ? 44 : 36)
                .background(tipo.color, in: .circle)
                .overlay(Circle().stroke(.white, lineWidth: 3))
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
            Image(systemName: "triangle.fill")
                .font(.system(size: 10))
                .foregroundStyle(tipo.color)
                .rotationEffect(.degrees(180))
                .offset(y: -3)
        }
        .animation(.snappy, value: seleccionado)
        .accessibilityLabel(tipo.etiqueta)
    }
}

private struct TarjetaCentro: View {
    let centro: CentroAcopio
    let seleccionado: Bool
    let comoLlegar: () -> Void
    let llamar: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(centro.tipo.etiqueta, systemImage: centro.tipo.icono)
                .font(.caption.weight(.bold))
                .foregroundStyle(centro.tipo.color)
            Text(centro.nombre)
                .font(.headline)
                .foregroundStyle(Color.ecoTinta)
                .lineLimit(2)
            Text("\(centro.direccion), \(centro.municipio)")
                .font(.subheadline)
                .foregroundStyle(Color.ecoTintaSuave)
                .lineLimit(2)
            if !centro.horario.isEmpty {
                Label(centro.horario, systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(Color.ecoTinta)
            }
            if !centro.categorias.isEmpty {
                Text("Recibe: " + centro.categorias.joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(Color.ecoTintaSuave)
                    .lineLimit(2)
            }
            HStack(spacing: 8) {
                Button(action: comoLlegar) {
                    Label("Cómo llegar", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .foregroundStyle(.white)
                        .background(Color.ecoProfundo, in: .rect(cornerRadius: 12))
                }
                if !centro.telefono.isEmpty {
                    Button(action: llamar) {
                        Image(systemName: "phone.fill")
                            .frame(width: 44, height: 40)
                            .foregroundStyle(Color.ecoProfundo)
                            .background(Color.ecoMenta, in: .rect(cornerRadius: 12))
                    }
                    .accessibilityLabel("Llamar")
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .tarjetaEco(padding: 16, radio: 20)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(seleccionado ? centro.tipo.color : .clear, lineWidth: 2))
    }
}

#Preview {
    NavigationStack { CentrosMapaView() }
        .environment(AppStore.preview())
}
