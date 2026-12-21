"""Письма о заявках менеджеров. Отправляются в фоне: сбой SMTP не ломает запрос."""

import logging
from email.message import EmailMessage

import aiosmtplib

from app.core.config import settings

logger = logging.getLogger(__name__)


async def send_email(to: str, subject: str, body: str) -> bool:
    if not settings.smtp_host:
        logger.info("SMTP не настроен, письмо «%s» для %s не отправлено", subject, to)
        return False
    if "@" not in to:
        logger.info("У получателя %s нет email, письмо «%s» пропущено", to, subject)
        return False
    message = EmailMessage()
    message["Subject"] = subject
    message["From"] = settings.smtp_from
    message["To"] = to
    message.set_content(body)
    try:
        await aiosmtplib.send(
            message,
            hostname=settings.smtp_host,
            port=settings.smtp_port,
            username=settings.smtp_user or None,
            password=settings.smtp_password or None,
            start_tls=settings.smtp_starttls,
            timeout=10,
        )
    except (aiosmtplib.SMTPException, OSError) as exc:
        logger.warning("Письмо «%s» для %s не отправлено: %s", subject, to, exc)
        return False
    return True


def _name(email: str, first_name: str | None, last_name: str | None) -> str:
    full = " ".join(p for p in (first_name, last_name) if p)
    return f"{full} <{email}>" if full else email


async def notify_admin_new_request(email: str, first_name: str | None, last_name: str | None):
    await send_email(
        settings.admin_notify_email,
        "Новая заявка менеджера",
        f"{_name(email, first_name, last_name)} просит роль менеджера.\n\n"
        "Принять или отклонить заявку можно в админке сайта: раздел «Заявки».",
    )


async def notify_user_decision(email: str, approved: bool):
    if approved:
        subject = "Заявка менеджера одобрена"
        body = "Ваша заявка одобрена. Войдите на сайт заново — в меню появится раздел «Мои отели»."
    else:
        subject = "Заявка менеджера отклонена"
        body = "К сожалению, администратор отклонил заявку. Её можно подать снова из профиля."
    await send_email(email, subject, body)


async def send_code(email: str, purpose: str, code: str) -> None:
    from app.core.config import settings as cfg

    if purpose == "verify_email":
        subject = f"Код подтверждения email: {code}"
        intro = "Чтобы подтвердить email, введите этот код в профиле на сайте или в приложении:"
    else:
        subject = f"Код для сброса пароля: {code}"
        intro = "Вы запросили сброс пароля. Введите этот код на странице «Забыли пароль?»:"
    await send_email(
        email,
        subject,
        f"{intro}\n\n    {code}\n\nКод действует {cfg.code_ttl_minutes} минут. "
        "Если это были не вы — просто проигнорируйте письмо.",
    )
