"use client";

import { Alert, Avatar, Badge, Button, Group, Paper, Stack, Text, TextInput, Title } from "@mantine/core";
import { useForm } from "@mantine/form";
import { notifications } from "@mantine/notifications";
import { IconBuildingStore, IconClockHour4, IconSettings } from "@tabler/icons-react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import Link from "next/link";

import { RequireAuth } from "@/components/RequireAuth";
import { errorMessage, UserApi, type User } from "@/lib/api";
import { useAuth } from "@/lib/auth";

const ROLE_BADGE: Record<User["role"], { label: string; color: string } | null> = {
  guest: null,
  manager: { label: "менеджер", color: "brand" },
  admin: { label: "admin", color: "ink" },
};

/** Роль менеджера: статус заявки, кнопка «Стать менеджером», ссылки на разделы. */
function ManagerCard({ user }: { user: User }) {
  const queryClient = useQueryClient();
  const apply = useMutation({
    mutationFn: UserApi.requestManager,
    onSuccess: () => {
      notifications.show({ color: "green", message: "Заявка отправлена администратору" });
      queryClient.invalidateQueries({ queryKey: ["me"] });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  if (user.role === "admin") {
    return (
      <Group grow>
        <Button component={Link} href="/admin" leftSection={<IconSettings size={18} />}>Админка</Button>
        <Button component={Link} href="/my-hotels" variant="light" color="ink" c="ink.8" leftSection={<IconBuildingStore size={18} />}>Все отели</Button>
      </Group>
    );
  }
  if (user.role === "manager") {
    return <Button component={Link} href="/my-hotels" leftSection={<IconBuildingStore size={18} />}>Мои отели</Button>;
  }
  if (user.manager_status === "pending") {
    return (
      <Alert color="yellow" radius="lg" icon={<IconClockHour4 />} title="Заявка менеджера на рассмотрении">
        Администратор получил уведомление. После одобрения здесь появится раздел «Мои отели».
      </Alert>
    );
  }
  return (
    <Paper p={20} radius={24} bg="var(--hb-gray)">
      <Stack gap={10}>
        <Text fw={700}>Сдаёте отели?</Text>
        <Text c="dimmed" fz={14}>
          {user.manager_status === "rejected"
            ? "Прошлая заявка была отклонена. Можно подать её снова."
            : "Станьте менеджером: добавляйте свои отели и номера, управляйте ценами."}
        </Text>
        <Button variant="light" color="ink" c="ink.8" w="fit-content" loading={apply.isPending} onClick={() => apply.mutate()}>
          Стать менеджером
        </Button>
      </Stack>
    </Paper>
  );
}

function ProfileForm({ user }: { user: User }) {
  const queryClient = useQueryClient();
  const form = useForm({
    initialValues: {
      first_name: user.first_name ?? "",
      last_name: user.last_name ?? "",
      phone: user.phone ?? "",
    },
    validate: { phone: (v) => (!v || /^\+\d{7,15}$/.test(v) ? null : "Формат: +992900000000") },
  });

  const save = useMutation({
    mutationFn: (v: typeof form.values) =>
      UserApi.update(user.id, { first_name: v.first_name || null, last_name: v.last_name || null, phone: v.phone || null }),
    onSuccess: () => {
      notifications.show({ color: "green", message: "Профиль сохранён" });
      queryClient.invalidateQueries({ queryKey: ["me"] });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  return (
    <Stack gap={24} maw={560} mx="auto">
      <Group gap={16}>
        <Avatar size={72} radius={36} color="brand" variant="filled" fz={28}>
          {(user.first_name?.[0] ?? user.email[0]).toUpperCase()}
        </Avatar>
        <Stack gap={2}>
          <Title order={2}>{[user.first_name, user.last_name].filter(Boolean).join(" ") || "Профиль"}</Title>
          <Group gap={8}>
            <Text c="dimmed">{user.email}</Text>
            {ROLE_BADGE[user.role] && (
              <Badge color={ROLE_BADGE[user.role]!.color} variant="filled" c={user.role === "manager" ? "#21201F" : undefined}>
                {ROLE_BADGE[user.role]!.label}
              </Badge>
            )}
          </Group>
        </Stack>
      </Group>
      <ManagerCard user={user} />
      <Paper p={24} radius={28} bg="var(--hb-gray)">
        <form onSubmit={form.onSubmit((v) => save.mutate(v))}>
          <Stack gap={14}>
            <TextInput label="Имя" variant="default" {...form.getInputProps("first_name")} />
            <TextInput label="Фамилия" variant="default" {...form.getInputProps("last_name")} />
            <TextInput label="Телефон" variant="default" placeholder="+992900000000" {...form.getInputProps("phone")} />
            <Button type="submit" size="md" loading={save.isPending} disabled={!form.isDirty()}>Сохранить</Button>
          </Stack>
        </form>
      </Paper>
    </Stack>
  );
}

function Profile() {
  const { user } = useAuth();
  return user ? <ProfileForm key={user.id} user={user} /> : null;
}

export default function ProfilePage() {
  return (
    <RequireAuth>
      <Profile />
    </RequireAuth>
  );
}
