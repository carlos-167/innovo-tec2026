//
//  OperacionesView.swift
//  LÜMA (EcoCircular)
//
//  Mis operaciones: Activas · Solicitudes · Finalizadas, cada tarjeta con su
//  estado y la próxima acción.
//

import SwiftUI

struct OperacionesView: View {
    enum Filtro: String, CaseIterable, Identifiable {
        case activas = "Activas"
        case solicitudes = "Solicitudes"
        case finalizadas = "Finalizadas"
        var id: String { rawValue }
    }

    @Environment(AppStore.self) private var store
    @State private var filtro: Filtro = .activas
    @State private var solicitudPorAceptar: Solicitud?
    @State private var error: String?

    private var operaciones: [Operacion] {
        store.misOperaciones.filter { filtro == .activas ? $0.estado.esActiva : !$0.estado.esActiva }
    }

    private var enviadas: [Solicitud] {
        store.solicitudesEnviadas.filter { $0.estado != .aceptada }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                EncabezadoEco(titulo: "Mis operaciones")
                SelectorSegmentado(opciones: Filtro.allCases, seleccion: $filtro) { opcion in
                    opcion == .solicitudes && !store.solicitudesPorResponder.isEmpty
                        ? "\(opcion.rawValue) (\(store.solicitudesPorResponder.count))"
                        : opcion.rawValue
                }

                switch filtro {
                case .activas, .finalizadas: listaOperaciones
                case .solicitudes: listaSolicitudes
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color.ecoFondo)
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await store.refrescar() }
        .sheet(item: $solicitudPorAceptar) { AceptarSolicitudSheet(solicitud: $0) }
        .alertaError($error)
    }

    @ViewBuilder
    private var listaOperaciones: some View {
        Text(operaciones.count == 1 ? "1 operación" : "\(operaciones.count) operaciones")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.ecoTinta)

        ForEach(operaciones) { operacion in
            NavigationLink(value: Ruta.operacion(operacion.id)) {
                TarjetaOperacion(operacion: operacion)
            }
            .buttonStyle(.plain)
        }

        if operaciones.isEmpty {
            ContentUnavailableView(filtro == .activas ? "Sin operaciones activas" : "Sin operaciones cerradas",
                                   systemImage: "arrow.left.arrow.right")
                .padding(.vertical, 24)
        } else if filtro == .activas && store.entregasPorConfirmar.isEmpty {
            Label("No tienes acciones vencidas. Todo está al día.", systemImage: "checkmark")
                .font(.footnote)
                .foregroundStyle(Color.ecoTintaSuave)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
        }
    }

    @ViewBuilder
    private var listaSolicitudes: some View {
        if !store.solicitudesPorResponder.isEmpty {
            Text("Por responder").estiloSeccion().padding(.top, 4)
            ForEach(store.solicitudesPorResponder) { solicitud in
                SolicitudRecibidaFila(solicitud: solicitud) {
                    solicitudPorAceptar = solicitud
                } rechazar: {
                    Task {
                        do { try await store.rechazarSolicitud(solicitud.id) }
                        catch { self.error = error.localizedDescription }
                    }
                }
                .tarjetaEco()
            }
        }

        if !enviadas.isEmpty {
            Text("Mis solicitudes").estiloSeccion().padding(.top, 4)
            ForEach(enviadas) { solicitud in
                NavigationLink(value: Ruta.publicacion(solicitud.publicacionId)) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("SOLICITUD #\(solicitud.id)")
                                .font(.caption.weight(.semibold)).tracking(0.6)
                                .foregroundStyle(Color.ecoTintaSuave)
                            Spacer()
                            StatusBadge(solicitud.estado)
                        }
                        Text(solicitud.publicacionTitulo)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Color.ecoTinta)
                        Text(solicitud.cantidadSolicitada.con(solicitud.unidad))
                            .font(.headline)
                            .foregroundStyle(Color.ecoTinta)
                    }
                    .tarjetaEco()
                }
                .buttonStyle(.plain)
            }
        }

        if store.solicitudesPorResponder.isEmpty && enviadas.isEmpty {
            ContentUnavailableView("Sin solicitudes pendientes", systemImage: "tray")
                .padding(.vertical, 24)
        }
    }
}

// MARK: - Tarjeta de operación

/// Tarjeta del mockup: folio, estado, material, contraparte, cantidad y próxima acción.
struct TarjetaOperacion: View {
    let operacion: Operacion
    @Environment(AppStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("FOLIO \(operacion.folio)")
                    .font(.caption.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(Color.ecoTintaSuave)
                Spacer()
                StatusBadge(operacion.estado)
            }
            Text(operacion.publicacionTitulo)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.ecoTinta)
                .lineLimit(2)
            Text(contraparte)
                .font(.subheadline)
                .foregroundStyle(Color.ecoTintaSuave)
            Divider().overlay(Color.ecoBorde).padding(.vertical, 4)
            HStack {
                Text((operacion.cantidadAceptada ?? operacion.cantidadAcordada).con(operacion.unidad))
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(Color.ecoTinta)
                Spacer()
                HStack(spacing: 4) {
                    Text(proximaAccion)
                    Image(systemName: "chevron.right")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ecoVerde)
            }
        }
        .tarjetaEco()
        .accessibilityElement(children: .combine)
    }

    private var contraparte: String {
        operacion.generadorId == store.usuario?.id ? operacion.compradorNombre : operacion.generadorNombre
    }

    private var proximaAccion: String {
        guard let id = store.usuario?.id, operacion.estado.esActiva else { return "Ver resumen" }
        if operacion.estado.permiteConfirmarEntrega {
            return operacion.compradorId == id ? "Confirmar entrega" : "Ver detalle"
        }
        if operacion.estado == .entregada && operacion.cantidad(en: .aprovechada) == nil {
            return "Registrar aprovechado"
        }
        if operacion.estado == .pendientePago { return "Pago pendiente" }
        return "Ver detalle"
    }
}

/// Se conserva para listas compactas.
struct OperacionFila: View {
    let operacion: Operacion

    var body: some View {
        TarjetaOperacion(operacion: operacion)
    }
}

#Preview {
    NavigationStack { OperacionesView().destinosEco() }
        .environment(AppStore.preview())
}
