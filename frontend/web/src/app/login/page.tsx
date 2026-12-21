"use client";

import { Anchor, Button, PasswordInput, Stack, Text, TextInput } from "@mantine/core";
import { useForm } from "@mantine/form";
import { notifications } from "@mantine/notifications";
import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import { Suspense, useEffect, useState } from "react";

import { AuthCard } from "@/components/AuthCard";
import { errorMessage } from "@/lib/api";
import { useAuth } from "@/lib/auth";

function safeNext(next: string | null) {
  return next && next.startsWith("/") && !next.startsWith("//") ? next : "/profile";
}

function LoginForm() {
  const { login, isAuthenticated } = useAuth();
  const router = useRouter();
  const params = useSearchParams();
  const next = safeNext(params.get("next"));
  const [loading, setLoading] = useState(false);

  // Уже вошли — сразу в профиль (или туда, куда шли).
  useEffect(() => {
    if (isAuthenticated && !loading) router.replace(next);
  }, [isAuthenticated, loading, next, router]);

  const form = useForm({
    initialValues: { email: "", password: "" },
    validate: {
      // email пользователя или логин администратора (например, use1)
      email: (v) => (v.trim() ? null : "Введите email или логин"),
      password: (v) => (v ? null : "Введите пароль"),
    },
  });

  const submit = form.onSubmit(async ({ email, password }) => {
    setLoading(true);
    try {
      const user = await login(email, password);
      notifications.show({ color: "green", message: `С возвращением${user.first_name ? `, ${user.first_name}` : ""}!` });
      router.replace(next);
    } catch (e) {
      form.setFieldError("password", errorMessage(e));
    } finally {
      setLoading(false);
    }
  });

  return (
    <AuthCard title="Вход" subtitle="Чтобы бронировать и смотреть свои поездки">
      <form onSubmit={submit}>
        <Stack gap={14}>
          <TextInput label="Email или логин" placeholder="you@example.com" autoComplete="username" {...form.getInputProps("email")} />
          <PasswordInput label="Пароль" autoComplete="current-password" {...form.getInputProps("password")} />
          <Anchor component={Link} href="/forgot-password" fz="sm" c="dimmed" ta="right" mt={-6}>
            Забыли пароль?
          </Anchor>
          <Button type="submit" size="lg" radius="lg" loading={loading} mt={6}>Войти</Button>
          <Text ta="center" c="dimmed">
            Нет аккаунта?{" "}
            <Anchor component={Link} href={`/register?next=${encodeURIComponent(next)}`} fw={600} c="ink.9">
              Зарегистрироваться
            </Anchor>
          </Text>
        </Stack>
      </form>
    </AuthCard>
  );
}

export default function LoginPage() {
  return (
    <Suspense>
      <LoginForm />
    </Suspense>
  );
}
