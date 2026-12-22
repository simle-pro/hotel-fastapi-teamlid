"use client";

import { Badge, Group, Paper, SimpleGrid, Skeleton, Stack, Tabs, Text, ThemeIcon, Title } from "@mantine/core";
import {
  IconBed,
  IconBuilding,
  IconCalendarStats,
  IconChartBar,
  IconCoin,
  IconShieldCheck,
  IconTicket,
  IconUserCheck,
} from "@tabler/icons-react";
import { useQuery } from "@tanstack/react-query";
import dayjs from "dayjs";
import { useState, type ReactNode } from "react";

import { BookingStatsPanel } from "@/components/BookingStatsPanel";
import { ManageHotels } from "@/components/ManageHotels";
import { ManagerRequests, usePendingRequests } from "@/components/ManagerRequests";
import { PromoCodesPanel } from "@/components/PromoCodesPanel";
import { RequireAuth } from "@/components/RequireAuth";
import { BookingApi, HotelApi } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { money } from "@/lib/format";
import { t } from "@/lib/i18n";

/** Плитка с цифрой в тёмной шапке админки. */
function Kpi({
  icon,
  value,
  label,
  hint,
  highlight,
  onClick,
}: {
  icon: ReactNode;
  value: ReactNode;
  label: string;
  hint?: string;
  highlight?: boolean;
  onClick?: () => void;
}) {
  return (
    <Paper
      radius={24}
      p={18}
      onClick={onClick}
      className={`admin-kpi brand-hero__tile${highlight ? " brand-hero__tile--strong" : ""}${onClick ? " admin-kpi-click" : ""}`}
      style={{ cursor: onClick ? "pointer" : "default" }}
    >
      <Group justify="space-between" align="flex-start" wrap="nowrap">
        <Stack gap={2}>
          <Text fz={30} fw={800} lh={1.1} c="#21201F">
            {value}
          </Text>
          <Text fz={14} fw={600} c="#21201F">
            {label}
          </Text>
          {hint && (
            <Text fz={12} c={highlight ? "red.7" : "rgba(33,32,31,0.6)"}>
              {hint}
            </Text>
          )}
        </Stack>
        <ThemeIcon
          size={40}
          radius={14}
          style={{ background: highlight ? "#FFDD2D" : "rgba(255,255,255,0.7)", color: "#21201F" }}
        >
          {icon}
        </ThemeIcon>
      </Group>
    </Paper>
  );
}

function Admin() {
  const { user } = useAuth();
  const [tab, setTab] = useState<string | null>("requests");
  const pending = usePendingRequests(true);
  const hotels = useQuery({ queryKey: ["my-hotels"], queryFn: HotelApi.myHotels });
  const stats = useQuery({ queryKey: ["booking-stats"], queryFn: BookingApi.stats });

  const count = pending.data?.length ?? 0;
  const rooms = hotels.data?.reduce((n, h) => n + h.rooms.reduce((m, r) => m + r.total_rooms, 0), 0) ?? 0;
  const month = stats.data?.last_30_days.reduce((n, d) => n + d.bookings, 0) ?? 0;
  const revenue = stats.data?.revenue[0];
  const loading = (q: { isPending: boolean }, v: ReactNode) =>
    q.isPending ? <Skeleton h={30} w={60} radius="md" style={{ opacity: 0.25 }} /> : v;

  return (
    <Stack gap={24}>
      <Paper radius={36} p={{ base: 22, sm: 32 }} className="brand-hero">
        <div className="brand-hero__rings" aria-hidden />
        <Stack gap={24} pos="relative">
          <Group justify="space-between" align="flex-start" gap={16}>
            <Stack gap={6}>
              <Group gap={8}>
                <Badge
                  radius="xl"
                  size="lg"
                  leftSection={<IconShieldCheck size={14} />}
                  className="brand-hero__chip"
                >
                  
                  {t("Администратор")}
                </Badge>
                <Text fz={14} c="rgba(33,32,31,0.6)">
                  {dayjs().format("D MMMM YYYY")}
                </Text>
              </Group>
              <Title order={1} fz={{ base: 30, sm: 46 }} c="#21201F" lh={1.05} style={{ letterSpacing: -1 }}>
                
                {t("Панель управления")}
              </Title>
              <Text c="#3d3510" fz={17}>
                {user?.first_name
                  ? t("{0}, заявки менеджеров, каталог отелей и статистика броней — всё в одном месте", user.first_name)
                  : t("Заявки менеджеров, каталог отелей и статистика броней — всё в одном месте")}
              </Text>
            </Stack>
          </Group>
          <SimpleGrid cols={{ base: 2, md: 4 }} spacing={12}>
            <Kpi
              icon={<IconUserCheck size={20} />}
              value={loading(pending, count)}
              label={t("Новые заявки")}
              hint={count ? t("Ждут решения") : t("Всё разобрано")}
              highlight={count > 0}
              onClick={() => setTab("requests")}
            />
            <Kpi
              icon={<IconBuilding size={20} />}
              value={loading(hotels, hotels.data?.length ?? 0)}
              label={t("Отелей")}
              hint={t("{0} номеров всего", rooms)}
              onClick={() => setTab("hotels")}
            />
            <Kpi
              icon={<IconCalendarStats size={20} />}
              value={loading(stats, month)}
              label={t("Броней за 30 дней")}
              hint={stats.data ? t("{0} предстоящих", stats.data.upcoming) : undefined}
              onClick={() => setTab("stats")}
            />
            <Kpi
              icon={<IconCoin size={20} />}
              value={loading(stats, revenue ? money(revenue.amount, revenue.currency) : "—")}
              label={t("Выручка")}
              hint={stats.data ? t("отмен {0}%", Math.round(stats.data.cancel_rate * 100)) : undefined}
              onClick={() => setTab("stats")}
            />
          </SimpleGrid>
        </Stack>
      </Paper>

      <Tabs value={tab} onChange={setTab} variant="pills" radius="xl" color="ink" classNames={{ list: "admin-tabs" }}>
        <Tabs.List mb={20}>
          <Tabs.Tab
            value="requests"
            leftSection={<IconUserCheck size={18} />}
            rightSection={count > 0 ? <Badge color="red" size="sm" circle>{count}</Badge> : null}
          >
            
            {t("Заявки")}
          </Tabs.Tab>
          <Tabs.Tab value="hotels" leftSection={<IconBed size={18} />}>
            
            {t("Отели и номера")}
          </Tabs.Tab>
          <Tabs.Tab value="stats" leftSection={<IconChartBar size={18} />}>
            
            {t("Статистика")}
          </Tabs.Tab>
          <Tabs.Tab value="promo" leftSection={<IconTicket size={18} />}>
            
            {t("Промокоды")}
          </Tabs.Tab>
        </Tabs.List>
        <Tabs.Panel value="requests">
          <ManagerRequests />
        </Tabs.Panel>
        <Tabs.Panel value="hotels">
          <ManageHotels showOwner />
        </Tabs.Panel>
        <Tabs.Panel value="stats" keepMounted={false}>
          <BookingStatsPanel />
        </Tabs.Panel>
        <Tabs.Panel value="promo">
          <PromoCodesPanel />
        </Tabs.Panel>
      </Tabs>
    </Stack>
  );
}

export default function AdminPage() {
  return (
    <RequireAuth admin>
      <Admin />
    </RequireAuth>
  );
}
