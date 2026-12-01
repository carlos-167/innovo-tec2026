//
//  MembresiaView.swift
//  LÜMA (EcoCircular)
//
//  Membresía mensual: estado, plan y formulario de pago SIMULADO (no se cobra
//  nada; un administrador lo valida en el panel web). Sin membresía la cuenta
//  usa el plan gratuito: donaciones y mapa de centros.
//

import SwiftUI

struct MembresiaView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var metodo: Membresia.Metodo = .tarjeta
    @State private var titular = ""
    @State private var numero = ""
    @State private var venceMes = 0
    @State private var venceAnio = 0
    @State private var cvv = ""
    @State private var enviando = false
    @State private var actualizando = false
    @State private var error: String?

    private var membresia: Membresia? { store.usuario?.membresia }

    private var digitos: String { numero.filter(\.isNumber) }

    private var formularioValido: Bool {
        guard metodo == .tarjeta else { return true }
        return (13...19).contains(digitos.count) && titular.trimmingCharacters(in: .whitespaces).count >= 3
            && fechaValida
    }

    private static let hoy = Calendar.current.dateComponents([.year, .month], from: .now)
    private static let anioActual = hoy.year ?? 2026
    private static let mesActual = hoy.month ?? 1
    private static let nombresMes = ["Ene", "Feb", "Mar", "Abr", "May", "Jun", "Jul", "Ago", "Sep", "Oct", "Nov", "Dic"]

    /// La tarjeta debe vencer este mes o después.
    private var fechaValida: Bool {
        guard venceMes > 0, venceAnio > 0 else { return false }
        return (venceAnio, venceMes) >= (Self.anioActual, Self.mesActual)
    }

    private var fechaVencida: Bool { venceMes > 0 && venceAnio > 0 && !fechaValida }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                encabezado
                if let m = membresia {
                    estado(m)
                    if m.pendiente == nil {
                        plan(m)
                        formulario(m)
                    }
                }
                Button {
                    dismiss()
                } label: {
                    Text(membresia?.activa == true ? "Listo" : "Seguir con el plan gratuito")
                }
                .buttonStyle(.ecoSecundario)
                Text(Marca.pie)
                    .font(.caption)
                    .foregroundStyle(Color.ecoTintaSuave)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.ecoFondo)
        .refreshable { await store.actualizarMembresia() }
        .alertaError($error)
    }

    // MARK: - Secciones

    private var encabezado: some View {
        HStack(spacing: 14) {
            LogoMarca()
            VStack(alignment: .leading, spacing: 2) {
                Text("Membresía").estiloSeccion()
                Text(membresia?.activa == true ? "Tu membresía" : "Pásate a la membresía")
                    .font(.title.weight(.semibold))
                    .foregroundStyle(Color.ecoTinta)
            }
        }
    }

    @ViewBuilder
    private func estado(_ m: Membresia) -> some View {
        if m.activa {
            VStack(alignment: .leading, spacing: 6) {
                Label("Membresía activa", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .foregroundStyle(Color.ecoVerde)
                if let hasta = m.vigenteHasta {
                    Text("Vigente hasta el \(hasta.formatted(date: .long, time: .omitted)) · quedan \(m.diasRestantes) días.")
                        .font(.subheadline).foregroundStyle(Color.ecoTintaSuave)
                }
                Text("Puedes renovar por adelantado: los días se suman a tu periodo actual.")
                    .font(.footnote).foregroundStyle(Color.ecoTintaSuave)
            }
            .tarjetaEco()
        } else if let p = m.pendiente {
            VStack(alignment: .leading, spacing: 10) {
                Label("Pago en revisión", systemImage: "hourglass")
                    .font(.headline)
                    .foregroundStyle(Color.ecoNaranja)
                Text("Registraste el pago **\(p.referencia)** por \(p.monto.mxn). Un administrador lo validará y tu acceso se activará en cuanto lo apruebe.")
                    .font(.subheadline)
                    .foregroundStyle(Color.ecoTinta)
                Button {
                    Task { await actualizar() }
                } label: {
                    if actualizando { ProgressView().tint(.white) } else { Text("Ya me aprobaron, actualizar") }
                }
                .buttonStyle(.ecoContinuar)
                .disabled(actualizando)
            }
            .tarjetaEco()
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(Color.ecoNaranja).frame(width: 4).padding(.vertical, 14)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Estás en el plan gratuito")
                    .font(.headline)
                    .foregroundStyle(Color.ecoTinta)
                if let hasta = m.vigenteHasta {
                    Text("Tu membresía venció el \(hasta.formatted(date: .long, time: .omitted)).")
                        .font(.subheadline).foregroundStyle(Color.ecoTintaSuave)
                }
                Text("Incluye donar, recibir donaciones y el mapa de centros de acopio. Con la membresía también vendes, compras e intercambias.")
                    .font(.subheadline).foregroundStyle(Color.ecoTintaSuave)
                if let r = m.rechazo {
                    Label("Tu pago \(r.referencia) fue rechazado: \(r.motivo). Puedes registrar uno nuevo.",
                          systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(Color.ecoAlerta)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.ecoAlerta.opacity(0.08), in: .rect(cornerRadius: 12))
                        .padding(.top, 6)
                }
            }
            .tarjetaEco()
        }
    }

    private func plan(_ m: Membresia) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("PLAN").font(.caption.weight(.bold)).tracking(1).opacity(0.7)
            Text("Membresía mensual").font(.title2.weight(.bold))
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(m.precio.mxn).font(.system(size: 38, weight: .heavy))
                Text("\(m.moneda) / mes").font(.subheadline.weight(.semibold)).opacity(0.8)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(["Vender e intercambiar materiales", "Comprar en el marketplace",
                         "Venta de alimentos con descuento", "Estadísticas e historial", "Sin comisiones por operación"], id: \.self) { beneficio in
                    Label(beneficio, systemImage: "checkmark.circle.fill").font(.subheadline)
                }
            }
            .padding(.top, 4)
            Text("Vigencia de \(m.diasPeriodo) días a partir de la validación.")
                .font(.caption).opacity(0.7)
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ecoProfundo, in: .rect(cornerRadius: 22))
    }

    private func formulario(_ m: Membresia) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(m.activa ? "Renovar por adelantado" : "Pagar membresía").font(.headline).foregroundStyle(Color.ecoTinta)
            Label("Pago simulado: no se realiza ningún cargo. Queda en revisión hasta que un administrador lo valide.",
                  systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(Color.ecoTintaSuave)
                .padding(12)
                .background(Color.ecoCampo, in: .rect(cornerRadius: 12))

            HStack(spacing: 8) {
                ForEach(Membresia.Metodo.allCases) { opcion in
                    Button {
                        metodo = opcion
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: opcion.icono).font(.title3)
                            Text(opcion.nombre).font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .foregroundStyle(metodo == opcion ? .white : Color.ecoTinta)
                        .background(metodo == opcion ? Color.ecoVerde : Color.ecoCampo, in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }

            if metodo == .tarjeta {
                CampoEco(etiqueta: "Titular", icono: "person") {
                    TextField("Como aparece en la tarjeta", text: $titular)
                        .textContentType(.name)
                }
                CampoEco(etiqueta: "Número de tarjeta", icono: "creditcard") {
                    TextField("4242 4242 4242 4242", text: $numero)
                        .keyboardType(.numberPad)
                        .onChange(of: numero) { _, nuevo in
                            let limpio = String(nuevo.filter(\.isNumber).prefix(19))
                            let agrupado = stride(from: 0, to: limpio.count, by: 4).map { i -> String in
                                let inicio = limpio.index(limpio.startIndex, offsetBy: i)
                                let fin = limpio.index(inicio, offsetBy: min(4, limpio.count - i))
                                return String(limpio[inicio..<fin])
                            }.joined(separator: " ")
                            if agrupado != nuevo { numero = agrupado }
                        }
                }
                HStack(spacing: 12) {
                    CampoEco(etiqueta: "Vence", icono: "calendar") {
                        Menu {
                            Picker("Mes", selection: $venceMes) {
                                ForEach(1...12, id: \.self) { m in
                                    Text("\(String(format: "%02d", m)) · \(Self.nombresMes[m - 1])").tag(m)
                                }
                            }
                            Picker("Año", selection: $venceAnio) {
                                ForEach(Self.anioActual...(Self.anioActual + 12), id: \.self) { a in
                                    Text(String(a)).tag(a)
                                }
                            }
                        } label: {
                            HStack {
                                Text(venceMes > 0 ? String(format: "%02d", venceMes) : "MM")
                                Text("/")
                                Text(venceAnio > 0 ? String(venceAnio % 100) : "AA")
                                Spacer()
                                Image(systemName: "chevron.up.chevron.down").font(.caption)
                            }
                            .foregroundStyle(venceMes > 0 && venceAnio > 0 ? Color.ecoTinta : Color.ecoTintaSuave)
                        }
                    }
                    CampoEco(etiqueta: "CVV", icono: "lock") {
                        SecureField("123", text: $cvv).keyboardType(.numberPad)
                    }
                }
                if fechaVencida {
                    Label("La tarjeta está vencida.", systemImage: "exclamationmark.circle")
                        .font(.caption).foregroundStyle(Color.ecoAlerta)
                }
                Text("Solo se guardan los últimos 4 dígitos; la fecha se valida pero no se guarda y el CVV no se envía.")
                    .font(.caption).foregroundStyle(Color.ecoTintaSuave)
            } else {
                Text("Se generará una referencia simulada para el pago por \(metodo.nombre.lowercased()).")
                    .font(.subheadline).foregroundStyle(Color.ecoTintaSuave)
            }

            Button {
                Task { await pagar() }
            } label: {
                if enviando { ProgressView().tint(.white) } else { Text("Pagar \(m.precio.mxn) (simulado)") }
            }
            .buttonStyle(.ecoPrincipal)
            .disabled(!formularioValido || enviando)
        }
        .tarjetaEco()
    }

    // MARK: - Acciones

    private func pagar() async {
        enviando = true
        defer { enviando = false }
        do {
            try await store.pagarMembresia(metodo: metodo, titular: titular, numero: numero,
                                           venceMes: venceMes, venceAnio: venceAnio)
            numero = ""; venceMes = 0; venceAnio = 0; cvv = ""
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func actualizar() async {
        actualizando = true
        defer { actualizando = false }
        await store.actualizarMembresia()
    }
}

#Preview {
    MembresiaView()
        .environment(AppStore.preview())
}
