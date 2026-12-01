//
//  MockData.swift
//  EcoCircular
//
//  Datos estáticos equivalentes a `python manage.py seed --demo`, para que la
//  app y la web cuenten la misma historia en la presentación:
//  1,000 kg de PET publicados → 400 acordados → 380 entregados → 370 aceptados.
//

import Foundation

nonisolated enum MockData {

    // MARK: Catálogo (mismo orden que CATEGORIAS en seed.py)

    static let catalogo: [(categoria: String, materiales: [String])] = [
        ("Papel y cartón", ["Cartón corrugado", "Papel archivo", "Periódico"]),
        ("Plásticos", ["PET", "HDPE", "Película plástica"]),
        ("Metales", ["Aluminio", "Cobre", "Chatarra ferrosa"]),
        ("Vidrio", ["Vidrio transparente", "Vidrio de color"]),
        ("Textiles", ["Retazo de tela", "Ropa reutilizable"]),
        ("Madera", ["Tarimas", "Recorte de madera"]),
        ("Electrónicos", ["Equipo de cómputo", "Celulares"]),
        ("Orgánicos", ["Residuo de poda", "Composta"]),
        ("Construcción", ["Escombro limpio", "Block y ladrillo"]),
        ("Otros", ["Otro material"]),
    ]

    static let materiales: [Material] = {
        var resultado: [Material] = []
        var id = 1
        for (categoria, nombres) in catalogo {
            for nombre in nombres {
                let clasificacion: Material.Clasificacion =
                    if categoria == "Electrónicos" { .especializado }
                    else if ["Ropa reutilizable", "Tarimas"].contains(nombre) { .reutilizable }
                    else { .residuo }
                let unidad: Unidad = nombre == "Tarimas" ? .pza : .kg
                resultado.append(Material(id: id, nombre: nombre, categoria: categoria,
                                          clasificacion: clasificacion, unidad: unidad))
                id += 1
            }
        }
        return resultado
    }()

    static func material(_ nombre: String) -> Material {
        materiales.first { $0.nombre == nombre } ?? materiales[0]
    }

    // MARK: Cuentas (seed --demo)

    static let plasticosDelValle = Empresa(
        id: 1, razonSocial: "Plásticos del Valle SA de CV", nombreComercial: "Plásticos del Valle",
        rfc: "PLA010101AB1", estado: "Hidalgo", municipio: "Pachuca", verificacion: .aprobada
    )

    static let generadora = Usuario(id: 2, nombre: "Gabriela Generadora", email: "generador@ecocircular.test",
                                    roles: [.generador], empresa: plasticosDelValle)
    static let comprador = Usuario(id: 3, nombre: "Carlos Comprador", email: "comprador@ecocircular.test",
                                   roles: [.comprador], empresa: nil)
    static let particular = Usuario(id: 4, nombre: "Paola Particular", email: "particular@ecocircular.test",
                                    roles: [.particular], empresa: nil)

    static let usuarios: [Usuario] = [generadora, comprador, particular]

    // MARK: Fechas relativas a hoy

    private static func dias(_ n: Int, desde fecha: Date = .now) -> Date {
        Calendar.current.date(byAdding: .day, value: n, to: fecha) ?? fecha
    }

    private static func horas(_ n: Int, desde fecha: Date = .now) -> Date {
        Calendar.current.date(byAdding: .hour, value: n, to: fecha) ?? fecha
    }

    // MARK: Publicaciones

    static var publicaciones: [Publicacion] {
        [
            Publicacion(id: 1, usuarioId: generadora.id, oferente: "Plásticos del Valle", material: material("PET"),
                        titulo: "1,000 kg de PET triturado", descripcion: "Botella PET limpia, en pacas.",
                        modalidad: .venta, estadoFisico: .empacado, cantidadTotal: 1000, cantidadReservada: 400,
                        unidad: .kg, precioUnitario: Decimal(string: "8.50")!, estado: .reservadaParcial,
                        recoleccion: .comprador, frecuencia: .recurrente, estadoEntidad: "Hidalgo",
                        municipio: "Pachuca", creadaEn: dias(-6)),
            Publicacion(id: 2, usuarioId: generadora.id, oferente: "Plásticos del Valle", material: material("Cartón corrugado"),
                        titulo: "Cartón corrugado limpio", descripcion: "Cajas desarmadas, sin humedad.",
                        modalidad: .donacion, estadoFisico: .solido, cantidadTotal: 300, cantidadReservada: 0,
                        unidad: .kg, precioUnitario: 0, estado: .publicada, recoleccion: .comprador,
                        frecuencia: .unica, estadoEntidad: "Hidalgo", municipio: "Pachuca", creadaEn: dias(-4)),
            Publicacion(id: 3, usuarioId: generadora.id, oferente: "Plásticos del Valle", material: material("Cartón corrugado"),
                        titulo: "Pendiente de moderación", descripcion: "",
                        modalidad: .venta, estadoFisico: .solido, cantidadTotal: 50, cantidadReservada: 0,
                        unidad: .kg, precioUnitario: 3, estado: .pendienteRevision, recoleccion: .comprador,
                        frecuencia: .unica, estadoEntidad: "Hidalgo", municipio: "Pachuca", creadaEn: dias(-1)),
            Publicacion(id: 4, usuarioId: particular.id, oferente: particular.nombre, material: material("Tarimas"),
                        titulo: "Tarimas de madera en buen estado", descripcion: "Medida estándar 1.20 × 1.00 m.",
                        modalidad: .intercambio, estadoFisico: .solido, cantidadTotal: 20, cantidadReservada: 0,
                        unidad: .pza, precioUnitario: 0, estado: .publicada, recoleccion: .comprador,
                        frecuencia: .unica, estadoEntidad: "Hidalgo", municipio: "Tulancingo", creadaEn: dias(-3)),
            Publicacion(id: 5, usuarioId: particular.id, oferente: particular.nombre, material: material("Aluminio"),
                        titulo: "Lata de aluminio compactada", descripcion: "Separada y sin residuos.",
                        modalidad: .venta, estadoFisico: .empacado, cantidadTotal: 150, cantidadReservada: 0,
                        unidad: .kg, precioUnitario: 18, estado: .publicada, recoleccion: .generador,
                        frecuencia: .unica, estadoEntidad: "Hidalgo", municipio: "Tulancingo", creadaEn: dias(-2)),
        ]
    }

    // MARK: Solicitudes

    static var solicitudes: [Solicitud] {
        [
            Solicitud(id: 1, publicacionId: 1, publicacionTitulo: "1,000 kg de PET triturado",
                      generadorId: generadora.id, solicitanteId: comprador.id, solicitanteNombre: comprador.nombre,
                      cantidadSolicitada: 400, precioPropuesto: Decimal(string: "8.50")!, unidad: .kg,
                      mensaje: "", estado: .aceptada, creadaEn: dias(-5)),
            Solicitud(id: 2, publicacionId: 2, publicacionTitulo: "Cartón corrugado limpio",
                      generadorId: generadora.id, solicitanteId: comprador.id, solicitanteNombre: comprador.nombre,
                      cantidadSolicitada: 120, precioPropuesto: 0, unidad: .kg,
                      mensaje: "Podemos recoger el jueves por la mañana.", estado: .enviada, creadaEn: horas(-3)),
        ]
    }

    // MARK: Operaciones

    /// Acordados 400 kg, entregados 380, aceptados 370 (≠ 1,000 publicados).
    static var operaciones: [Operacion] {
        let creada = dias(-5)
        let entregada = dias(-1)
        var operacion = Operacion(
            id: 1, folio: Operacion.folio(id: 1, fecha: creada), publicacionId: 1,
            publicacionTitulo: "1,000 kg de PET triturado", solicitudId: 1, modalidad: .venta,
            generadorId: generadora.id, generadorNombre: "Plásticos del Valle",
            compradorId: comprador.id, compradorNombre: comprador.nombre, unidad: .kg,
            precioUnitario: Decimal(string: "8.50")!, cantidadAcordada: 400, cantidadEntregada: 380,
            cantidadAceptada: 370, porcentajeGenerador: Tarifas.generador, porcentajeComprador: Tarifas.comprador,
            modalidadCobro: .directo, estado: .entregada,
            historial: [
                .init(anterior: nil, nuevo: .aceptada, usuarioId: generadora.id, nota: "", fecha: creada),
                .init(anterior: .aceptada, nuevo: .entregada, usuarioId: comprador.id,
                      nota: "Se aceptaron 370 kg de 380 kg entregados.", fecha: entregada),
            ],
            pesos: [
                .init(etapa: .acordada, cantidad: 400, unidad: .kg, registradoPor: generadora.id, fecha: creada),
                .init(etapa: .entregada, cantidad: 380, unidad: .kg, registradoPor: comprador.id, fecha: entregada),
                .init(etapa: .aceptada, cantidad: 370, unidad: .kg, registradoPor: comprador.id, fecha: entregada),
                .init(etapa: .aprovechada, cantidad: 370, unidad: .kg, registradoPor: comprador.id, fecha: entregada),
            ],
            comisiones: [],
            creadaEn: creada
        )
        operacion.comisiones = Comisiones.calcular(para: operacion)
        return [operacion]
    }

    // MARK: Alimentos

    static var alimentos: [PublicacionAlimento] {
        [
            PublicacionAlimento(id: 1, establecimientoId: plasticosDelValle.id, establecimiento: "Plásticos del Valle (comedor)",
                                publicadoPorId: generadora.id, nombre: "Pan del día", categoria: "Panadería",
                                cantidad: 12, unidad: .kg, modalidad: .donacion, precioUnitario: 0,
                                fechaCaducidad: nil, fechaConsumoPreferente: dias(1), conservacion: .ambiente,
                                instrucciones: "Mantener en lugar fresco y seco.", ventanaInicio: horas(2),
                                ventanaFin: horas(5), estado: .disponible, reservadoPorId: nil, creadaEn: horas(-2)),
            PublicacionAlimento(id: 2, establecimientoId: plasticosDelValle.id, establecimiento: "Plásticos del Valle (comedor)",
                                publicadoPorId: generadora.id, nombre: "Fruta de temporada", categoria: "Frutas",
                                cantidad: 15, unidad: .kg, modalidad: .donacion, precioUnitario: 0,
                                fechaCaducidad: nil, fechaConsumoPreferente: dias(2), conservacion: .refrigerado,
                                instrucciones: "", ventanaInicio: nil, ventanaFin: nil, estado: .disponible,
                                reservadoPorId: nil, creadaEn: horas(-5)),
            // Caducó ayer: la app debe mostrarlo como vencido y bloquear la solicitud.
            PublicacionAlimento(id: 3, establecimientoId: plasticosDelValle.id, establecimiento: "Plásticos del Valle (comedor)",
                                publicadoPorId: generadora.id, nombre: "Yogur natural", categoria: "Lácteos",
                                cantidad: 8, unidad: .l, modalidad: .ventaDescuento, precioUnitario: 12,
                                fechaCaducidad: dias(-1), fechaConsumoPreferente: nil, conservacion: .refrigerado,
                                instrucciones: "Mantener entre 1 °C y 4 °C.", ventanaInicio: nil, ventanaFin: nil,
                                estado: .disponible, reservadoPorId: nil, creadaEn: dias(-3)),
        ]
    }

    // MARK: Notificaciones

    static var notificaciones: [Notificacion] {
        [
            Notificacion(id: 1, usuarioId: generadora.id, tipo: .nuevaSolicitud, titulo: "Nueva solicitud",
                         mensaje: "Carlos Comprador solicitó 120 kg de «Cartón corrugado limpio».",
                         operacionId: nil, publicacionId: 2, leida: false, creadaEn: horas(-3)),
            Notificacion(id: 2, usuarioId: generadora.id, tipo: .entregaConfirmada, titulo: "Entrega confirmada",
                         mensaje: "PET triturado: se aceptaron 370 kg de 380 kg entregados.",
                         operacionId: 1, publicacionId: nil, leida: true, creadaEn: dias(-1)),
            Notificacion(id: 3, usuarioId: comprador.id, tipo: .ofertaResuelta, titulo: "Solicitud aceptada",
                         mensaje: "Plásticos del Valle aceptó tu solicitud de 400 kg de PET.",
                         operacionId: 1, publicacionId: nil, leida: true, creadaEn: dias(-5)),
            Notificacion(id: 4, usuarioId: comprador.id, tipo: .alimentoDisponible, titulo: "Alimento disponible",
                         mensaje: "Pan del día: 12 kg en donación cerca de ti.",
                         operacionId: nil, publicacionId: nil, leida: false, creadaEn: horas(-2)),
        ]
    }
}
