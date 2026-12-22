"""Email-подтверждения через SMTP (Этап 2, без отдельного Notification Service).

Письмо отправляется в фоне после ответа клиенту (FastAPI BackgroundTasks): сбой SMTP
не должен ломать уже подтверждённое бронирование. Ошибка пишется в лог.
Для разработки подходит Mailtrap или локальный Mailpit из docker-compose.
"""

import logging
from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from email.message import EmailMessage
from html import escape

import aiosmtplib

from app.core.config import settings
from app.models.booking import Booking

logger = logging.getLogger(__name__)

MONTHS = [
    "января", "февраля", "марта", "апреля", "мая", "июня",
    "июля", "августа", "сентября", "октября", "ноября", "декабря",
]  # fmt: skip


@dataclass(frozen=True)
class BookingEmail:
    """Снимок данных брони: фоновой задаче не нужна сессия БД."""

    booking_id: int
    to: str
    hotel_name: str
    room_type: str
    check_in: date
    check_out: date
    nights: int
    total_price: Decimal
    currency: str
    cancel_reason: str | None = None

    @classmethod
    def from_booking(cls, booking: Booking) -> "BookingEmail | None":
        if not booking.guest_email:
            return None
        return cls(
            booking_id=booking.id,
            to=booking.guest_email,
            hotel_name=booking.hotel_name or f"Номер #{booking.room_id}",
            room_type=booking.room_type or "",
            check_in=booking.check_in,
            check_out=booking.check_out,
            nights=booking.nights,
            total_price=booking.total_price,
            currency=booking.currency or "",
            cancel_reason=booking.cancel_reason,
        )


def _fmt_date(value: date) -> str:
    return f"{value.day} {MONTHS[value.month - 1]} {value.year}"


def _nights_word(n: int) -> str:
    if n % 10 == 1 and n % 100 != 11:
        return "ночь"
    if 2 <= n % 10 <= 4 and not 12 <= n % 100 <= 14:
        return "ночи"
    return "ночей"


TITLES = {
    "confirmed": "Бронирование подтверждено",
    "cancelled": "Бронирование отменено",
    "rescheduled": "Даты брони изменены",
    "reminder": "Завтра заезд",
}


def build_message(data: BookingEmail, kind: str) -> EmailMessage:
    confirmed = kind != "cancelled"
    title = TITLES.get(kind, TITLES["confirmed"])
    lines = [
        f"{title}: №{data.booking_id}",
        "",
        f"Отель: {data.hotel_name}",
        f"Номер: {data.room_type}",
        f"Заезд: {_fmt_date(data.check_in)}",
        f"Выезд: {_fmt_date(data.check_out)}",
        f"Ночей: {data.nights}",
        f"Итого: {data.total_price:.2f} {data.currency}",
    ]
    reason = data.cancel_reason if not confirmed else None
    if kind == "reminder":
        lines += ["", "Ждём вас завтра! чек брони можно скачать в разделе «Мои брони»."]
    if kind == "rescheduled":
        lines += ["", "Новые даты сохранены, номер за вами."]
    if reason:
        lines.append(f"Причина отмены: {reason}")
    if not confirmed:
        lines += ["", "Номер возвращён в продажу. Будем рады видеть вас снова!"]

    table = [
        ("Отель", data.hotel_name),
        ("Номер", data.room_type),
        ("Заезд", _fmt_date(data.check_in)),
        ("Выезд", _fmt_date(data.check_out)),
        ("Ночей", f"{data.nights} {_nights_word(data.nights)}"),
        ("Итого", f"{data.total_price:.2f} {data.currency}"),
    ]
    if reason:
        table.append(("Причина отмены", reason))
    rows = "".join(
        f"<tr><td style='color:#8a8a8a;padding:4px 16px 4px 0'>{escape(k)}</td>"
        f"<td style='padding:4px 0'><b>{escape(v)}</b></td></tr>"
        for k, v in table
    )
    accent = "#FFDD2D" if confirmed else "#F2F2F2"
    html = f"""<!doctype html><html>
<body style="font-family:Arial,sans-serif;background:#f5f4f2;padding:24px">
<div style="max-width:520px;margin:auto;background:#fff;border-radius:24px;overflow:hidden">
<div style="background:{accent};padding:24px 28px"><h2 style="margin:0">{escape(title)}</h2>
<div style="margin-top:4px">Бронь №{data.booking_id}</div></div>
<div style="padding:20px 28px">
<table style="border-collapse:collapse;font-size:15px">{rows}</table></div>
</div></body></html>"""

    msg = EmailMessage()
    msg["Subject"] = f"{title} — {data.hotel_name}"
    msg["From"] = settings.smtp_from
    msg["To"] = data.to
    msg.set_content("\n".join(lines))
    msg.add_alternative(html, subtype="html")
    return msg


