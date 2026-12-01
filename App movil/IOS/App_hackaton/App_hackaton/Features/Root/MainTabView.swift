//
//  MainTabView.swift
//  LÜMA (EcoCircular)
//
//  Barra de pestañas nativa: en iOS 26+ el sistema la dibuja con Liquid Glass
//  y se minimiza al desplazarse. Las pantallas raíz ocultan la barra de
//  navegación y usan su propio encabezado (EncabezadoEco).
//

import SwiftUI

struct MainTabView: View {
    enum Pestana: Hashable {
        case inicio, explorar, publicar, operaciones, perfil
    }

    @Environment(AppStore.self) private var store
    @State private var seleccion: Pestana = .inicio

    var body: some View {
        TabView(selection: $seleccion) {
            Tab("Inicio", systemImage: "house", value: .inicio) {
                NavigationStack { InicioView(irA: { seleccion = $0 }).destinosEco() }
            }
            Tab("Explorar", systemImage: "magnifyingglass", value: .explorar) {
                NavigationStack { ExplorarView().destinosEco() }
            }
            Tab("Publicar", systemImage: "plus.circle", value: .publicar) {
                NavigationStack { PublicarView().destinosEco() }
            }
            Tab("Operaciones", systemImage: "arrow.left.arrow.right", value: .operaciones) {
                NavigationStack { OperacionesView().destinosEco() }
            }
            .badge(store.solicitudesPorResponder.count + store.entregasPorConfirmar.count)
            Tab("Perfil", systemImage: "person.crop.circle", value: .perfil) {
                NavigationStack { PerfilView(irA: { seleccion = $0 }).destinosEco() }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tint(Color.ecoVerde)
        .task { await store.refrescar() }
    }
}

#Preview {
    MainTabView()
        .environment(AppStore.preview())
}
