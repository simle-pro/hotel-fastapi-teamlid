"use client";

import { Alert, Button, Chip, Group, Modal, Stack, Text, Textarea } from "@mantine/core";
import { notifications } from "@mantine/notifications";
import { IconCalendarX, IconInfoCircle } from "@tabler/icons-react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import dayjs from "dayjs";
import { useState } from "react";

import { BookingApi, errorMessage, type Booking } from "@/lib/api";
import { humanDate } from "@/lib/format";

/** Отменить можно до дня заезда (правило Booking Service; сервер присылает готовый can_cancel). */
export const canCancel = (b: Booking) =>
  b.can_cancel ?? (b.status !== "cancelled" && dayjs(b.check_in).isAfter(dayjs(), "day"));

/** Частые причины отмены — выбираются в один тап, «Другое» открывает поле ввода. */
export const CANCEL_REASONS = ["Изменились планы", "Нашёл вариант дешевле", "Ошибся с датами", "Другое"];

/** Отмена брони с подтверждением: `ask(booking)` открывает окно, `modal` вставляется в разметку. */
export function useCancelBooking(onDone?: (b: Booking) => void) {
  const queryClient = useQueryClient();
  const [target, setTargetState] = useState<Booking | null>(null);
  const [reason, setReason] = useState<string | null>(null);
  const [other, setOther] = useState("");
  const setTarget = (b: Booking | null) => {
    setTargetState(b);
    setReason(null);
    setOther("");
  };
  const reasonText = reason === "Другое" ? other.trim() || null : reason;

  const cancel = useMutation({
    mutationFn: (id: number) => BookingApi.cancel(id, reasonText),
    onSuccess: (b) => {
      setTarget(null);
      notifications.show({
        color: "green",
        title: "Бронь отменена",
        message: `Номер в «${b.hotel_name ?? "отеле"}» возвращён в продажу, письмо придёт на почту`,
      });
      queryClient.invalidateQueries({ queryKey: ["bookings"] });
      queryClient.invalidateQueries({ queryKey: ["room"] });
      queryClient.invalidateQueries({ queryKey: ["search"] });
      onDone?.(b);
    },
    onError: (e) => notifications.show({ color: "red", title: "Не удалось отменить", message: errorMessage(e) }),
  });

  const modal = (
    <Modal
      opened={!!target}
      onClose={() => setTarget(null)}
      title={<Text fw={800} fz={22}>Отменить бронь?</Text>}
      size="sm"
      radius="lg"
    >
      {target && (
        <Stack>
          <Text c="dimmed">
            {target.hotel_name ?? `Номер #${target.room_id}`}, {humanDate(target.check_in)} — {humanDate(target.check_out)}.
            Номер вернётся в продажу, письмо об отмене придёт на почту.
          </Text>
          <Alert variant="light" color="green" radius="lg" icon={<IconInfoCircle size={18} />} p="sm">
            Отмена бесплатная — до {humanDate(target.cancel_until ?? dayjs(target.check_in).subtract(1, "day").format("YYYY-MM-DD"))} включительно.
          </Alert>
          <Stack gap={8}>
            <Text fw={700} fz={14}>Причина (необязательно)</Text>
            <Chip.Group value={reason ?? ""} onChange={(v) => setReason((v as string) || null)}>
              <Group gap={8}>
                {CANCEL_REASONS.map((r) => (
                  <Chip key={r} value={r} radius="xl" color="ink" variant="light" onClick={() => r === reason && setReason(null)}>
                    {r}
                  </Chip>
                ))}
              </Group>
            </Chip.Group>
            {reason === "Другое" && (
              <Textarea
                placeholder="Расскажите, что случилось"
                autosize
                minRows={2}
                maxLength={255}
                value={other}
                onChange={(e) => setOther(e.currentTarget.value)}
              />
            )}
          </Stack>
          <Group grow>
            <Button variant="light" color="ink" c="ink.8" onClick={() => setTarget(null)}>
              Не отменять
            </Button>
            <Button color="red" c="white" loading={cancel.isPending} onClick={() => cancel.mutate(target.id)}>
              Отменить бронь
            </Button>
          </Group>
        </Stack>
      )}
    </Modal>
  );

  return { ask: setTarget, modal, isPending: cancel.isPending };
}

/** Кнопка «Отменить бронь» — видна, только пока отмена возможна. */
export function CancelButton({ booking, onClick, size = "sm" }: { booking: Booking; onClick: () => void; size?: string }) {
  if (!canCancel(booking)) return null;
  return (
    <Button variant="light" color="red" radius="xl" size={size} leftSection={<IconCalendarX size={16} />} onClick={onClick}>
      Отменить бронь
    </Button>
  );
}
