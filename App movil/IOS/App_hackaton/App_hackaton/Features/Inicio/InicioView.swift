//
//  InicioView.swift
//  LÜMA (EcoCircular)
//
//  Saludo, actividad circular, acciones rápidas, publicaciones cercanas e impacto.
//

import SwiftUI

struct InicioView: View {
    @Environment(AppStore.self) private var store
    /// Cambia de pestaña (p. ej. ir a Explorar o Publicar).
    var irA: (MainTabView.Pestana) -> Void = { _ in }

    private var operacionesActivas: Int {
        store.misOperaciones.filter { $0.estado.esActiva }.count
    }

    private var pendientes: Int {
        store.solicitudesPorResponder.count + store.entregasPorConfirmar.count
    }

    private var kgAprovechados: Decimal {
        Estadisticas.cantidadesPorEtapa(publicaciones: [], solicitudes: [], operaciones: store.misOperaciones)
            .first { $0.etapa == .aprovechada }?.kg ?? 0
    }

    private var cercanas: [Publicacion] {
        Array(store.publicacionesVisibles.filter { $0.usuarioId != store.usuario?.id }.prefix(3))
    }

    private var fecha: String {
        Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "es_MX")))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                EncabezadoEco(titulo: "Hola, \(store.usuario?.nombre.components(separatedBy: " ").first ?? "")",
                              supertitulo: fecha)

                estadoConexion
                tarjetaActividad
                accionesRapidas
                AccesoCentros()
                if store.usuario?.planGratuito == true { AvisoPlanGratuito() }
                seccionCercanas
                impacto
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color.ecoFondo)
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await store.refrescar() }
    }

    // MARK: Secciones

    private var estadoConexion: some View {
        Button {
            Task { await store.refrescar() }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: store.errorDeCarga == nil ? "wifi" : "wifi.exclamationmark")
                Text(store.cargando ? "Actualizando…"
                     : store.errorDeCarga == nil ? "Conectada · Todo está actualizado" : "Sin conexión · Toca para reintentar")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
            }
            .foregroundStyle(store.errorDeCarga == nil ? Color.ecoProfundo : Color.ecoNaranja)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(store.errorDeCarga == nil ? Color.ecoMenta : Color.ecoNaranjaSuave, in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private var tarjetaActividad: some View {
        NavigationLink(value: Ruta.estadisticas) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("TU ACTIVIDAD CIRCULAR")
                        .font(.caption.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(.white.opacity(0.7))
                    Text("\(operacionesActivas) operaciones activas")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(pendientes == 1 ? "1 acción espera tu respuesta" : "\(pendientes) acciones esperan tu respuesta")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                }
                Spacer(minLength: 0)
                ZStack {
                    Circle().stroke(.white.opacity(0.15), lineWidth: 8)
                    Circle().stroke(.white.opacity(0.6), lineWidth: 1)
                    VStack(spacing: 0) {
                        Text(kgAprovechados.formatted(.number.precision(.fractionLength(0))))
                            .font(.title2.bold())
                            .monospacedDigit()
                            .minimumScaleFactor(0.5)
                        Text("kg").font(.caption2)
                    }
                    .foregroundStyle(.white)
                    .padding(8)
                }
                .frame(width: 92, height: 92)
                .accessibilityLabel("\(kgAprovechados.numero) kilogramos aprovechados")
            }
            .padding(22)
            .background(Color.ecoProfundo, in: .rect(cornerRadius: 24))
            .shadow(color: Color.ecoProfundo.opacity(0.25), radius: 14, y: 8)
        }
        .buttonStyle(.plain)
    }

    private var accionesRapidas: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("¿Qué necesitas hacer?")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.ecoTinta)
            HStack(spacing: 12) {
                AccionRapida(titulo: "Publicar\nmaterial", icono: "plus") { irA(.publicar) }
                AccionRapida(titulo: "Encontrar\nmateriales", icono: "magnifyingglass") { irA(.explorar) }
                AccionRapida(titulo: "Rescate de\nalimentos", icono: "fork.knife",
                             color: .ecoNaranja, fondo: .ecoNaranjaSuave) { irA(.explorar) }
            }
        }
    }

    @ViewBuilder
    private var seccionCercanas: some View {
        if !cercanas.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Cerca de ti")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.ecoTinta)
                    Spacer()
                    Button("Ver todo") { irA(.explorar) }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ecoVerde)
                }
                ForEach(cercanas) { pub in
                    NavigationLink(value: Ruta.publicacion(pub.id)) {
                        TarjetaPublicacion(publicacion: pub)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var impacto: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "leaf")
                .font(.title3)
                .foregroundStyle(Color.ecoProfundo)
            VStack(alignment: .leading, spacing: 4) {
                Text("Tu impacto")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ecoProfundo)
                Text("Has evitado que \(kgAprovechados.numero) kg de recursos lleguen a disposición final.")
                    .font(.footnote)
                    .foregroundStyle(Color.ecoTintaSuave)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ecoMenta.opacity(0.6), in: .rect(cornerRadius: 20))
    }
}

/// Tarjeta de acción rápida (Publicar, Encontrar, Rescate).
private struct AccionRapida: View {
    let titulo: String
    let icono: String
    var color: Color = .ecoVerde
    var fondo: Color = .ecoMenta
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            VStack(alignment: .leading, spacing: 14) {
                IconoCuadro(sistema: icono, color: color, fondo: fondo)
                Text(titulo)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ecoTinta)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2, reservesSpace: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.ecoSuperficie, in: .rect(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.ecoBorde))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    NavigationStack { InicioView().destinosEco() }
        .environment(AppStore.preview())
}
