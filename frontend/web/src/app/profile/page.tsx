"use client";

import { Avatar, Badge, Button, Group, Paper, Stack, Text, TextInput, Title } from "@mantine/core";
import { useForm } from "@mantine/form";
import { notifications } from "@mantine/notifications";
import { useMutation, useQueryClient } from "@tanstack/react-query";

import { RequireAuth } from "@/components/RequireAuth";
import { errorMessage, UserApi, type User } from "@/lib/api";
import { useAuth } from "@/lib/auth";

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
            {user.role === "admin" && <Badge color="ink" variant="filled">admin</Badge>}
          </Group>
        </Stack>
      </Group>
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
