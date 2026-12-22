"use client";

import { Badge, Button, Group, Paper, SegmentedControl, SimpleGrid, Skeleton, Stack, Text, Title } from "@mantine/core";
import { IconCalendarOff } from "@tabler/icons-react";
import { useQuery } from "@tanstack/react-query";
import dayjs from "dayjs";
import Link from "next/link";
import { useState } from "react";

import { CancelButton, canCancel, useCancelBooking } from "@/components/CancelBooking";
import { HotelCover } from "@/components/HotelCover";
import { RescheduleButton, useRescheduleBooking, VoucherButton } from "@/components/RescheduleBooking";
import { RequireAuth } from "@/components/RequireAuth";
import { EmptyState, ErrorState } from "@/components/States";
import { BookingApi, type Booking, type BookingStatus } from "@/lib/api";
import { humanDate, humanDateYear, money, nightsLabel, roomTypeLabel } from "@/lib/format";
import { t } from "@/lib/i18n";

const STATUS: Record<BookingStatus, { label: string; color: string }> = {
  confirmed: { label: "Подтверждена", color: "green" },
  pending: { label: "Обрабатывается", color: "yellow" },
  cancelled: { label: "Отменена", color: "gray" },
};

const isUpcoming = (b: Booking) => b.status !== "cancelled" && dayjs(b.check_out).isAfter(dayjs(), "day");

function BookingCard({ booking, onCancel, onReschedule }: {
  booking: Booking;
  onCancel: (b: Booking) => void;
  onReschedule: (b: Booking) => void;
}) {
  const status = STATUS[booking.status];
  return (
    <Paper radius={28} p={12} bg="var(--hb-gray)">
      <Group wrap="nowrap" align="stretch" gap={16}>
        <HotelCover seed={booking.hotel_id ?? booking.room_id} height={120} radius={20}>
          <div style={{ width: 120 }} />
        </HotelCover>
        <Stack gap={4} py={4} style={{ flex: 1, minWidth: 0 }}>
          <Group justify="space-between" wrap="nowrap" align="flex-start">
            <Text fw={700} fz={18} lineClamp={1}>
              {booking.hotel_name ?? t("Номер #{0}", booking.room_id)}
            </Text>
            <Badge color={status.color} variant="filled" c={booking.status === "pending" ? "ink.9" : undefined}>
              {t(status.label)}
            </Badge>
          </Group>
          <Text c="dimmed" fz={14}>
            {roomTypeLabel(booking.room_type)}  {t("· бронь №")}{booking.id}
          </Text>
          <Text fz={15}>
            {humanDate(booking.check_in)} — {humanDateYear(booking.check_out)}, {nightsLabel(booking.nights)}
          </Text>
          {booking.status === "cancelled" && booking.cancelled_at && (
            <Text c="dimmed" fz={13}>
              
              {t("Отменена")} {humanDate(booking.cancelled_at)}
              {booking.cancel_reason ? ` · ${booking.cancel_reason}` : ""}
            </Text>
          )}
          {booking.rescheduled_at && booking.status !== "cancelled" && (
            <Text c="dimmed" fz={13}>{t("Даты изменены")} {humanDate(booking.rescheduled_at)}</Text>
          )}
          {canCancel(booking) && booking.cancel_until && (
            <Text c="green.7" fz={13} fw={600}>
              
              {t("Бесплатная отмена до")} {humanDate(booking.cancel_until)}
            </Text>
          )}
          <Group justify="space-between" mt="auto" gap={8}>
            <Group gap={8} align="baseline">
              <Text fw={800} fz={18}>{money(booking.total_price, booking.currency)}</Text>
              {Number(booking.discount ?? 0) > 0 && (
                <>
                  <Text c="dimmed" fz={14} td="line-through">
                    {money(Number(booking.base_price), booking.currency)}
                  </Text>
                  <Badge color="green" variant="light" size="sm">
                    {booking.promo_code ? booking.promo_code : t("бонусы")} −{(booking.promo_percent ?? 0) + (booking.loyalty_percent ?? 0) > 50 ? 50 : (booking.promo_percent ?? 0) + (booking.loyalty_percent ?? 0)}%
                  </Badge>
                </>
              )}
            </Group>
            <Group gap={6}>
              {booking.status !== "cancelled" && <VoucherButton booking={booking} />}
              <RescheduleButton booking={booking} onClick={() => onReschedule(booking)} />
              <CancelButton booking={booking} size="xs" onClick={() => onCancel(booking)} />
            </Group>
          </Group>
        </Stack>
      </Group>
    </Paper>
  );
}

function BookingsList() {
  const [tab, setTab] = useState<"upcoming" | "all">("upcoming");
  const cancel = useCancelBooking();
  const reschedule = useRescheduleBooking();

  const bookings = useQuery({ queryKey: ["bookings"], queryFn: BookingApi.list });

  const list = (bookings.data ?? []).filter((b) => (tab === "upcoming" ? isUpcoming(b) : true));

  return (
    <Stack gap={24} maw={880} mx="auto">
      <Group justify="space-between">
        <Title order={1} fz={{ base: 30, sm: 40 }}>{t("Мои брони")}</Title>
        <SegmentedControl
          radius="xl"
          size="md"
          value={tab}
          onChange={(v) => setTab(v as typeof tab)}
          data={[
            { value: "upcoming", label: t("Предстоящие") },
            { value: "all", label: t("Все") },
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
          title={tab === "upcoming" ? t("Предстоящих поездок нет") : t("Броней пока нет")}
          text={t("Найдите отель и забронируйте номер — он появится здесь")}
          action={<Button component={Link} href="/" size="md">{t("Найти отель")}</Button>}
        />
      ) : (
        <Stack gap={16}>
          {list.map((b) => <BookingCard key={b.id} booking={b} onCancel={cancel.ask} onReschedule={reschedule.ask} />)}
        </Stack>
      )}

      {cancel.modal}
      {reschedule.modal}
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
