//
//  ConfiguracionAPI.swift
//  LÜMA (EcoCircular)
//
//  Dirección del servidor y token de sesión (guardado en el Llavero).
//

import Foundation
import Security

nonisolated enum ConfiguracionAPI {
    /// Servidor de producción en Render (la app siempre se conecta aquí).
    static let urlBaseTexto = "https://innovo-tec2026.onrender.com/api/v1/"
    static let urlBase = URL(string: urlBaseTexto)!

    /// Versiones anteriores guardaban una dirección elegida a mano; se borra para no usarla.
    static func limpiarConfiguracionAnterior() {
        UserDefaults.standard.removeObject(forKey: "api.urlBase")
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
