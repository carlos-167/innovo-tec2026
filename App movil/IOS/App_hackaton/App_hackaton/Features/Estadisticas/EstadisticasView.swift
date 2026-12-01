//
//  EstadisticasView.swift
//  EcoCircular
//
//  Seis cantidades separadas (publicado ≠ … ≠ aprovechado) y resumen
//  comercial. Las cifras se calculan, nunca se capturan a mano.
//

import Charts
import SwiftUI

struct EstadisticasView: View {
    enum Alcance: String, CaseIterable, Identifiable {
        case mio = "Mis cifras"
        case plataforma = "Plataforma"
        var id: String { rawValue }
    }

    @Environment(AppStore.self) private var store
    @State private var alcance: Alcance = .mio

    private var usuarioId: Int? { store.usuario?.id }

    private var etapas: [CantidadEtapa] {
        switch alcance {
        case .plataforma:
            return Estadisticas.cantidadesPorEtapa(publicaciones: store.publicaciones,
                                                   solicitudes: store.solicitudes,
                                                   operaciones: store.operaciones)
        case .mio:
            guard let id = usuarioId else { return [] }
            return Estadisticas.cantidadesPorEtapa(
                publicaciones: store.publicaciones.filter { $0.usuarioId == id },
                solicitudes: store.solicitudes.filter { $0.solicitanteId == id || $0.generadorId == id },
                operaciones: store.misOperaciones
            )
        }
    }

    private var resumen: ResumenComercial {
        switch alcance {
        case .plataforma: Estadisticas.resumen(operaciones: store.operaciones)
        case .mio: Estadisticas.resumen(operaciones: store.misOperaciones, usuarioId: usuarioId)
        }
    }

    private func kg(_ etapa: RegistroPeso.Etapa) -> Decimal {
        etapas.first { $0.etapa == etapa }?.kg ?? 0
    }

    var body: some View {
        if store.usuario?.planGratuito == true {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    IconoCuadro(sistema: "chart.bar.xaxis", tamano: 56)
                    Text("Las estadísticas son parte de la membresía")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Color.ecoTinta)
                    Text("Con el plan gratuito puedes donar, recibir donaciones y usar el mapa de centros. Activa la membresía para ver tus cifras de impacto y el resumen comercial.")
                        .foregroundStyle(Color.ecoTintaSuave)
                    AvisoPlanGratuito()
                }
                .padding(20)
            }
            .navigationTitle("Estadísticas")
        } else {
            contenido
        }
    }

    private var contenido: some View {
        List {
            Picker("Alcance", selection: $alcance) {
                ForEach(Alcance.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            Section {
                HStack(spacing: 12) {
                    MetricaCard(titulo: "kg publicados", valor: kg(.publicada).numero, icono: "tray.full", tono: .neutro)
                    MetricaCard(titulo: "kg aprovechados", valor: kg(.aprovechada).numero, icono: "leaf.fill", tono: .exito)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section {
                Chart(etapas) { etapa in
                    BarMark(
                        x: .value("kg", etapa.kg.comoDouble),
                        y: .value("Etapa", etapa.etapa.etiqueta)
                    )
                    .foregroundStyle(etapa.etapa == .aprovechada ? Color.ecoVerde : Color.ecoVerde.opacity(0.45))
                    .annotation(position: .trailing) {
                        Text(etapa.kg.numero)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .chartXAxisLabel("kg")
                .frame(height: 240)
                .padding(.vertical, 8)
            } header: {
                Text("Del publicado al aprovechado")
            } footer: {
                Text("Cada barra sale de su propio registro: publicar 1,000 kg no es recuperar 1,000 kg. Solo se suman unidades de masa (kg y t).")
            }

            Section("Resumen comercial") {
                LabeledContent("Operaciones", value: "\(resumen.operacionesTotal)")
                LabeledContent("Activas", value: "\(resumen.operacionesActivas)")
                LabeledContent("Completadas", value: "\(resumen.operacionesCompletadas)")
                LabeledContent("Tasa de cancelación", value: resumen.tasaCancelacion.porcentaje)
                LabeledContent("Valor intermediado (completadas)", value: resumen.valorIntermediado.mxn)
            }
        }
        .navigationTitle("Estadísticas")
    }
}

#Preview {
    NavigationStack { EstadisticasView() }
        .environment(AppStore.preview())
}
