import pytest
from pydantic import ValidationError

from app.core.config import Settings


def test_booking_service_token_is_required(monkeypatch):
    monkeypatch.delenv("BOOKING_SERVICE_TOKEN", raising=False)
    with pytest.raises(ValidationError):
        Settings(_env_file=None)


def test_booking_service_token_must_not_be_empty(monkeypatch):
    monkeypatch.setenv("BOOKING_SERVICE_TOKEN", "")
    with pytest.raises(ValidationError):
        Settings(_env_file=None)
