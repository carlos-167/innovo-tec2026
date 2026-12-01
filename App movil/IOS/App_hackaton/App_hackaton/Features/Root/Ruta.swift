//
//  Ruta.swift
//  EcoCircular
//
//  Navegación tipada: cada pestaña tiene su NavigationStack y todas
//  registran los mismos destinos. Las vistas de detalle reciben un id y
//  leen el dato vigente del store, así siempre muestran el estado actual.
//

import SwiftUI

enum Ruta: Hashable {
    case publicacion(Int)
    case operacion(Int)
    case alimento(Int)
    case estadisticas
    case notificaciones
    case centros
}

extension View {
    func destinosEco() -> some View {
        navigationDestination(for: Ruta.self) { ruta in
            Group {
                switch ruta {
                case .publicacion(let id): PublicacionDetalleView(publicacionId: id)
                case .operacion(let id): OperacionDetalleView(operacionId: id)
                case .alimento(let id): AlimentoDetalleView(alimentoId: id)
                case .estadisticas: EstadisticasView()
                case .notificaciones: NotificacionesView()
                case .centros: CentrosMapaView()
                }
            }
            .fondoEco()
        }
    }
}
