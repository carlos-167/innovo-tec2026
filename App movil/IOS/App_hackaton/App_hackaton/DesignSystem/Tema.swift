//
//  Tema.swift
//  LÜMA (EcoCircular)
//
//  Sistema de diseño según los mockups: fondo crema, verde profundo,
//  tarjetas claras con borde suave y etiquetas de estado de color.
//  La barra de pestañas es la nativa del sistema (Liquid Glass en iOS 26+).
//

import SwiftUI

// MARK: - Marca

enum Marca {
    static let nombre = "LÜMA"
    static let lema = "Conectando recursos, transformando el futuro."
    static let pie = "LÜMA Enterprise ESG · Gestión Circular"
}

// MARK: - Colores

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    /// Verde profundo: encabezados, tarjeta de actividad, botón principal.
    static let ecoProfundo = Color(hex: 0x173F35)
    /// Verde de acción: textos destacados, íconos, botón «Continuar».
    static let ecoVerde = Color(hex: 0x1F6B53)
    /// Menta: fondos de íconos, chips de precio y avisos positivos.
    static let ecoMenta = Color(hex: 0xDFEDE5)
    /// Fondo general crema.
    static let ecoFondo = Color(hex: 0xF4F3EE)
    /// Superficie de tarjetas.
    static let ecoSuperficie = Color(hex: 0xFCFBF7)
    /// Campos del login.
    static let ecoCampo = Color(hex: 0xF0EBDF)
    /// Bordes y separadores.
    static let ecoBorde = Color(hex: 0xE2E1D9)
    /// Texto principal y secundario.
    static let ecoTinta = Color(hex: 0x1E2A25)
    static let ecoTintaSuave = Color(hex: 0x6B746F)
    /// Acento naranja (alimentos, donación, negociación).
    static let ecoNaranja = Color(hex: 0xB5651D)
    static let ecoNaranjaSuave = Color(hex: 0xFBEBD9)
    /// Azul suave para estados programados.
    static let ecoAzul = Color(hex: 0x4A6F86)
    static let ecoAzulSuave = Color(hex: 0xE3EEF4)
    /// Notificaciones sin leer.
    static let ecoAlerta = Color(hex: 0xC4503A)
}

extension Tono {
    /// Color del texto del estado.
    var color: Color {
        switch self {
        case .neutro: .ecoTintaSuave
        case .info: .ecoAzul
        case .aviso: .ecoNaranja
        case .exito: .ecoVerde
        case .peligro: .ecoAlerta
        }
    }

    /// Fondo de la etiqueta de estado.
    var fondo: Color {
        switch self {
        case .neutro: Color.ecoBorde.opacity(0.7)
        case .info: .ecoAzulSuave
        case .aviso: .ecoNaranjaSuave
        case .exito: .ecoMenta
        case .peligro: Color.ecoAlerta.opacity(0.12)
        }
    }
}

// MARK: - Etiquetas y tarjetas

/// Etiqueta de estado en mayúsculas, como «EN NEGOCIACIÓN» o «PROGRAMADA».
struct StatusBadge: View {
    let texto: String
    let tono: Tono

    init(_ texto: String, tono: Tono) {
        self.texto = texto
        self.tono = tono
    }

    init(_ estado: some EstadoMostrable) {
        self.init(estado.etiqueta, tono: estado.tono)
    }

    var body: some View {
        Text(texto.uppercased())
            .font(.caption2.weight(.bold))
            .tracking(0.6)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(tono.color)
            .background(tono.fondo, in: .capsule)
            .accessibilityLabel("Estado: \(texto)")
    }
}

/// Chip de precio o modalidad sobre la imagen de una tarjeta.
struct ChipEtiqueta: View {
    let texto: String
    var tono: Tono = .exito

