"use client";

import { Badge, Stack, Tabs, Text, Title } from "@mantine/core";
import { IconBuilding, IconChartBar, IconUserCheck } from "@tabler/icons-react";

import { BookingStatsPanel } from "@/components/BookingStatsPanel";
import { ManageHotels } from "@/components/ManageHotels";
import { ManagerRequests, usePendingRequests } from "@/components/ManagerRequests";
import { RequireAuth } from "@/components/RequireAuth";

function Admin() {
  const pending = usePendingRequests(true);
  const count = pending.data?.length ?? 0;
  return (
    <Stack gap={24}>
      <Stack gap={4}>
        <Title order={1} fz={{ base: 30, sm: 40 }}>Админка</Title>
        <Text c="dimmed">Заявки менеджеров, все отели и статистика броней</Text>
      </Stack>
      <Tabs defaultValue="requests" color="ink">
        <Tabs.List mb={20}>
          <Tabs.Tab value="requests" leftSection={<IconUserCheck size={18} />}
            rightSection={count > 0 ? <Badge color="red" size="sm" circle>{count}</Badge> : null}>
            Заявки
          </Tabs.Tab>
          <Tabs.Tab value="hotels" leftSection={<IconBuilding size={18} />}>Все отели</Tabs.Tab>
          <Tabs.Tab value="stats" leftSection={<IconChartBar size={18} />}>Статистика</Tabs.Tab>
        </Tabs.List>
        <Tabs.Panel value="requests"><ManagerRequests /></Tabs.Panel>
        <Tabs.Panel value="hotels"><ManageHotels showOwner /></Tabs.Panel>
        <Tabs.Panel value="stats" keepMounted={false}><BookingStatsPanel /></Tabs.Panel>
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
