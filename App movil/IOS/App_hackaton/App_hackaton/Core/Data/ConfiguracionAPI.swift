//
//  ConfiguracionAPI.swift
//  LÜMA (EcoCircular)
//
//  Dirección del servidor y token de sesión (guardado en el Llavero).
//

import Foundation
import Security

enum ConfiguracionAPI {
    private static let claveURL = "api.urlBase"

    /// En el simulador, 127.0.0.1 es tu Mac. Usa la IP (no «localhost»):
    /// App Transport Security no se aplica a direcciones IP, así funciona sin HTTPS.
    static let urlPorDefecto = "http://127.0.0.1:8000/api/v1/"

    /// Texto editable desde la pantalla de inicio de sesión («Servidor»).
    static var urlBaseTexto: String {
        get { UserDefaults.standard.string(forKey: claveURL) ?? urlPorDefecto }
        set { UserDefaults.standard.set(normalizar(newValue), forKey: claveURL) }
    }

    static var urlBase: URL {
        URL(string: normalizar(urlBaseTexto)) ?? URL(string: urlPorDefecto)!
    }

    static func normalizar(_ texto: String) -> String {
        var t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.hasSuffix("/") { t += "/" }
        return t
    }
}

/// Token de la API guardado en el Llavero del dispositivo (no en UserDefaults).
enum AlmacenToken {
    private static let servicio = "mx.luma.ecocircular.api"
    private static let cuenta = "token"

    private static var consultaBase: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: servicio,
         kSecAttrAccount as String: cuenta]
    }

    static func leer() -> String? {
        var consulta = consultaBase
        consulta[kSecReturnData as String] = true
        consulta[kSecMatchLimit as String] = kSecMatchLimitOne
        var resultado: AnyObject?
        guard SecItemCopyMatching(consulta as CFDictionary, &resultado) == errSecSuccess,
              let datos = resultado as? Data else { return nil }
        return String(data: datos, encoding: .utf8)
    }

    static func guardar(_ token: String) {
        borrar()
        var atributos = consultaBase
        atributos[kSecValueData as String] = Data(token.utf8)
        atributos[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(atributos as CFDictionary, nil)
    }

    static func borrar() {
        SecItemDelete(consultaBase as CFDictionary)
    }
}
