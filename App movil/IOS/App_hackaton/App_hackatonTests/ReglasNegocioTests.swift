//
//  ReglasNegocioTests.swift
//  App_hackatonTests
//
//  Mismos casos que apps/operations/tests.py, para garantizar que la app y
//  el backend calculan igual. Requiere un target "Unit Testing Bundle"
//  (Swift Testing) llamado App_hackatonTests.
//

import Foundation
import Testing
@testable import App_hackaton

struct ComisionesTests {

    @Test func valorYComisionesSobreCantidadAceptada() {
        // 370 kg aceptados × $8.50 = $3,145.00; 5 % = $157.25 por parte.
        let valor = Comisiones.valorComercial(cantidad: 370, precio: Decimal(string: "8.50")!)
        #expect(valor == Decimal(string: "3145.00")!)
        #expect(Comisiones.comision(valor: valor, porcentaje: 5) == Decimal(string: "157.25")!)
    }

    @Test func redondeoMitadHaciaArriba() {
        // 0.125 → 0.13 (ROUND_HALF_UP)
        #expect(Decimal(string: "0.125")!.redondeado() == Decimal(string: "0.13")!)
    }

    @Test func operacionDemoTieneDosComisiones() throws {
        let op = try #require(MockData.operaciones.first)
        #expect(op.comisiones.count == 2)
        #expect(Comisiones.ingresoPorIntermediacion(op.comisiones) == Decimal(string: "314.50")!)
    }

    @Test func donacionNoGeneraComision() throws {
        var op = try #require(MockData.operaciones.first)
        op.modalidad = .donacion
        #expect(Comisiones.calcular(para: op).isEmpty)
    }

    @Test func sinCantidadAceptadaNoSeCalcula() throws {
        var op = try #require(MockData.operaciones.first)
        op.cantidadAceptada = nil
        #expect(Comisiones.calcular(para: op).isEmpty)
    }
}

struct OperacionTests {

    private func solicitudYPublicacion(cantidad: Decimal) -> (Solicitud, Publicacion) {
        var pub = MockData.publicaciones[4]       // 150 kg de aluminio, Paola
        pub.cantidadReservada = 0
        var sol = MockData.solicitudes[1]
        sol.publicacionId = pub.id
        sol.generadorId = pub.usuarioId
        sol.cantidadSolicitada = cantidad
        sol.precioPropuesto = 0
        return (sol, pub)
    }

    @Test func aceptarReservaYCongelaTarifas() throws {
        var (sol, pub) = solicitudYPublicacion(cantidad: 100)
        let op = try ReglasOperacion.aceptar(solicitud: &sol, publicacion: &pub, nuevoId: 7,
                                             modalidadCobro: .directo, por: pub.usuarioId)
        #expect(pub.cantidadReservada == 100)
        #expect(pub.estado == .reservadaParcial)
        #expect(sol.estado == .aceptada)
        #expect(op.precioUnitario == 18)            // toma el precio de la publicación
        #expect(op.porcentajeGenerador == Tarifas.generador)
        #expect(op.folio.hasSuffix("-000007"))
        #expect(op.comisiones.isEmpty)              // aceptar no es entregar
    }

