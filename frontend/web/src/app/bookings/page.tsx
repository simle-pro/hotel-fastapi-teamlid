"use client";

import { Badge, Button, Group, Modal, Paper, SegmentedControl, SimpleGrid, Skeleton, Stack, Text, Title } from "@mantine/core";
import { notifications } from "@mantine/notifications";
import { IconCalendarOff } from "@tabler/icons-react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import dayjs from "dayjs";
import Link from "next/link";
import { useState } from "react";

import { HotelCover } from "@/components/HotelCover";
import { RequireAuth } from "@/components/RequireAuth";
import { EmptyState, ErrorState } from "@/components/States";
import { BookingApi, errorMessage, type Booking, type BookingStatus } from "@/lib/api";
import { humanDate, humanDateYear, money, nightsLabel, roomTypeLabel } from "@/lib/format";

const STATUS: Record<BookingStatus, { label: string; color: string }> = {
  confirmed: { label: "Подтверждена", color: "green" },
  pending: { label: "Обрабатывается", color: "yellow" },
  cancelled: { label: "Отменена", color: "gray" },
};

const isUpcoming = (b: Booking) => b.status !== "cancelled" && dayjs(b.check_out).isAfter(dayjs(), "day");

function BookingCard({ booking, onCancel }: { booking: Booking; onCancel: (b: Booking) => void }) {
  const status = STATUS[booking.status];
  const canCancel = booking.status !== "cancelled" && dayjs(booking.check_in).isAfter(dayjs(), "day");
  return (
    <Paper radius={28} p={12} bg="var(--hb-gray)">
      <Group wrap="nowrap" align="stretch" gap={16}>
        <HotelCover seed={booking.hotel_id ?? booking.room_id} height={120} radius={20}>
          <div style={{ width: 120 }} />
        </HotelCover>
        <Stack gap={4} py={4} style={{ flex: 1, minWidth: 0 }}>
          <Group justify="space-between" wrap="nowrap" align="flex-start">
            <Text fw={700} fz={18} lineClamp={1}>
              {booking.hotel_name ?? `Номер #${booking.room_id}`}
            </Text>
            <Badge color={status.color} variant="filled" c={booking.status === "pending" ? "ink.9" : undefined}>
              {status.label}
            </Badge>
          </Group>
          <Text c="dimmed" fz={14}>
            {roomTypeLabel(booking.room_type)} · бронь №{booking.id}
          </Text>
          <Text fz={15}>
            {humanDate(booking.check_in)} — {humanDateYear(booking.check_out)}, {nightsLabel(booking.nights)}
          </Text>
          <Group justify="space-between" mt="auto">
            <Text fw={800} fz={18}>{money(booking.total_price, booking.currency)}</Text>
            {canCancel && (
              <Button variant="white" color="red" size="xs" radius="xl" onClick={() => onCancel(booking)}>
                Отменить
              </Button>
            )}
          </Group>
        </Stack>
      </Group>
    </Paper>
  );
}

function BookingsList() {
  const queryClient = useQueryClient();
  const [tab, setTab] = useState<"upcoming" | "all">("upcoming");
  const [toCancel, setToCancel] = useState<Booking | null>(null);

  const bookings = useQuery({ queryKey: ["bookings"], queryFn: BookingApi.list });

  const cancel = useMutation({
    mutationFn: (id: number) => BookingApi.cancel(id),
    onSuccess: (b) => {
      setToCancel(null);
      notifications.show({ color: "green", title: "Бронь отменена", message: `Номер в «${b.hotel_name}» возвращён в продажу` });
      queryClient.invalidateQueries({ queryKey: ["bookings"] });
      queryClient.invalidateQueries({ queryKey: ["room"] });
      queryClient.invalidateQueries({ queryKey: ["search"] });
    },
    onError: (e) => notifications.show({ color: "red", title: "Не удалось отменить", message: errorMessage(e) }),
  });

  const list = (bookings.data ?? []).filter((b) => (tab === "upcoming" ? isUpcoming(b) : true));

  return (
    <Stack gap={24} maw={880} mx="auto">
      <Group justify="space-between">
        <Title order={1} fz={{ base: 30, sm: 40 }}>Мои брони</Title>
        <SegmentedControl
          radius="xl"
          size="md"
          value={tab}
          onChange={(v) => setTab(v as typeof tab)}
          data={[
            { value: "upcoming", label: "Предстоящие" },
            { value: "all", label: "Все" },
          ]}
        />
      </Group>

      {bookings.isError ? (
        <ErrorState error={bookings.error} onRetry={() => bookings.refetch()} />
      ) : bookings.isPending ? (
        <SimpleGrid cols={1} spacing={16}>
          {[1, 2, 3].map((i) => <Skeleton key={i} h={144} radius={28} />)}
        </SimpleGrid>
      ) : list.length === 0 ? (
        <EmptyState
          icon={<IconCalendarOff size={36} />}
          title={tab === "upcoming" ? "Предстоящих поездок нет" : "Броней пока нет"}
          text="Найдите отель и забронируйте номер — он появится здесь"
          action={<Button component={Link} href="/" size="md">Найти отель</Button>}
        />
      ) : (
        <Stack gap={16}>
          {list.map((b) => <BookingCard key={b.id} booking={b} onCancel={setToCancel} />)}
        </Stack>
      )}

      <Modal opened={!!toCancel} onClose={() => setToCancel(null)} title={<Text fw={800} fz={22}>Отменить бронь?</Text>} size="sm">
        {toCancel && (
          <Stack>
            <Text c="dimmed">
              {toCancel.hotel_name}, {humanDate(toCancel.check_in)} — {humanDate(toCancel.check_out)}.
              Номер вернётся в продажу, письмо об отмене придёт на почту.
            </Text>
            <Group grow>
              <Button variant="light" color="ink" c="ink.8" onClick={() => setToCancel(null)}>Не отменять</Button>
              <Button color="red" c="white" loading={cancel.isPending} onClick={() => cancel.mutate(toCancel.id)}>
                Отменить
              </Button>
            </Group>
          </Stack>
        )}
      </Modal>
    </Stack>
  );
}

export default function BookingsPage() {
  return (
    <RequireAuth>
      <BookingsList />
    </RequireAuth>
  );
}
