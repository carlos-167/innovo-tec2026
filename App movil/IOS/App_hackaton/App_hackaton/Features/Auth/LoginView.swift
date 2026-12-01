//
//  LoginView.swift
//  LÜMA (EcoCircular)
//
//  Encabezado verde con la marca y tarjeta clara con el formulario.
//

import SwiftUI

struct LoginView: View {
    @Environment(AppStore.self) private var store

    @AppStorage("login.recordarme") private var recordarme = true
    @AppStorage("login.correo") private var correoGuardado = ""

    @State private var email = ""
    @State private var contrasena = ""
    @State private var mostrarContrasena = false
    @State private var enviando = false
    @State private var error: String?
    @State private var aviso: String?
    @State private var editandoServidor = false
    @State private var servidor = ConfiguracionAPI.urlBaseTexto
    @FocusState private var campo: Campo?

    private enum Campo { case email, contrasena }

    private var formularioValido: Bool {
        email.contains("@") && !contrasena.isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                encabezado
                tarjeta
                    .padding(.horizontal, 16)
                    .offset(y: -28)
                Text(Marca.pie)
                    .font(.caption)
                    .foregroundStyle(Color.ecoTintaSuave)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(alignment: .top) {
            VStack(spacing: 0) {
                Color.ecoProfundo.frame(height: 320)
                Color.ecoFondo
            }
            .ignoresSafeArea()
        }
        .onAppear { if email.isEmpty { email = correoGuardado } }
        .alertaError($error)
        .alert("Servidor de la API", isPresented: $editandoServidor) {
            TextField("http://127.0.0.1:8000/api/v1/", text: $servidor)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Guardar") { ConfiguracionAPI.urlBaseTexto = servidor }
            Button("Usar el de mi Mac") {
                servidor = ConfiguracionAPI.urlPorDefecto
                ConfiguracionAPI.urlBaseTexto = servidor
            }
            Button("Cancelar", role: .cancel) { servidor = ConfiguracionAPI.urlBaseTexto }
        } message: {
            Text("Simulador: http://127.0.0.1:8000/api/v1/\nRender: https://<tu-servicio>.onrender.com/api/v1/")
        }
        .alert("Próximamente", isPresented: Binding(get: { aviso != nil }, set: { if !$0 { aviso = nil } })) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text(aviso ?? "")
        }
    }

    // MARK: Encabezado verde

    private var encabezado: some View {
        ZStack {
            // Círculos decorativos del mockup
            Circle().stroke(.white.opacity(0.06), lineWidth: 1).frame(width: 260).offset(x: 150, y: -40)
            Circle().stroke(.white.opacity(0.06), lineWidth: 1).frame(width: 180).offset(x: -170, y: 90)

            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    Image(systemName: "leaf.fill")
                        .font(.title2)
                        .foregroundStyle(Color.ecoMenta)
                    Text(Marca.nombre)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: 18))

                HStack(spacing: 6) {
                    Capsule().fill(Color.ecoMenta).frame(width: 18, height: 3)
                    Capsule().fill(Color.ecoNaranja).frame(width: 8, height: 3)
                }
                Text(Marca.lema)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            .padding(.top, 36)
            .padding(.bottom, 64)
        }
        .frame(maxWidth: .infinity)
        .clipped()
    }

    // MARK: Tarjeta del formulario

    private var tarjeta: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(spacing: 6) {
                    Text("Bienvenido a \(Marca.nombre)")
                        .font(.title2.bold())
                        .foregroundStyle(Color.ecoTinta)
                    Text("Accede a tu cuenta para continuar")
                        .font(.subheadline)
                        .foregroundStyle(Color.ecoTintaSuave)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)

                CampoEco(etiqueta: "Correo electrónico", icono: "envelope") {
                    TextField("nombre@empresa.com", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($campo, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { campo = .contrasena }
                }

                CampoEco(etiqueta: "Contraseña", icono: "lock") {
                    Group {
                        if mostrarContrasena {
                            TextField("Contraseña", text: $contrasena)
                        } else {
                            SecureField("Contraseña", text: $contrasena)
                        }
                    }
                    .textContentType(.password)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($campo, equals: .contrasena)
                    .submitLabel(.go)
                    .onSubmit(entrar)

                    Button {
                        mostrarContrasena.toggle()
                    } label: {
                        Image(systemName: mostrarContrasena ? "eye.slash" : "eye")
                            .foregroundStyle(Color.ecoTintaSuave)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(mostrarContrasena ? "Ocultar contraseña" : "Mostrar contraseña")
                }

                HStack {
                    Toggle(isOn: $recordarme) {
                        Text("Recordarme")
                            .font(.subheadline)
                            .foregroundStyle(Color.ecoTintaSuave)
                    }
                    .toggleStyle(CasillaEstilo())
                    Spacer()
                    Button("¿Olvidaste tu contraseña?") {
                        aviso = "La recuperación de contraseña se hará desde la web de \(Marca.nombre)."
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ecoTinta)
                }

                Button(action: entrar) {
                    if enviando { ProgressView().tint(.white) } else { Text("Iniciar sesión") }
                }
                .buttonStyle(.ecoPrincipal)
                .disabled(!formularioValido || enviando)
                .padding(.top, 4)

                cuentasDemo
            }
            .padding(22)

            HStack(spacing: 6) {
                Text("¿No tienes una cuenta?")
                    .foregroundStyle(Color.ecoTintaSuave)
                Button("Solicitar acceso") {
                    aviso = "Las empresas solicitan acceso desde la web; los particulares podrán registrarse aquí al conectar la API."
                }
                .fontWeight(.semibold)
                .foregroundStyle(Color.ecoTinta)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(Color.ecoCampo.opacity(0.6))
        }
        .background(Color.ecoSuperficie, in: .rect(cornerRadius: 24))
        .clipShape(.rect(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.ecoBorde))
        .shadow(color: .black.opacity(0.06), radius: 16, y: 6)
    }

    /// Servidor configurado y cuentas de prueba con datos estáticos (sin servidor).
    private var cuentasDemo: some View {
        VStack(spacing: 12) {
            Button {
                servidor = ConfiguracionAPI.urlBaseTexto
                editandoServidor = true
            } label: {
                Label("Servidor: \(servidor.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: ""))",
                      systemImage: "server.rack")
                    .font(.footnote)
                    .foregroundStyle(Color.ecoTintaSuave)
                    .frame(maxWidth: .infinity)
            }
            menuDemo
        }
    }

    private var menuDemo: some View {
        Menu {
            ForEach(MockData.usuarios) { usuario in
                Button {
                    entrarDemo(usuario)
                } label: {
                    Label(usuario.nombre, systemImage: "person.crop.circle")
                    Text(usuario.roles.map(\.nombre).joined(separator: ", "))
                }
            }
        } label: {
            Label("Entrar con datos de demostración", systemImage: "wand.and.stars")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.ecoVerde)
                .frame(maxWidth: .infinity)
        }
    }

    private func entrarDemo(_ usuario: Usuario) {
        guard !enviando else { return }
        enviando = true
        Task {
            defer { enviando = false }
            do {
                try await store.iniciarSesion(email: usuario.email, contrasena: "demo", demo: true)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func entrar() {
        guard formularioValido, !enviando else { return }
        enviando = true
        Task {
            defer { enviando = false }
            do {
                try await store.iniciarSesion(email: email, contrasena: contrasena)
                correoGuardado = recordarme ? email : ""
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// Casilla cuadrada para «Recordarme».
private struct CasillaEstilo: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .foregroundStyle(configuration.isOn ? Color.ecoVerde : Color.ecoBorde)
                    .font(.title3)
                configuration.label
            }
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    LoginView()
        .environment(AppStore(repositorio: InMemoryEcoRepository()))
}