    @Test func noSePuedeReservarMasDeLoDisponible() {
        var (sol, pub) = solicitudYPublicacion(cantidad: 151)
        #expect(throws: DomainError.excedeDisponible(disponible: 150, unidad: .kg)) {
            _ = try ReglasOperacion.aceptar(solicitud: &sol, publicacion: &pub, nuevoId: 7,
                                            modalidadCobro: .directo, por: pub.usuarioId)
        }
        #expect(pub.cantidadReservada == 0)
    }

    @Test func soloElGeneradorAcepta() {
        var (sol, pub) = solicitudYPublicacion(cantidad: 10)
        #expect(throws: DomainError.self) {
            _ = try ReglasOperacion.aceptar(solicitud: &sol, publicacion: &pub, nuevoId: 7,
                                            modalidadCobro: .directo, por: 999)
        }
    }

    @Test func confirmarEntregaCalculaSobreAceptada() throws {
        var (sol, pub) = solicitudYPublicacion(cantidad: 100)
        var op = try ReglasOperacion.aceptar(solicitud: &sol, publicacion: &pub, nuevoId: 7,
                                             modalidadCobro: .directo, por: pub.usuarioId)
        try ReglasOperacion.confirmarEntrega(&op, entregada: 95, aceptada: 90, por: op.compradorId)
        #expect(op.estado == .entregada)
        #expect(op.cantidadAcordada == 100)
        #expect(op.cantidadEntregada == 95)
        #expect(op.cantidadAceptada == 90)
        #expect(op.valorComercial == 1620)          // 90 × 18
        #expect(op.comisiones.map(\.monto) == [81, 81])
    }

    @Test func validacionesDeEntrega() throws {
        var (sol, pub) = solicitudYPublicacion(cantidad: 100)
        var op = try ReglasOperacion.aceptar(solicitud: &sol, publicacion: &pub, nuevoId: 7,
                                             modalidadCobro: .directo, por: pub.usuarioId)
        #expect(throws: DomainError.aceptadaExcedeEntregada) {
            try ReglasOperacion.confirmarEntrega(&op, entregada: 90, aceptada: 95, por: op.compradorId)
        }
        #expect(throws: DomainError.self) {
            try ReglasOperacion.confirmarEntrega(&op, entregada: 101, aceptada: 100, por: op.compradorId)
        }
        #expect(throws: DomainError.self) {   // el generador no confirma lo recibido
            try ReglasOperacion.confirmarEntrega(&op, entregada: 90, aceptada: 90, por: op.generadorId)
        }
        #expect(op.estado == .aceptada)
    }

    @Test func cancelarLiberaReserva() throws {
        var (sol, pub) = solicitudYPublicacion(cantidad: 100)
        var op = try ReglasOperacion.aceptar(solicitud: &sol, publicacion: &pub, nuevoId: 7,
                                             modalidadCobro: .directo, por: pub.usuarioId)
        try ReglasOperacion.cancelar(&op, publicacion: &pub, por: op.compradorId, motivo: "Prueba")
        #expect(op.estado == .cancelada)
        #expect(pub.cantidadReservada == 0)
        #expect(pub.estado == .publicada)
    }

    @Test func transicionInvalida() throws {
        var op = try #require(MockData.operaciones.first)   // entregada
        #expect(throws: DomainError.transicionInvalida(desde: .entregada, hacia: .aceptada)) {
            try op.cambiarEstado(a: .aceptada, por: nil)
        }
    }
}

struct AlimentosYEstadisticasTests {

    @Test func caducidadVencidaBloquea() {
        var borrador = NuevoAlimento(nombre: "Yogur", categoria: "Lácteos", cantidad: 5, conservacion: .refrigerado)
        borrador.fechaCaducidad = Calendar.current.date(byAdding: .day, value: -1, to: .now)
        #expect(borrador.validar()[.fechas] != nil)
    }

    @Test func consumoPreferenteVencidoNoBloquea() {
        var borrador = NuevoAlimento(nombre: "Pan", categoria: "Panadería", cantidad: 5, conservacion: .ambiente)
        borrador.fechaConsumoPreferente = Calendar.current.date(byAdding: .day, value: -1, to: .now)
        #expect(borrador.validar().isEmpty)
    }

    @Test func sinConservacionSeRechaza() {
        var borrador = NuevoAlimento(nombre: "Pan", categoria: "Panadería", cantidad: 5)
        borrador.fechaConsumoPreferente = .now
        #expect(borrador.validar()[.conservacion] != nil)
    }

    @Test func alimentoDemoVencidoSeMuestraComoVencido() {
        let yogur = MockData.alimentos[2]
        #expect(yogur.estadoEfectivo() == .vencido)
        #expect(!yogur.puedeSolicitarse())
    }

    @Test func publicadoNoEsAprovechado() {
        let etapas = Estadisticas.cantidadesPorEtapa(publicaciones: MockData.publicaciones,
                                                     solicitudes: MockData.solicitudes,
                                                     operaciones: MockData.operaciones)
        let kg = Dictionary(uniqueKeysWithValues: etapas.map { ($0.etapa, $0.kg) })
        #expect(kg[.publicada] == 1500)     // las tarimas (pza) no se suman a kg
        #expect(kg[.solicitada] == 520)
        #expect(kg[.acordada] == 400)
        #expect(kg[.entregada] == 380)
        #expect(kg[.aceptada] == 370)
        #expect(kg[.aprovechada] == 370)
    }
}
