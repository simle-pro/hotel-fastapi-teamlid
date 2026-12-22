"use client";

import { Badge, Button, Group, Paper, SegmentedControl, Skeleton, Stack, Text } from "@mantine/core";
import { notifications } from "@mantine/notifications";
import { IconCheck, IconX } from "@tabler/icons-react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";

import { EmptyState, ErrorState } from "@/components/States";
import { errorMessage, UserApi, type ManagerStatus, type User } from "@/lib/api";
import { t } from "@/lib/i18n";

const STATUS_LABEL: Record<ManagerStatus, { label: string; color: string }> = {
  pending: { label: "ждёт решения", color: "yellow" },
  approved: { label: "одобрена", color: "green" },
  rejected: { label: "отклонена", color: "red" },
};

/** Заявки на роль менеджера: админ принимает или отклоняет. */
export function ManagerRequests() {
  const queryClient = useQueryClient();
  const [filter, setFilter] = useState<ManagerStatus | "all">("pending");
  const requests = useQuery({
    queryKey: ["manager-requests", filter],
    queryFn: () => UserApi.managerRequests(filter),
  });

  const decide = useMutation({
    mutationFn: ({ user, approve }: { user: User; approve: boolean }) =>
      approve ? UserApi.approveManager(user.id) : UserApi.rejectManager(user.id),
    onSuccess: (user) => {
      notifications.show({
        color: user.manager_status === "approved" ? "green" : "gray",
        message: user.manager_status === "approved" ? t("{0} теперь менеджер", user.email) : t("Заявка {0} отклонена", user.email),
      });
      queryClient.invalidateQueries({ queryKey: ["manager-requests"] });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  return (
    <Stack gap={16}>
      <SegmentedControl
        value={filter}
        onChange={(v) => setFilter(v as ManagerStatus | "all")}
        data={[
          { value: "pending", label: t("Новые") },
          { value: "approved", label: t("Одобренные") },
          { value: "rejected", label: t("Отклонённые") },
          { value: "all", label: t("Все") },
        ]}
        w="fit-content"
      />
      {requests.isPending && [1, 2].map((i) => <Skeleton key={i} h={80} radius={24} />)}
      {requests.isError && <ErrorState error={requests.error} onRetry={() => requests.refetch()} />}
      {requests.data?.length === 0 && (
        <EmptyState
          title={filter === "pending" ? t("Новых заявок нет") : t("Заявок нет")}
          text={t("Заявка появляется, когда пользователь отмечает «Я менеджер» при регистрации или в профиле.")}
        />
      )}
      {requests.data?.map((user) => {
        const status = user.manager_status ? STATUS_LABEL[user.manager_status] : null;
        const name = [user.first_name, user.last_name].filter(Boolean).join(" ");
        return (
          <Paper key={user.id} p={18} radius={24} bg="var(--hb-gray)">
            <Group justify="space-between" wrap="nowrap">
              <Stack gap={2}>
                <Group gap={8}>
                  <Text fw={700}>{name || user.email}</Text>
                  {status && <Badge color={status.color} variant="light">{t(status.label)}</Badge>}
                </Group>
                <Text c="dimmed" fz={14}>
                  {user.email}
                  {user.phone && ` · ${user.phone}`} · id {user.id}
                </Text>
              </Stack>
              {user.manager_status === "pending" && (
                <Group gap={8} wrap="nowrap">
                  <Button
                    color="green"
                    leftSection={<IconCheck size={16} />}
                    loading={decide.isPending && decide.variables?.user.id === user.id && decide.variables.approve}
                    onClick={() => decide.mutate({ user, approve: true })}
                  >
                    
                    {t("Принять")}
                  </Button>
                  <Button
                    variant="light"
                    color="red"
                    leftSection={<IconX size={16} />}
                    loading={decide.isPending && decide.variables?.user.id === user.id && !decide.variables.approve}
                    onClick={() => decide.mutate({ user, approve: false })}
                  >
                    
                    {t("Отклонить")}
                  </Button>
                </Group>
              )}
            </Group>
          </Paper>
        );
      })}
    </Stack>
  );
}

/** Число новых заявок (для бейджа в меню и вкладке). */
export function usePendingRequests(enabled: boolean) {
  return useQuery({
    queryKey: ["manager-requests", "pending"],
    queryFn: () => UserApi.managerRequests("pending"),
    enabled,
    refetchInterval: 30_000,
  });
}
