//
//  App_hackatonApp.swift
//  App_hackaton
//
//  Created by Jonathan Kevin on 30/11/26.
//

import SwiftUI

@main
struct App_hackatonApp: App {
    /// Para conectar Django basta con cambiar el repositorio por la implementación de API.
    @State private var store = AppStore(repositorio: InMemoryEcoRepository())

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .tint(.ecoVerde)
                // Los mockups de LÜMA son en modo claro.
                .preferredColorScheme(.light)
        }
    }
}
