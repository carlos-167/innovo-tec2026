//
//  ClienteAPI.swift
//  LÜMA (EcoCircular)
//
//  Cliente HTTP mínimo para la API de Django REST Framework (/api/v1/).
//  - Autenticación: «Authorization: Token <clave>».
//  - Errores del servidor: {"detalle": "..."} o {"campo": ["..."]}.
//  - Listas paginadas: {count, next, previous, results}.
//

import Foundation

enum ErrorAPI: LocalizedError {
    case sinConexion(String)
    case noAutorizado
    case servidor(Int)
    case mensaje(String)
    case respuestaInvalida

    var errorDescription: String? {
        switch self {
        case .sinConexion(let url):
            "No se pudo conectar con el servidor (\(url)). Revisa tu conexión a internet e intenta de nuevo; si el servidor estaba inactivo puede tardar hasta un minuto en responder."
        case .noAutorizado:
            "Tu sesión expiró. Vuelve a iniciar sesión."
        case .servidor(let codigo):
            "El servidor tuvo un problema (\(codigo)). Intenta de nuevo en un momento."
        case .mensaje(let texto):
            texto
        case .respuestaInvalida:
            "La respuesta del servidor no tiene el formato esperado."
        }
    }
}

nonisolated struct Pagina<T: Decodable>: Decodable {
    let next: String?
    let results: [T]
}

final class ClienteAPI {
    var token: String?

    private let sesion: URLSession
    private let decodificador: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    init(token: String? = AlmacenToken.leer()) {
        ConfiguracionAPI.limpiarConfiguracionAnterior()
        let configuracion = URLSessionConfiguration.default
        // 60 s: el plan gratuito de Render tarda en «despertar» si estuvo inactivo.
        configuracion.timeoutIntervalForRequest = 60
        sesion = URLSession(configuration: configuracion)
        self.token = token
    }

    // MARK: Métodos

    func get<T: Decodable>(_ ruta: String, consulta: [String: String] = [:]) async throws -> T {
        try decodificar(try await enviar("GET", ruta, consulta: consulta))
    }

    func post<T: Decodable>(_ ruta: String, cuerpo: [String: Any] = [:], encabezados: [String: String] = [:]) async throws -> T {
        try decodificar(try await enviar("POST", ruta, cuerpo: cuerpo, encabezados: encabezados))
    }

    /// POST multipart/form-data: campos de texto y, opcionalmente, una imagen JPEG.
    func subir<T: Decodable>(_ ruta: String, campos: [String: String] = [:],
                             imagen: Data?, nombreCampo: String = "foto") async throws -> T {
        let limite = "Boundary-\(UUID().uuidString)"
        var cuerpo = Data()
        func agregar(_ texto: String) { cuerpo.append(Data(texto.utf8)) }
        for (clave, valor) in campos.sorted(by: { $0.key < $1.key }) {
            agregar("--\(limite)\r\nContent-Disposition: form-data; name=\"\(clave)\"\r\n\r\n\(valor)\r\n")
        }
        if let imagen {
            agregar("--\(limite)\r\nContent-Disposition: form-data; name=\"\(nombreCampo)\"; filename=\"foto.jpg\"\r\n")
            agregar("Content-Type: image/jpeg\r\n\r\n")
            cuerpo.append(imagen)
            agregar("\r\n")
        }
        agregar("--\(limite)--\r\n")
        let url = URL(string: ruta, relativeTo: ConfiguracionAPI.urlBase)!
        return try decodificar(try await enviar("POST", url: url, datos: cuerpo,
                                                tipoContenido: "multipart/form-data; boundary=\(limite)"))
    }

    /// POST cuyo resultado no se usa.
    func ejecutar(_ ruta: String, cuerpo: [String: Any] = [:]) async throws {
        _ = try await enviar("POST", ruta, cuerpo: cuerpo)
    }

    /// Recorre todas las páginas de una lista (máximo 20 por seguridad).
    func todas<T: Decodable>(_ ruta: String, consulta: [String: String] = [:]) async throws -> [T] {
        var resultados: [T] = []
        var pagina: Pagina<T> = try decodificar(try await enviar("GET", ruta, consulta: consulta))
        resultados += pagina.results
        var vueltas = 1
        while let siguiente = pagina.next, let url = URL(string: siguiente), vueltas < 20 {
            pagina = try decodificar(try await enviar("GET", url: url))
            resultados += pagina.results
            vueltas += 1
        }
        return resultados
    }

