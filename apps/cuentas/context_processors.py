def contexto_global(request):
    user = getattr(request, "user", None)
    ctx = {"es_personal_admin": False, "empresas_usuario": [], "pref_color": "bosque", "pref_modo": "claro", "plan_gratuito": False}
    if user is not None and user.is_authenticated:
        ctx["es_personal_admin"] = user.es_personal_admin
        ctx["empresas_usuario"] = list(user.empresas_activas())
        ctx["pref_color"] = getattr(user, "color_interfaz", "bosque") or "bosque"
        ctx["pref_modo"] = getattr(user, "modo_interfaz", "claro") or "claro"
        from apps.membresias.servicios import plan_completo

        ctx["plan_gratuito"] = not plan_completo(user)
    return ctx