    var body: some View {
        Text(texto)
            .font(.caption.weight(.bold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundStyle(tono == .aviso ? Color.ecoNaranja : Color.ecoProfundo)
            .background(tono == .aviso ? Color.ecoNaranjaSuave : Color.ecoMenta, in: .capsule)
    }
}

extension View {
    /// Tarjeta clara con borde suave (superficie de los mockups).
    func tarjetaEco(padding: CGFloat = 18, radio: CGFloat = 22) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.ecoSuperficie, in: .rect(cornerRadius: radio))
            .overlay(RoundedRectangle(cornerRadius: radio).stroke(Color.ecoBorde, lineWidth: 1))
    }

    /// Fondo crema para pantallas con List o Form.
    func fondoEco() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Color.ecoFondo)
    }

    /// Título de sección en mayúsculas («MI ACTIVIDAD»).
    func estiloSeccion() -> some View {
        self
            .font(.footnote.weight(.semibold))
            .tracking(0.8)
            .foregroundStyle(Color.ecoTintaSuave)
            .textCase(.uppercase)
    }
}

/// Ícono dentro de un cuadro redondeado (acciones rápidas, encabezados de sección).
struct IconoCuadro: View {
    let sistema: String
    var color: Color = .ecoVerde
    var fondo: Color = .ecoMenta
    var tamano: CGFloat = 48

    var body: some View {
        Image(systemName: sistema)
            .font(.system(size: tamano * 0.42, weight: .medium))
            .foregroundStyle(color)
            .frame(width: tamano, height: tamano)
            .background(fondo, in: .rect(cornerRadius: tamano * 0.3))
    }
}

/// Logo cuadrado verde con la hoja.
struct LogoMarca: View {
    var tamano: CGFloat = 44

    var body: some View {
        Image(systemName: "leaf")
            .font(.system(size: tamano * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: tamano, height: tamano)
            .background(Color.ecoProfundo, in: .rect(cornerRadius: tamano * 0.28))
            .accessibilityHidden(true)
    }
}

// MARK: - Encabezado de pantalla

/// Encabezado de las pestañas: logo, título y campana con contador.
struct EncabezadoEco: View {
    let titulo: String
    var supertitulo: String?

