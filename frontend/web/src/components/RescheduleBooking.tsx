"use client";

import { Alert, Button, Group, Modal, Stack, Text } from "@mantine/core";
import { DatePicker } from "@mantine/dates";
import { useMediaQuery } from "@mantine/hooks";
import { notifications } from "@mantine/notifications";
import { IconCalendarRepeat, IconFileTypePdf, IconInfoCircle } from "@tabler/icons-react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import dayjs from "dayjs";
import { useState } from "react";

import { BookingApi, errorMessage, HotelApi, type Booking } from "@/lib/api";
import { humanDate, isoDate, money, nightsBetween, nightsLabel } from "@/lib/format";
import { t } from "@/lib/i18n";

type Range = [string | null, string | null];

/** Перенести можно подтверждённую бронь до дня заезда (то же правило, что на сервере). */
export const canReschedule = (b: Booking) => b.status === "confirmed" && dayjs(b.check_in).isAfter(dayjs(), "day");

function RescheduleForm({ booking, onClose }: { booking: Booking; onClose: () => void }) {
  const queryClient = useQueryClient();
  const wide = useMediaQuery("(min-width: 48em)");
  const [dates, setDates] = useState<Range>([booking.check_in, booking.check_out]);
  const [checkIn, checkOut] = [isoDate(dates[0]), isoDate(dates[1])];
  const nights = nightsBetween(checkIn, checkOut);
  const changed = !!checkIn && !!checkOut && (checkIn !== booking.check_in || checkOut !== booking.check_out);

  // Цена и наличие на новые даты — у Hotel Service.
  const room = useQuery({
    queryKey: ["room", booking.room_id, checkIn, checkOut],
    queryFn: () => HotelApi.room(booking.room_id, checkIn, checkOut),
    enabled: changed,
  });
  const price = room.data ? Number(room.data.price_per_night) * nights : null;

  const save = useMutation({
    mutationFn: () => BookingApi.reschedule(booking.id, checkIn!, checkOut!),
    onSuccess: (b) => {
      notifications.show({
        color: "green",
        title: t("Даты изменены"),
        message: t("{0} — {1}, письмо с новыми датами придёт на почту", humanDate(b.check_in), humanDate(b.check_out)),
      });
      queryClient.invalidateQueries({ queryKey: ["bookings"] });
      queryClient.invalidateQueries({ queryKey: ["room"] });
      onClose();
    },
    onError: (e) => notifications.show({ color: "red", title: t("Не удалось перенести"), message: errorMessage(e) }),
  });

  return (
    <Stack>
      <Text c="dimmed">
        
        {t("Сейчас:")} {humanDate(booking.check_in)} — {humanDate(booking.check_out)}, {nightsLabel(booking.nights)}{t(". Номер за вами, пока выбираете — старые даты освободятся только после переноса.")}
      </Text>
      <Group justify="center">
        <DatePicker
          type="range"
          value={dates}
          onChange={setDates}
          minDate={dayjs().add(1, "day").format("YYYY-MM-DD")}
          numberOfColumns={wide ? 2 : 1}
          allowSingleDateInRange={false}
          defaultDate={booking.check_in}
        />
      </Group>
      {changed && (
        <Alert
          radius="lg"
          color={room.data && room.data.available_rooms < 1 ? "red" : "gray"}
          icon={<IconInfoCircle />}
        >
          {room.isPending
            ? t("Проверяем наличие…")
            : room.data && room.data.available_rooms < 1
              ? t("На эти даты свободных номеров нет")
              : price !== null
                ? t("{0} · {1} (было {2})", nightsLabel(nights), money(price, room.data?.currency ?? booking.currency), money(booking.total_price, booking.currency))
                : t("Не удалось проверить цену")}
        </Alert>
      )}
      <Group grow>
        <Button variant="default" radius="xl" onClick={onClose}>{t("Отмена")}</Button>
        <Button
          radius="xl"
          disabled={!changed || nights < 1 || (!!room.data && room.data.available_rooms < 1)}
          loading={save.isPending}
          onClick={() => save.mutate()}
        >
          
          {t("Перенести")}
        </Button>
      </Group>
    </Stack>
  );
}

/** Окно переноса дат: `ask(booking)` открывает, `modal` вставляется в разметку. */
export function useRescheduleBooking() {
  const [target, setTarget] = useState<Booking | null>(null);
  const wide = useMediaQuery("(min-width: 48em)");
  const modal = (
    <Modal
      opened={!!target}
      onClose={() => setTarget(null)}
      title={<Text fw={800} fz={22}>{t("Изменить даты")}</Text>}
      size={wide ? "auto" : "sm"}
      radius="lg"
    >
      {target && <RescheduleForm key={target.id} booking={target} onClose={() => setTarget(null)} />}
    </Modal>
  );
  return { ask: setTarget, modal };
}

export function RescheduleButton({ booking, onClick }: { booking: Booking; onClick: () => void }) {
  if (!canReschedule(booking)) return null;
  return (
    <Button size="xs" radius="xl" variant="white" color="ink" c="ink.9" leftSection={<IconCalendarRepeat size={14} />}
      onClick={onClick}>
      
      {t("Даты")}
    </Button>
  );
}

/** Кнопка «чек»: PDF с данными брони для заселения. */
export function VoucherButton({ booking }: { booking: Booking }) {
  const [loading, setLoading] = useState(false);
  return (
    <Button
      size="xs"
      radius="xl"
      variant="white"
      color="ink"
      c="ink.9"
      leftSection={<IconFileTypePdf size={14} />}
      loading={loading}
      onClick={async () => {
        setLoading(true);
        try {
          await BookingApi.openVoucher(booking.id);
        } catch (e) {
          notifications.show({ color: "red", message: errorMessage(e) });
        } finally {
          setLoading(false);
        }
      }}
    >
      {t("чек")}
    </Button>
  );
}
