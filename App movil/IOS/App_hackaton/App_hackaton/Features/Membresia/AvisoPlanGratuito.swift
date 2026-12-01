//
//  AvisoPlanGratuito.swift
//  LÜMA (EcoCircular)
//
//  Tarjeta que recuerda qué incluye el plan gratuito y abre la membresía.
//

import SwiftUI

struct AvisoPlanGratuito: View {
    var texto = "Plan gratuito: donaciones y mapa de centros."
    @State private var mostrando = false

    var body: some View {
        Button { mostrando = true } label: {
            HStack(spacing: 12) {
                IconoCuadro(sistema: "gift", color: .ecoNaranja, fondo: .ecoNaranjaSuave, tamano: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(texto)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ecoTinta)
                    Text("Activa la membresía para vender, comprar e intercambiar")
                        .font(.caption)
                        .foregroundStyle(Color.ecoTintaSuave)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Color.ecoTintaSuave)
            }
            .tarjetaEco(padding: 14, radio: 18)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $mostrando) { MembresiaView() }
    }
}

/// Acceso al mapa de centros de acopio (Inicio y Explorar).
struct AccesoCentros: View {
    var body: some View {
        NavigationLink(value: Ruta.centros) {
            HStack(spacing: 14) {
                IconoCuadro(sistema: "map.fill", color: .white, fondo: .ecoVerde, tamano: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Centros de acopio")
                        .font(.headline)
                        .foregroundStyle(Color.ecoTinta)
                    Text("Mapa de Hidalgo y CDMX · dónde llevar tus residuos")
                        .font(.caption)
                        .foregroundStyle(Color.ecoTintaSuave)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Color.ecoTintaSuave)
            }
            .tarjetaEco(padding: 14, radio: 18)
        }
        .buttonStyle(.plain)
    }
}