    @Environment(AppStore.self) private var store

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            LogoMarca()
            VStack(alignment: .leading, spacing: 2) {
                if let supertitulo {
                    Text(supertitulo).estiloSeccion()
                }
                Text(titulo)
                    .font(.system(.title, design: .default, weight: .semibold))
                    .foregroundStyle(Color.ecoTinta)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
            NavigationLink(value: Ruta.notificaciones) {
                Image(systemName: "bell")
                    .font(.title3)
                    .foregroundStyle(Color.ecoTinta)
                    .frame(width: 48, height: 48)
                    .background(Color.ecoSuperficie, in: .rect(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.ecoBorde))
                    .overlay(alignment: .topTrailing) {
                        if store.notificacionesSinLeer > 0 {
                            Text("\(store.notificacionesSinLeer)")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                                .frame(minWidth: 20, minHeight: 20)
                                .background(Color.ecoAlerta, in: .circle)
                                .offset(x: 6, y: -6)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Notificaciones, \(store.notificacionesSinLeer) sin leer")
        }
    }
}

// MARK: - Selector segmentado y chips

/// Selector tipo píldora de los mockups (Materiales · Productos · Alimentos).
struct SelectorSegmentado<Opcion: Hashable>: View {
    let opciones: [Opcion]
    @Binding var seleccion: Opcion
    let titulo: (Opcion) -> String

    @Namespace private var animacion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(opciones, id: \.self) { opcion in
                let activa = opcion == seleccion
                Button {
                    withAnimation(.snappy) { seleccion = opcion }
                } label: {
                    Text(titulo(opcion))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(activa ? Color.ecoProfundo : Color.ecoTintaSuave)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background {
                            if activa {
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(Color.ecoSuperficie)
                                    .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
                                    .matchedGeometryEffect(id: "seleccion", in: animacion)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(activa ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color.ecoMenta.opacity(0.7), in: .rect(cornerRadius: 18))
    }
}

/// Chip de filtro («Ubicación ⌄»).
struct ChipFiltro: View {
    let texto: String
    var activo = false

    var body: some View {
        HStack(spacing: 4) {
            Text(texto)
            Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
        }
        .font(.subheadline)
        .foregroundStyle(activo ? Color.white : Color.ecoTinta)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(activo ? Color.ecoVerde : Color.ecoSuperficie, in: .capsule)
        .overlay(Capsule().stroke(activo ? Color.clear : Color.ecoBorde))
    }
}

// MARK: - Botones y campos

/// Botón principal verde (Iniciar sesión, Continuar).
struct BotonPrincipalEstilo: ButtonStyle {
    var color: Color = .ecoProfundo
    @Environment(\.isEnabled) private var habilitado

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(color.opacity(habilitado ? 1 : 0.45), in: .rect(cornerRadius: 16))
            .shadow(color: color.opacity(0.25), radius: 8, y: 4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy, value: configuration.isPressed)
    }
}

/// Botón secundario claro con borde (Guardar borrador).
struct BotonSecundarioEstilo: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.ecoProfundo)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Color.ecoSuperficie, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.ecoBorde))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

extension ButtonStyle where Self == BotonPrincipalEstilo {
    static var ecoPrincipal: BotonPrincipalEstilo { BotonPrincipalEstilo() }
    static var ecoContinuar: BotonPrincipalEstilo { BotonPrincipalEstilo(color: .ecoVerde) }
}

extension ButtonStyle where Self == BotonSecundarioEstilo {
    static var ecoSecundario: BotonSecundarioEstilo { BotonSecundarioEstilo() }
}

/// Campo con etiqueta arriba e ícono, como en el login.
struct CampoEco<Contenido: View>: View {
    let etiqueta: String
    var icono: String?
    var fondo: Color = .ecoCampo
    @ViewBuilder let contenido: Contenido

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(etiqueta)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ecoTinta)
            HStack(spacing: 12) {
                if let icono {
                    Image(systemName: icono).foregroundStyle(Color.ecoTintaSuave)
                }
                contenido
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .background(fondo, in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.ecoBorde.opacity(fondo == .ecoCampo ? 0 : 1)))
        }
    }
}

// MARK: - Componentes de datos

/// Tarjeta de métrica (Estadísticas).
struct MetricaCard: View {
    let titulo: String
    let valor: String
    let icono: String
    var tono: Tono = .exito

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            IconoCuadro(sistema: icono, color: tono.color, fondo: tono.fondo, tamano: 40)
            Text(valor)
                .font(.title2.bold())
                .monospacedDigit()
                .foregroundStyle(Color.ecoTinta)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(titulo)
                .font(.caption)
                .foregroundStyle(Color.ecoTintaSuave)
                .lineLimit(2, reservesSpace: true)
        }
        .tarjetaEco(padding: 16, radio: 20)
        .accessibilityElement(children: .combine)
    }
}

/// Fila de una cantidad que puede no existir todavía ("—").
struct FilaCantidad: View {
    let titulo: String
    let cantidad: Decimal?
    let unidad: Unidad
    var destacada = false

    var body: some View {
        LabeledContent(titulo) {
            Text(cantidad?.con(unidad) ?? "—")
                .monospacedDigit()
                .fontWeight(destacada ? .semibold : .regular)
                .foregroundStyle(cantidad == nil ? Color.ecoTintaSuave : (destacada ? Color.ecoVerde : Color.ecoTinta))
        }
    }
}

extension View {
    /// Alerta estándar para errores de una acción.
    func alertaError(_ mensaje: Binding<String?>) -> some View {
        alert(
            "No se pudo completar",
            isPresented: Binding(
                get: { mensaje.wrappedValue != nil },
                set: { if !$0 { mensaje.wrappedValue = nil } }
            )
        ) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(mensaje.wrappedValue ?? "")
        }
    }
}