async def send_booking_email(data: BookingEmail | None, kind: str) -> bool:
    if data is None:
        return False
    if not settings.smtp_host:
        logger.info(
            "SMTP не настроен, письмо «%s» по брони %s не отправлено", kind, data.booking_id
        )
        return False

    return await _deliver(build_message(data, kind), f"«{kind}» по брони {data.booking_id}")


async def _deliver(message: EmailMessage, label: str) -> bool:
    for attempt in (1, 2):
        try:
            await aiosmtplib.send(
                message,
                hostname=settings.smtp_host,
                port=settings.smtp_port,
                username=settings.smtp_user or None,
                password=settings.smtp_password or None,
                start_tls=settings.smtp_starttls,
                use_tls=settings.smtp_use_tls,
                timeout=settings.smtp_timeout,
            )
            logger.info("Письмо %s отправлено", label)
            return True
        except (aiosmtplib.SMTPException, OSError) as exc:
            logger.warning("SMTP: попытка %d не удалась: %s", attempt, exc)
    logger.error("Письмо %s не отправлено", label)
    return False


@dataclass(frozen=True)
class WaitlistEmail:
    entry_id: int
    to: str
    hotel_name: str
    room_type: str
    check_in: date
    check_out: date
    hotel_id: int | None


def build_waitlist_message(data: WaitlistEmail) -> EmailMessage:
    title = "Номер освободился"
    dates = f"{_fmt_date(data.check_in)} — {_fmt_date(data.check_out)}"
    text = (
        f"{title}!\n\nОтель: {data.hotel_name}\nНомер: {data.room_type}\nДаты: {dates}\n\n"
        "Вы были в листе ожидания. Забронируйте номер, пока его не заняли."
    )
    html = f"""<!doctype html><html>
<body style="font-family:Arial,sans-serif;background:#f5f4f2;padding:24px">
<div style="max-width:520px;margin:auto;background:#fff;border-radius:24px;overflow:hidden">
<div style="background:#FFDD2D;padding:24px 28px"><h2 style="margin:0">{escape(title)}</h2>
<div style="margin-top:4px">{escape(data.hotel_name)}</div></div>
<div style="padding:20px 28px;font-size:15px">
<p>Номер <b>{escape(data.room_type)}</b> на даты <b>{escape(dates)}</b> снова свободен.</p>
<p>Вы были в листе ожидания — забронируйте его, пока не заняли.</p></div>
</div></body></html>"""
    msg = EmailMessage()
    msg["Subject"] = f"{title} — {data.hotel_name}"
    msg["From"] = settings.smtp_from
    msg["To"] = data.to
    msg.set_content(text)
    msg.add_alternative(html, subtype="html")
    return msg


async def send_waitlist_email(data: WaitlistEmail) -> bool:
    if not settings.smtp_host:
        logger.info("SMTP не настроен, письмо листа ожидания %s не отправлено", data.entry_id)
        return False
    return await _deliver(build_waitlist_message(data), f"листа ожидания {data.entry_id}")
