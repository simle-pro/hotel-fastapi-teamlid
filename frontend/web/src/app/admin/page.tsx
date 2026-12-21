"use client";

import { Badge, Box, Group, Paper, SimpleGrid, Skeleton, Stack, Tabs, Text, ThemeIcon, Title } from "@mantine/core";
import {
  IconBed,
  IconBuilding,
  IconCalendarStats,
  IconChartBar,
  IconCoin,
  IconShieldCheck,
  IconUserCheck,
} from "@tabler/icons-react";
import { useQuery } from "@tanstack/react-query";
import dayjs from "dayjs";
import { useState, type ReactNode } from "react";

import { BookingStatsPanel } from "@/components/BookingStatsPanel";
import { ManageHotels } from "@/components/ManageHotels";
import { ManagerRequests, usePendingRequests } from "@/components/ManagerRequests";
import { RequireAuth } from "@/components/RequireAuth";
import { BookingApi, HotelApi } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { money } from "@/lib/format";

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
      className={onClick ? "admin-kpi admin-kpi-click" : "admin-kpi"}
      style={{
        background: highlight ? "#FFDD2D" : "rgba(255,255,255,0.07)",
        border: highlight ? "none" : "1px solid rgba(255,255,255,0.08)",
        cursor: onClick ? "pointer" : "default",
      }}
    >
      <Group justify="space-between" align="flex-start" wrap="nowrap">
        <Stack gap={2}>
          <Text fz={30} fw={800} lh={1.1} c={highlight ? "#21201F" : "white"}>
            {value}
          </Text>
          <Text fz={14} fw={600} c={highlight ? "#21201F" : "rgba(255,255,255,0.85)"}>
            {label}
          </Text>
          {hint && (
            <Text fz={12} c={highlight ? "rgba(33,32,31,0.7)" : "rgba(255,255,255,0.5)"}>
              {hint}
            </Text>
          )}
        </Stack>
        <ThemeIcon
          size={40}
          radius={14}
          style={{
            background: highlight ? "rgba(33,32,31,0.1)" : "rgba(255,221,45,0.14)",
            color: highlight ? "#21201F" : "#FFDD2D",
          }}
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
      <Paper
        radius={36}
        p={{ base: 22, sm: 32 }}
        pos="relative"
        style={{ background: "#21201F", overflow: "hidden" }}
      >
        {/* мягкое жёлтое свечение в углу */}
        <Box
          pos="absolute"
          style={{
            width: 420,
            height: 420,
            right: -120,
            top: -220,
            borderRadius: "50%",
            background: "radial-gradient(circle, rgba(255,221,45,0.35) 0%, rgba(255,221,45,0) 70%)",
            pointerEvents: "none",
          }}
        />
        <Stack gap={24} pos="relative">
          <Group justify="space-between" align="flex-start" gap={16}>
            <Stack gap={6}>
              <Group gap={8}>
                <Badge
                  radius="xl"
                  size="lg"
                  leftSection={<IconShieldCheck size={14} />}
                  style={{ background: "rgba(255,221,45,0.14)", color: "#FFDD2D" }}
                >
                  Администратор
                </Badge>
                <Text fz={14} c="rgba(255,255,255,0.55)">
                  {dayjs().format("D MMMM YYYY")}
                </Text>
              </Group>
              <Title order={1} fz={{ base: 30, sm: 42 }} c="white" lh={1.1}>
                Панель управления
              </Title>
              <Text c="rgba(255,255,255,0.65)" fz={16}>
                {user?.first_name ? `${user.first_name}, з` : "З"}аявки менеджеров, каталог отелей и статистика броней —
                всё в одном месте
              </Text>
            </Stack>
          </Group>
          <SimpleGrid cols={{ base: 2, md: 4 }} spacing={12}>
            <Kpi
              icon={<IconUserCheck size={20} />}
              value={loading(pending, count)}
              label="Новые заявки"
              hint={count ? "Ждут решения" : "Всё разобрано"}
              highlight={count > 0}
              onClick={() => setTab("requests")}
            />
            <Kpi
              icon={<IconBuilding size={20} />}
              value={loading(hotels, hotels.data?.length ?? 0)}
              label="Отелей"
              hint={`${rooms} номеров всего`}
              onClick={() => setTab("hotels")}
            />
            <Kpi
              icon={<IconCalendarStats size={20} />}
              value={loading(stats, month)}
              label="Броней за 30 дней"
              hint={stats.data ? `${stats.data.upcoming} предстоящих` : undefined}
              onClick={() => setTab("stats")}
            />
            <Kpi
              icon={<IconCoin size={20} />}
              value={loading(stats, revenue ? money(revenue.amount, revenue.currency) : "—")}
              label="Выручка"
              hint={stats.data ? `отмен ${Math.round(stats.data.cancel_rate * 100)}%` : undefined}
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
            Заявки
          </Tabs.Tab>
          <Tabs.Tab value="hotels" leftSection={<IconBed size={18} />}>
            Отели и номера
          </Tabs.Tab>
          <Tabs.Tab value="stats" leftSection={<IconChartBar size={18} />}>
            Статистика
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
