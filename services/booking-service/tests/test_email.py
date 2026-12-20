from datetime import date
from decimal import Decimal

import aiosmtplib

from app.core.config import settings
from app.services import email as email_module
from app.services.email import BookingEmail, build_message, send_booking_email

DATA = BookingEmail(
    booking_id=55,
    to="user@example.com",
    hotel_name="Hyatt Regency Dushanbe",
    room_type="standard",
    check_in=date(2030, 8, 1),
    check_out=date(2030, 8, 4),
    nights=3,
    total_price=Decimal("360.00"),
    currency="USD",
)


def test_confirmation_message():
    msg = build_message(DATA, "confirmed")
    assert msg["To"] == "user@example.com"
    assert "подтверждено" in msg["Subject"]
    text = msg.get_body(preferencelist=("plain",)).get_content()
    assert "№55" in text
    assert "1 августа 2030" in text
    assert "360.00 USD" in text
    html = msg.get_body(preferencelist=("html",)).get_content()
    assert "3 ночи" in html


def test_cancellation_message():
    msg = build_message(DATA, "cancelled")
    assert "отменено" in msg["Subject"]


async def test_smtp_disabled(monkeypatch):
    monkeypatch.setattr(settings, "smtp_host", "")
    assert await send_booking_email(DATA, "confirmed") is False


async def test_smtp_send_and_retry(monkeypatch):
    calls = []

    async def fake_send(message, **kwargs):
        calls.append(kwargs)
        if len(calls) == 1:
            raise aiosmtplib.SMTPConnectError("temporary")

    monkeypatch.setattr(settings, "smtp_host", "smtp.test")
    monkeypatch.setattr(email_module.aiosmtplib, "send", fake_send)
    assert await send_booking_email(DATA, "confirmed") is True
    assert len(calls) == 2
    assert calls[0]["hostname"] == "smtp.test"
