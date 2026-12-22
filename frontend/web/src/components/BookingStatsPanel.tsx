"use client";

import { Box, Group, Paper, Progress, SimpleGrid, Skeleton, Stack, Text, Title, Tooltip } from "@mantine/core";
import { useQuery } from "@tanstack/react-query";
import dayjs from "dayjs";
import type { ReactNode } from "react";

import { ErrorState } from "@/components/States";
import { BookingApi, type BookingStats } from "@/lib/api";
import { money, plural } from "@/lib/format";
import { t } from "@/lib/i18n";

function Tile({ value, label, accent }: { value: ReactNode; label: string; accent?: boolean }) {
  return (
    <Paper radius={24} p={18} bg={accent ? undefined : "var(--hb-gray)"} className={accent ? "brand-hero" : undefined}>
      <Text fz={28} fw={800} lh={1.1} c={accent ? "#21201F" : undefined}>{value}</Text>
      <Text fz={14} mt={4} c={accent ? "#3d3510" : "dimmed"}>{label}</Text>
    </Paper>
  );
}

/** Столбики за 30 дней: жёлтый — новые брони в этот день, красный — отмены в этот день. */
function Days({ days }: { days: BookingStats["last_30_days"] }) {
  const max = Math.max(1, ...days.map((d) => Math.max(d.bookings, d.cancelled)));
  const bar = (value: number, color: string) => (
    <Box bg={color} style={{ flex: 1, height: `${(value / max) * 100}%`, minHeight: value ? 3 : 0, borderRadius: "3px 3px 0 0" }} />
  );
  return (
    <Paper radius={28} p={20} bg="var(--hb-gray)">
      <Group justify="space-between" mb={16}>
        <Title order={4}>{t("Брони за 30 дней")}</Title>
        <Group gap={12} fz={13} c="dimmed">
          <Group gap={6}><Box w={10} h={10} bg="#FFC800" style={{ borderRadius: 3 }} />{t("новые")}</Group>
          <Group gap={6}><Box w={10} h={10} bg="red.6" style={{ borderRadius: 3 }} />{t("отмены")}</Group>
        </Group>
      </Group>
      <Group gap={4} align="flex-end" h={140} wrap="nowrap" style={{ borderBottom: "1px solid var(--hb-border)" }}>
        {days.map((d) => (
          <Tooltip key={d.day} label={t("{0}: новых {1}, отмен {2}", dayjs(d.day).format("D MMM"), d.bookings, d.cancelled)}>
            <Group gap={1} align="flex-end" wrap="nowrap" style={{ flex: 1, height: "100%" }}>
              {bar(d.bookings, "#FFC800")}
              {bar(d.cancelled, "red.6")}
            </Group>
          </Tooltip>
        ))}
      </Group>
      <Group justify="space-between" mt={8} c="dimmed" fz={12}>
        <Text inherit>{days[0] && dayjs(days[0].day).format("D MMM")}</Text>
        <Text inherit>{t("сегодня")}</Text>
      </Group>
    </Paper>
  );
}

function Ranked({ title, rows }: { title: string; rows: { label: string; value: number; hint?: string }[] }) {
  const max = Math.max(1, ...rows.map((r) => r.value));
  return (
    <Paper radius={28} p={20} bg="var(--hb-gray)">
      <Title order={4} mb={14}>{title}</Title>
      {rows.length === 0 ? (
        <Text c="dimmed">{t("Пока пусто")}</Text>
      ) : (
        <Stack gap={12}>
          {rows.map((r) => (
            <Stack key={r.label} gap={4}>
              <Group justify="space-between" wrap="nowrap" gap={8}>
                <Text fw={600} lineClamp={1}>{r.label}</Text>
                <Text c="dimmed" fz={14} style={{ flexShrink: 0 }}>{r.hint ?? r.value}</Text>
              </Group>
              <Progress value={(r.value / max) * 100} color="ink" size="sm" radius="xl" />
            </Stack>
          ))}
        </Stack>
      )}
    </Paper>
  );
}

/** Вкладка «Статистика» в админке: данные считает Booking Service (GET /bookings/stats). */
export function BookingStatsPanel() {
  const stats = useQuery({ queryKey: ["booking-stats"], queryFn: BookingApi.stats });
  if (stats.isError) return <ErrorState error={stats.error} onRetry={() => stats.refetch()} />;
  if (!stats.data) {
    return (
      <Stack gap={16}>
        <SimpleGrid cols={{ base: 2, sm: 4 }} spacing={12}>
          {[1, 2, 3, 4].map((i) => <Skeleton key={i} h={92} radius={24} />)}
        </SimpleGrid>
        <Skeleton h={220} radius={28} />
      </Stack>
    );
  }
  const s = stats.data;
  const revenue = s.revenue.length ? s.revenue.map((r) => money(r.amount, r.currency)).join(" · ") : "—";
  return (
    <Stack gap={16}>
      <SimpleGrid cols={{ base: 2, sm: 4 }} spacing={12}>
        <Tile value={s.total} label={plural(s.total, t("бронь всего"), t("брони всего"), t("броней всего"))} />
        <Tile value={s.upcoming} label={t("впереди")} />
        <Tile value={`${Math.round(s.cancel_rate * 100)}%`} label={t("отмен")} />
        <Tile value={s.nights} label={plural(s.nights, t("ночь продана"), t("ночи продано"), t("ночей продано"))} />
      </SimpleGrid>
      <Tile accent value={revenue} label={t("Выручка по подтверждённым броням")} />
      <Days days={s.last_30_days} />
      <SimpleGrid cols={{ base: 1, md: 2 }} spacing={16}>
        <Ranked
          title={t("Популярные отели")}
          rows={s.top_hotels.map((h) => ({
            label: h.hotel_name ?? t("Отель #{0}", h.hotel_id),
            value: h.bookings,
            hint: `${h.bookings} · ${h.nights} ${plural(h.nights, t("ночь"), t("ночи"), t("ночей"))}`,
          }))}
        />
        <Ranked title={t("Причины отмен")} rows={s.cancel_reasons.map((r) => ({ label: r.reason, value: r.count }))} />
      </SimpleGrid>
    </Stack>
  );
}