    // MARK: Transporte

    private func enviar(_ metodo: String, _ ruta: String, consulta: [String: String] = [:],
                        cuerpo: [String: Any]? = nil, encabezados: [String: String] = [:]) async throws -> Data {
        guard var componentes = URLComponents(url: URL(string: ruta, relativeTo: ConfiguracionAPI.urlBase)!,
                                              resolvingAgainstBaseURL: true) else {
            throw ErrorAPI.respuestaInvalida
        }
        if !consulta.isEmpty {
            componentes.queryItems = consulta.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = componentes.url else { throw ErrorAPI.respuestaInvalida }
        return try await enviar(metodo, url: url, cuerpo: cuerpo, encabezados: encabezados)
    }

    private func enviar(_ metodo: String, url: URL, cuerpo: [String: Any]? = nil,
                        encabezados: [String: String] = [:]) async throws -> Data {
        let datos = try cuerpo.map { try JSONSerialization.data(withJSONObject: $0) }
        return try await enviar(metodo, url: url, datos: datos, tipoContenido: datos == nil ? nil : "application/json",
                                encabezados: encabezados)
    }

    private func enviar(_ metodo: String, url: URL, datos cuerpo: Data?, tipoContenido: String?,
                        encabezados: [String: String] = [:]) async throws -> Data {
        var solicitud = URLRequest(url: url)
        solicitud.httpMethod = metodo
        solicitud.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token {
            solicitud.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        }
        for (clave, valor) in encabezados {
            solicitud.setValue(valor, forHTTPHeaderField: clave)
        }
        if let cuerpo, let tipoContenido {
            solicitud.setValue(tipoContenido, forHTTPHeaderField: "Content-Type")
            solicitud.httpBody = cuerpo
        }

        let datos: Data
        let respuesta: URLResponse
        do {
            (datos, respuesta) = try await sesion.data(for: solicitud)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw ErrorAPI.sinConexion(ConfiguracionAPI.urlBaseTexto)
        }

        guard let http = respuesta as? HTTPURLResponse else { throw ErrorAPI.respuestaInvalida }
        switch http.statusCode {
        case 200..<300:
            return datos
        case 401:
            throw ErrorAPI.noAutorizado
        case 400..<500:
            throw ErrorAPI.mensaje(Self.mensajeDeError(datos) ?? "No se pudo completar la acción (\(http.statusCode)).")
        case 503 where Self.mensajeDeError(datos) != nil:
            throw ErrorAPI.mensaje(Self.mensajeDeError(datos)!)
        default:
            throw ErrorAPI.servidor(http.statusCode)
        }
    }

    private func decodificar<T: Decodable>(_ datos: Data) throws -> T {
        do {
            return try decodificador.decode(T.self, from: datos)
        } catch {
            #if DEBUG
            print("⚠️ Error al decodificar \(T.self): \(error)")
            #endif
            throw ErrorAPI.respuestaInvalida
        }
    }

    /// Convierte {"detalle": "..."} o {"campo": ["..."]} en un texto legible.
    private static func mensajeDeError(_ datos: Data) -> String? {
        guard let objeto = try? JSONSerialization.jsonObject(with: datos) as? [String: Any] else { return nil }
        if let detalle = objeto["detalle"] as? String { return detalle }
        let partes = objeto.sorted { $0.key < $1.key }.compactMap { clave, valor -> String? in
            let texto: String?
            if let lista = valor as? [String] { texto = lista.joined(separator: " ") }
            else if let unico = valor as? String { texto = unico }
            else { texto = nil }
            guard let texto else { return nil }
            return clave == "detalle" || clave == "non_field_errors" ? texto : "\(clave): \(texto)"
        }
        return partes.isEmpty ? nil : partes.joined(separator: "\n")
    }
}

extension Decimal {
    /// Texto con punto decimal para enviar a la API ("370", "8.5").
    var textoAPI: String { NSDecimalNumber(decimal: self).stringValue }
}
