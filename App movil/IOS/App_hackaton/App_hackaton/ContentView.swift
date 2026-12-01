//
//  ContentView.swift
//  App_hackaton
//
//  Created by Jonathan Kevin on 30/11/26.
//
//  Raíz: muestra el inicio de sesión o las pestañas principales.
//

import SwiftUI

struct ContentView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        Group {
            if store.restaurandoSesion {
                ZStack {
                    Color.ecoProfundo.ignoresSafeArea()
                    VStack(spacing: 16) {
                        LogoMarca(tamano: 64)
                        ProgressView().tint(.white)
                    }
                }
            } else if store.usuario == nil {
                LoginView()
                    .transition(.opacity)
            } else {
                MainTabView()
                    .transition(.opacity)
            }
        }
        .animation(.default, value: store.usuario?.id)
        .task { await store.restaurarSesion() }
    }
}

#Preview("Sin sesión") {
    ContentView()
        .environment(AppStore(repositorio: InMemoryEcoRepository()))
        .tint(.ecoVerde)
}

#Preview("Con sesión") {
    ContentView()
        .environment(AppStore.preview())
        .tint(.ecoVerde)
}
