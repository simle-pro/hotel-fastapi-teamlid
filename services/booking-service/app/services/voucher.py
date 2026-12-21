"""PDF-ваучер брони: показать на ресепшене или распечатать.

Шрифт DejaVu Sans лежит в app/assets/fonts (лицензия Bitstream Vera — свободная):
встроенные шрифты PDF не умеют кириллицу.
"""

from pathlib import Path

from fpdf import FPDF

from app.models.booking import Booking, BookingStatus
from app.services.email import _fmt_date, _nights_word

FONTS = Path(__file__).resolve().parent.parent / "assets" / "fonts"
INK = (33, 32, 31)
GRAY = (140, 137, 132)
YELLOW = (255, 221, 45)

ROOM_TYPES = {
    "standard": "Стандарт",
    "deluxe": "Делюкс",
    "suite": "Люкс",
    "family": "Семейный",
    "single": "Одноместный",
    "double": "Двухместный",
}
STATUS = {
    BookingStatus.CONFIRMED.value: "Подтверждена",
    BookingStatus.PENDING.value: "Обрабатывается",
    BookingStatus.CANCELLED.value: "Отменена",
}


def build_voucher(booking: Booking) -> bytes:
    pdf = FPDF(format=(148, 210))  # A5, мм
    pdf.set_auto_page_break(auto=True, margin=12)
    pdf.add_font("DejaVu", "", str(FONTS / "DejaVuSans.ttf"))
    pdf.add_font("DejaVu", "B", str(FONTS / "DejaVuSans-Bold.ttf"))
    pdf.set_title(f"Бронь №{booking.id}")
    pdf.add_page()

    # Жёлтая шапка, как в письмах и на сайте.
    pdf.set_fill_color(*YELLOW)
    pdf.rect(0, 0, pdf.w, 38, style="F")
    pdf.set_text_color(*INK)
    pdf.set_xy(12, 10)
    pdf.set_font("DejaVu", "B", 18)
    pdf.cell(0, 9, "Ваучер на проживание")
    pdf.set_xy(12, 21)
    pdf.set_font("DejaVu", "", 11)
    pdf.cell(0, 6, f"Бронь №{booking.id} · {STATUS.get(booking.status, booking.status)}")

    pdf.set_xy(12, 48)
    pdf.set_font("DejaVu", "B", 16)
    pdf.multi_cell(0, 8, booking.hotel_name or f"Номер #{booking.room_id}")
    pdf.ln(2)

    room_type = ROOM_TYPES.get((booking.room_type or "").lower(), booking.room_type or "—")
    rows = [
        ("Номер", room_type),
        ("Заезд", _fmt_date(booking.check_in)),
        ("Выезд", _fmt_date(booking.check_out)),
        ("Ночей", f"{booking.nights} {_nights_word(booking.nights)}"),
    ]
    if booking.price_per_night is not None:
        rows.append(("Цена за ночь", f"{booking.price_per_night:.2f} {booking.currency or ''}"))
    rows.append(("Итого", f"{booking.total_price:.2f} {booking.currency or ''}"))
    if booking.guest_email:
        rows.append(("Гость", booking.guest_email))

    for label, value in rows:
        pdf.set_x(12)
        pdf.set_font("DejaVu", "", 11)
        pdf.set_text_color(*GRAY)
        pdf.cell(40, 8, label)
        pdf.set_font("DejaVu", "B", 11)
        pdf.set_text_color(*INK)
        pdf.cell(0, 8, value, new_x="LMARGIN", new_y="NEXT")

    pdf.ln(4)
    pdf.set_x(12)
    pdf.set_font("DejaVu", "", 9)
    pdf.set_text_color(*GRAY)
    if booking.status == BookingStatus.CANCELLED.value:
        note = "Бронь отменена, ваучер недействителен."
    else:
        note = (
            "Покажите ваучер на ресепшене при заселении. Бесплатная отмена — "
            "до дня заезда в разделе «Мои брони»."
        )
    pdf.multi_cell(0, 5, note)
    return bytes(pdf.output())
