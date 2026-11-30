def contexto_global(request):
    user = getattr(request, "user", None)
    ctx = {"es_personal_admin": False, "empresas_usuario": []}
    if user is not None and user.is_authenticated:
        ctx["es_personal_admin"] = user.es_personal_admin
        ctx["empresas_usuario"] = list(user.empresas_activas())
    return ctx
