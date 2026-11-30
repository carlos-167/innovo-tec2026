from django.contrib import admin
from . import models

for _m in vars(models).values():
    if isinstance(_m, type) and issubclass(_m, models.models.Model) and _m.__module__ == models.__name__:
        admin.site.register(_m)
