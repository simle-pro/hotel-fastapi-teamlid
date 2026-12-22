"use client";

import { Anchor, Button, Checkbox, Group, PasswordInput, Stack, Text, TextInput } from "@mantine/core";
import { useForm } from "@mantine/form";
import { notifications } from "@mantine/notifications";
import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import { Suspense, useEffect, useState } from "react";

import { AuthCard } from "@/components/AuthCard";
import { ApiError, errorMessage, UserApi } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { t } from "@/lib/i18n";

function RegisterForm() {
  const { login, isAuthenticated } = useAuth();
  const router = useRouter();
  const params = useSearchParams();
  const nextParam = params.get("next");
  const next = nextParam?.startsWith("/") && !nextParam.startsWith("//") ? nextParam : "/profile";
  const [loading, setLoading] = useState(false);

  // Уже вошли — регистрация не нужна, ведём в профиль.
  useEffect(() => {
    if (isAuthenticated && !loading) router.replace(next);
  }, [isAuthenticated, loading, next, router]);

  const form = useForm({
    initialValues: { first_name: "", last_name: "", email: "", phone: "", password: "", as_manager: false },
    validate: {
      email: (v) => (/^\S+@\S+\.\S+$/.test(v) ? null : t("Введите email")),
      password: (v) => (v.length >= 8 && v.length <= 72 ? null : t("От 8 до 72 символов")),
      phone: (v) => (!v || /^\+\d{7,15}$/.test(v) ? null : t("Формат: +992900000000")),
    },
  });

  const submit = form.onSubmit(async (values) => {
    setLoading(true);
    try {
      await UserApi.register({
        email: values.email,
        password: values.password,
        first_name: values.first_name || undefined,
        last_name: values.last_name || undefined,
        phone: values.phone || undefined,
        as_manager: values.as_manager,
      });
      await login(values.email, values.password);
      notifications.show({
        color: "green",
        message: values.as_manager
          ? t("Аккаунт создан. Заявка менеджера отправлена администратору — статус виден в профиле")
          : t("Аккаунт создан"),
      });
      router.replace(next);
    } catch (e) {
      if (e instanceof ApiError && e.code === "EMAIL_ALREADY_EXISTS") form.setFieldError("email", e.message);
      else notifications.show({ color: "red", title: t("Ошибка регистрации"), message: errorMessage(e) });
    } finally {
      setLoading(false);
    }
  });

  return (
    <AuthCard title={t("Регистрация")} subtitle={t("Займёт меньше минуты")}>
      <form onSubmit={submit}>
        <Stack gap={14}>
          <Group grow>
            <TextInput label={t("Имя")} autoComplete="given-name" {...form.getInputProps("first_name")} />
            <TextInput label={t("Фамилия")} autoComplete="family-name" {...form.getInputProps("last_name")} />
          </Group>
          <TextInput label="Email" placeholder="you@example.com" autoComplete="email" {...form.getInputProps("email")} />
          <TextInput label={t("Телефон")} placeholder="+992900000000" autoComplete="tel" {...form.getInputProps("phone")} />
          <PasswordInput label={t("Пароль")} description={t("Не меньше 8 символов")} autoComplete="new-password" {...form.getInputProps("password")} />
          <Checkbox
            label={t("Я менеджер — хочу размещать свои отели")}
            description={t("Администратор рассмотрит заявку. После одобрения появится раздел «Мои отели»")}
            {...form.getInputProps("as_manager", { type: "checkbox" })}
          />
          <Button type="submit" size="lg" radius="lg" loading={loading} mt={6}>{t("Создать аккаунт")}</Button>
          <Text ta="center" c="dimmed">
            
            {t("Уже есть аккаунт?")}{" "}
            <Anchor component={Link} href={`/login?next=${encodeURIComponent(next)}`} fw={600} c="ink.9">{t("Войти")}</Anchor>
          </Text>
        </Stack>
      </form>
    </AuthCard>
  );
}

export default function RegisterPage() {
  return (
    <Suspense>
      <RegisterForm />
    </Suspense>
  );
}
