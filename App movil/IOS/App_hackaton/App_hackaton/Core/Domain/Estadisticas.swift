//
//  Estadisticas.swift
//  EcoCircular
//
//  Espejo de apps/stats/services.py
//
//  Principio clave: publicado ≠ solicitado ≠ acordado ≠ entregado ≠ aceptado
//  ≠ aprovechado. Cada cantidad sale de su propia fuente; nunca se infiere.
//

import Foundation

nonisolated struct CantidadEtapa: Identifiable, Hashable, Sendable {
    var etapa: RegistroPeso.Etapa
    var kg: Decimal
    var id: RegistroPeso.Etapa { etapa }
}

nonisolated struct ResumenComercial: Hashable, Sendable {
    var operacionesTotal = 0
    var operacionesActivas = 0
    var operacionesCompletadas = 0
    var operacionesCanceladas = 0
    var valorIntermediado: Decimal = 0
    var comisionesVigentes: Decimal = 0

    var ticketPromedio: Decimal {
        operacionesCompletadas > 0 ? (valorIntermediado / Decimal(operacionesCompletadas)).redondeado() : 0
    }

    var tasaCancelacion: Decimal {
        operacionesTotal > 0 ? (Decimal(operacionesCanceladas) / Decimal(operacionesTotal) * 100).redondeado(1) : 0
    }
}

nonisolated enum Estadisticas {

    /// Las seis cantidades (en kg) con las mismas exclusiones que el backend.
    /// Las unidades que no son de masa (pza, L, m³) no se suman.
    static func cantidadesPorEtapa(
        publicaciones: [Publicacion],
        solicitudes: [Solicitud],
        operaciones: [Operacion]
    ) -> [CantidadEtapa] {
        let vigentes = operaciones.filter { $0.estado != .cancelada }

        let publicada = suma(publicaciones.filter { $0.estado != .rechazada }) { ($0.cantidadTotal, $0.unidad) }
        let solicitada = suma(solicitudes.filter { $0.estado != .cancelada }) { ($0.cantidadSolicitada, $0.unidad) }
        let acordada = suma(vigentes) { ($0.cantidadAcordada, $0.unidad) }
        let entregada = suma(vigentes) { ($0.cantidadEntregada ?? 0, $0.unidad) }
        let aceptada = suma(vigentes) { ($0.cantidadAceptada ?? 0, $0.unidad) }
        let aprovechada = suma(operaciones.flatMap(\.pesos).filter { $0.etapa == .aprovechada }) { ($0.cantidad, $0.unidad) }

        return [
            .init(etapa: .publicada, kg: publicada),
            .init(etapa: .solicitada, kg: solicitada),
            .init(etapa: .acordada, kg: acordada),
            .init(etapa: .entregada, kg: entregada),
            .init(etapa: .aceptada, kg: aceptada),
            .init(etapa: .aprovechada, kg: aprovechada),
        ]
    }

    /// Resumen comercial. Si se pasa `usuarioId`, las comisiones son solo las propias.
    static func resumen(operaciones: [Operacion], usuarioId: Int? = nil) -> ResumenComercial {
        var r = ResumenComercial()
        r.operacionesTotal = operaciones.count
        r.operacionesActivas = operaciones.filter { $0.estado.esActiva }.count
        r.operacionesCompletadas = operaciones.filter { $0.estado.esCompletada }.count
        r.operacionesCanceladas = operaciones.filter { $0.estado == .cancelada }.count

        // El valor intermediado se toma de UNA de las dos comisiones para no duplicarlo.
        r.valorIntermediado = operaciones
            .filter { $0.estado.esCompletada }
            .compactMap { $0.comisiones.first { $0.parte == .generador && $0.estado != .cancelada }?.base }
            .reduce(0, +)

        r.comisionesVigentes = operaciones
            .flatMap { op -> [Comision] in
                let vigentes = op.comisiones.filter { $0.estado != .cancelada }
                guard let usuarioId else { return vigentes }
                return vigentes.filter { $0.parte == op.parte(de: usuarioId) }
            }
            .reduce(0) { $0 + $1.monto }
        return r
    }

    private static func suma<T>(_ elementos: [T], _ valor: (T) -> (Decimal, Unidad)) -> Decimal {
        elementos.reduce(Decimal(0)) { total, elemento in
            let (cantidad, unidad) = valor(elemento)
            guard let factor = unidad.factorKg else { return total }
            return total + cantidad * factor
        }
    }
}
