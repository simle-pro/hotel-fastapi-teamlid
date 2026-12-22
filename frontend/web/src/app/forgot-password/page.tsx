"use client";

import { Anchor, Button, PasswordInput, PinInput, Stack, Text, TextInput } from "@mantine/core";
import { useForm } from "@mantine/form";
import { notifications } from "@mantine/notifications";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useState } from "react";

import { AuthCard } from "@/components/AuthCard";
import { errorMessage, UserApi } from "@/lib/api";
import { t } from "@/lib/i18n";

/** Восстановление пароля: email → код из письма → новый пароль. */
export default function ForgotPasswordPage() {
  const router = useRouter();
  const [step, setStep] = useState<"email" | "reset">("email");
  const [loading, setLoading] = useState(false);

  const form = useForm({
    initialValues: { email: "", code: "", password: "", repeat: "" },
    validate: (v) =>
      step === "email"
        ? { email: /^\S+@\S+\.\S+$/.test(v.email.trim()) ? null : t("Введите email") }
        : {
            code: /^\d{6}$/.test(v.code) ? null : t("6 цифр из письма"),
            password: v.password.length >= 8 && v.password.length <= 72 ? null : t("От 8 до 72 символов"),
            repeat: v.repeat === v.password ? null : t("Пароли не совпадают"),
          },
  });

  const sendCode = async (email: string) => {
    setLoading(true);
    try {
      await UserApi.forgotPassword(email.trim());
      setStep("reset");
      notifications.show({ color: "green", message: t("Если аккаунт есть, код уже на почте") });
    } catch (e) {
      form.setFieldError("email", errorMessage(e));
    } finally {
      setLoading(false);
    }
  };

  const submit = form.onSubmit(async (v) => {
    if (step === "email") return sendCode(v.email);
    setLoading(true);
    try {
      await UserApi.resetPassword(v.email.trim(), v.code, v.password);
      notifications.show({ color: "green", message: t("Пароль изменён, войдите с новым паролем") });
      router.replace("/login");
    } catch (e) {
      form.setFieldError("code", errorMessage(e));
    } finally {
      setLoading(false);
    }
  });

  return (
    <AuthCard
      title={t("Восстановление пароля")}
      subtitle={step === "email" ? t("Пришлём код на почту, указанную при регистрации") : t("Код отправлен на {0}", form.values.email)}
    >
      <form onSubmit={submit}>
        <Stack gap={14}>
          {step === "email" ? (
            <TextInput label="Email" placeholder="you@example.com" autoComplete="email" {...form.getInputProps("email")} />
          ) : (
            <>
              <Stack gap={6}>
                <Text fw={500} fz="sm">{t("Код из письма")}</Text>
                <PinInput length={6} type="number" oneTimeCode size="lg" {...form.getInputProps("code")} />
                {form.errors.code && <Text c="red" fz="xs">{form.errors.code}</Text>}
              </Stack>
              <PasswordInput label={t("Новый пароль")} description={t("Не меньше 8 символов")} autoComplete="new-password"
                {...form.getInputProps("password")} />
              <PasswordInput label={t("Повторите пароль")} autoComplete="new-password" {...form.getInputProps("repeat")} />
            </>
          )}
          <Button type="submit" size="lg" radius="lg" loading={loading} mt={6}>
            {step === "email" ? t("Получить код") : t("Сменить пароль")}
          </Button>
          {step === "reset" && (
            <Button variant="subtle" color="ink" disabled={loading} onClick={() => sendCode(form.values.email)}>
              
              {t("Отправить код ещё раз")}
            </Button>
          )}
          <Text ta="center" c="dimmed">
            
            {t("Вспомнили пароль?")}{" "}
            <Anchor component={Link} href="/login" fw={600} c="ink.9">{t("Войти")}</Anchor>
          </Text>
        </Stack>
      </form>
    </AuthCard>
  );
}
