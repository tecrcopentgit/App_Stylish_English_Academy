"""Shared base for CRUD endpoints. Every endpoint states who may read, who may write,
which rows a user sees (scope) and which related objects a writer may point at (check)."""
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import IntegrityError, transaction
from rest_framework import filters, serializers, viewsets
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.permissions import IsAuthenticated

from . import audit


def has_any(user, codes):
    return any(user.has_code(c) for c in codes)


class LabelSerializer(serializers.ModelSerializer):
    """Adds <relation>_label next to every foreign key so clients can show names."""

    def to_representation(self, instance):
        data = super().to_representation(instance)
        for field in instance._meta.fields:
            if field.is_relation and field.name in data:
                related = getattr(instance, field.name)
                data[f"{field.name}_label"] = str(related) if related else None
        return data


def serializer_for(model_, fields_="__all__", read_only=()):
    meta = type("Meta", (), {"model": model_, "fields": fields_, "read_only_fields": list(read_only)})
    return type(f"{model_.__name__}Serializer", (LabelSerializer,), {"Meta": meta})


class Resource(viewsets.ModelViewSet):
    read_codes = ()      # empty: any signed-in user, limited by scope()
    write_codes = ()     # empty: nobody may write
    allow_delete = False
    own_create = False   # True when create() applies its own rule
    filter_params = ()
    search_fields = []
    filter_backends = [filters.SearchFilter]
    permission_classes = [IsAuthenticated]

    def initial(self, request, *args, **kwargs):
        super().initial(request, *args, **kwargs)
        if self.action in ("list", "retrieve"):
            if self.read_codes and not has_any(request.user, self.read_codes):
                raise PermissionDenied()
        elif self.action in ("create", "update", "partial_update", "destroy"):
            if not (self.own_create and self.action == "create") and not has_any(request.user, self.write_codes):
                raise PermissionDenied()
            if self.action == "destroy" and not self.allow_delete:
                raise PermissionDenied("Records of this type are kept for history.")

    def scope(self, queryset):
        return queryset

    def get_queryset(self):
        queryset = self.scope(self.queryset.all())
        for name in self.filter_params:
            value = self.request.query_params.get(name)
            if value:
                try:
                    queryset = queryset.filter(**{name: value})
                except (ValueError, DjangoValidationError):
                    raise ValidationError({name: "Invalid filter value."})
        if not queryset.ordered:
            queryset = queryset.order_by("-created_at", "pk")
        return queryset

    def check(self, data, instance):
        """Raise if the user may not write these values."""

    def stamp(self):
        return {}

    def _save(self, serializer, verb, **extra):
        self.check(serializer.validated_data, serializer.instance)
        try:
            with transaction.atomic():
                obj = serializer.save(**extra)
                obj.clean()
                audit.record(self.request.user, f"{obj._meta.model_name}.{verb}", obj)
        except IntegrityError:
            raise ValidationError("This conflicts with an existing record or breaks a data rule.")
        except DjangoValidationError as error:
            raise ValidationError(error.messages)
        return obj

    def perform_create(self, serializer):
        self._save(serializer, "create", **self.stamp())

    def perform_update(self, serializer):
        self._save(serializer, "update")

    def perform_destroy(self, instance):
        with transaction.atomic():
            audit.record(self.request.user, f"{instance._meta.model_name}.delete", instance)
            instance.delete()


def value_of(data, instance, name):
    return data[name] if name in data else getattr(instance, name, None)
