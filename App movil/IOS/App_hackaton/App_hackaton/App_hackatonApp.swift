//
//  App_hackatonApp.swift
//  App_hackaton
//
//  Created by Jonathan Kevin on 30/11/26.
//

import SwiftUI

@main
struct App_hackatonApp: App {
    /// Datos reales desde la API de Django. Las cuentas de demostración usan datos estáticos.
    @State private var store = AppStore(repositorio: APIEcoRepository())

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
