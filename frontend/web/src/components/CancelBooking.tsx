"use client";

import { Button, Group, Modal, Stack, Text } from "@mantine/core";
import { notifications } from "@mantine/notifications";
import { IconCalendarX } from "@tabler/icons-react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import dayjs from "dayjs";
import { useState } from "react";

import { BookingApi, errorMessage, type Booking } from "@/lib/api";
import { humanDate } from "@/lib/format";

/** Отменить можно до дня заезда (правило Booking Service). */
export const canCancel = (b: Booking) => b.status !== "cancelled" && dayjs(b.check_in).isAfter(dayjs(), "day");

/** Отмена брони с подтверждением: `ask(booking)` открывает окно, `modal` вставляется в разметку. */
export function useCancelBooking(onDone?: (b: Booking) => void) {
  const queryClient = useQueryClient();
  const [target, setTarget] = useState<Booking | null>(null);

  const cancel = useMutation({
    mutationFn: (id: number) => BookingApi.cancel(id),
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
