"use client";

import {
  Alert,
  Anchor,
  Button,
  Group,
  Modal,
  Paper,
  PasswordInput,
  PinInput,
  ScrollArea,
  Skeleton,
  Stack,
  Text,
  Title,
  UnstyledButton,
} from "@mantine/core";
import { useForm } from "@mantine/form";
import { notifications } from "@mantine/notifications";
import { IconHeart, IconMailCheck, IconShieldLock, IconStarFilled, IconTrash } from "@tabler/icons-react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useState } from "react";

import { FavoriteButton, useFavorites } from "@/components/FavoriteButton";
import { HotelCover } from "@/components/HotelCover";
import { errorMessage, UserApi, type User } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { t } from "@/lib/i18n";

// ---------- Подтверждение email ----------

/** Жёлтая плашка, пока email не подтверждён: отправить код и ввести его тут же. */
export function VerifyEmailBanner({ user }: { user: User }) {
  const queryClient = useQueryClient();
  const [sent, setSent] = useState(false);
  const [code, setCode] = useState("");

  const send = useMutation({
    mutationFn: UserApi.sendVerification,
    onSuccess: () => {
      setSent(true);
      notifications.show({ color: "green", message: t("Код отправлен на {0}", user.email) });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });
  const verify = useMutation({
    mutationFn: (value: string) => UserApi.verifyEmail(value),
    onSuccess: () => {
      notifications.show({ color: "green", message: t("Email подтверждён") });
      queryClient.invalidateQueries({ queryKey: ["me"] });
    },
    onError: (e) => {
      setCode("");
      notifications.show({ color: "red", message: errorMessage(e) });
    },
  });

  if (user.email_verified !== false) return null;
  return (
    <Alert color="yellow" radius={24} icon={<IconMailCheck />} title={t("Подтвердите email")}>
      <Stack gap={12}>
        <Text fz={14}>
          {sent
            ? t("Введите 6 цифр из письма. Код действует 15 минут.")
            : t("На почту придут письма о бронях и отменах — убедитесь, что она ваша.")}
        </Text>
        {sent ? (
          <Group gap={12}>
            <PinInput
              length={6}
              type="number"
              oneTimeCode
              value={code}
              onChange={setCode}
              onComplete={(v) => verify.mutate(v)}
              disabled={verify.isPending}
            />
            <Anchor component="button" fz={14} c="ink.9" onClick={() => send.mutate()} disabled={send.isPending}>
              
              {t("Отправить ещё раз")}
            </Anchor>
          </Group>
        ) : (
          <Group>
            <Button radius="xl" size="sm" loading={send.isPending} onClick={() => send.mutate()}>
              
              {t("Получить код")}
            </Button>
          </Group>
        )}
      </Stack>
    </Alert>
  );
}

// ---------- Безопасность ----------

function ChangePasswordModal({ opened, onClose }: { opened: boolean; onClose: () => void }) {
  const form = useForm({
    initialValues: { current: "", password: "", repeat: "" },
    validate: {
      current: (v) => (v ? null : t("Введите текущий пароль")),
      password: (v) => (v.length >= 8 && v.length <= 72 ? null : t("От 8 до 72 символов")),
      repeat: (v, values) => (v === values.password ? null : t("Пароли не совпадают")),
    },
  });
  const close = () => {
    form.reset();
    onClose();
  };
  const change = useMutation({
    mutationFn: (v: typeof form.values) => UserApi.changePassword(v.current, v.password),
    onSuccess: () => {
      notifications.show({ color: "green", message: t("Пароль изменён") });
      close();
    },
    onError: (e) => form.setFieldError("current", errorMessage(e)),
  });
  return (
    <Modal opened={opened} onClose={close} title={<Text fw={800} fz={22}>{t("Смена пароля")}</Text>} size="sm" radius="lg">
      <form onSubmit={form.onSubmit((v) => change.mutate(v))}>
        <Stack gap={12}>
          <PasswordInput label={t("Текущий пароль")} autoComplete="current-password" {...form.getInputProps("current")} />
          <PasswordInput label={t("Новый пароль")} description={t("Не меньше 8 символов")} autoComplete="new-password"
            {...form.getInputProps("password")} />
          <PasswordInput label={t("Повторите новый пароль")} autoComplete="new-password" {...form.getInputProps("repeat")} />
          <Button type="submit" radius="xl" mt={4} loading={change.isPending}>{t("Сменить пароль")}</Button>
        </Stack>
      </form>
    </Modal>
  );
}

function DeleteAccountModal({ opened, onClose }: { opened: boolean; onClose: () => void }) {
  const { logout } = useAuth();
  const router = useRouter();
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const close = () => {
    setPassword("");
    setError(null);
    onClose();
  };
  const remove = useMutation({
    mutationFn: () => UserApi.deleteAccount(password),
    onSuccess: () => {
      notifications.show({ color: "green", message: t("Аккаунт удалён") });
      logout();
      router.replace("/");
    },
    onError: (e) => setError(errorMessage(e)),
  });
  return (
    <Modal opened={opened} onClose={close} title={<Text fw={800} fz={22}>{t("Удалить аккаунт?")}</Text>} size="sm" radius="lg">
      <Stack gap={12}>
        <Text c="dimmed">
          
          {t("Профиль удалится навсегда. Брони останутся у отелей для отчётности, но войти в аккаунт будет нельзя.")}
        </Text>
        <PasswordInput
          label={t("Пароль для подтверждения")}
          autoComplete="current-password"
          value={password}
          onChange={(e) => {
            setPassword(e.currentTarget.value);
            setError(null);
          }}
          error={error}
        />
        <Group grow mt={4}>
          <Button variant="default" radius="xl" onClick={close}>{t("Оставить")}</Button>
          <Button color="red" radius="xl" disabled={!password} loading={remove.isPending} onClick={() => remove.mutate()}>
            
            {t("Удалить")}
          </Button>
        </Group>
      </Stack>
    </Modal>
  );
}

/** Карточка «Безопасность»: смена пароля и удаление аккаунта. */
export function SecurityCard({ user }: { user: User }) {
  const [modal, setModal] = useState<"password" | "delete" | null>(null);
  return (
    <Paper p={24} radius={28} bg="var(--hb-gray)">
      <Stack gap={14}>
        <Group gap={10}>
          <IconShieldLock size={22} />
          <Title order={3}>{t("Безопасность")}</Title>
        </Group>
        <Group justify="space-between" gap={8}>
          <Text c="dimmed" fz={14}>Email {user.email_verified === false ? t("не подтверждён") : t("подтверждён")}</Text>
          <Button variant="white" color="ink" c="ink.9" radius="xl" onClick={() => setModal("password")}>
            
            {t("Сменить пароль")}
          </Button>
        </Group>
        {user.role !== "admin" && (
          <UnstyledButton onClick={() => setModal("delete")} c="red" fz={14} fw={600} style={{ alignSelf: "flex-start" }}>
            <Group gap={6}>
              <IconTrash size={16} />
              
              {t("Удалить аккаунт")}
            </Group>
          </UnstyledButton>
        )}
      </Stack>
      <ChangePasswordModal opened={modal === "password"} onClose={() => setModal(null)} />
      <DeleteAccountModal opened={modal === "delete"} onClose={() => setModal(null)} />
    </Paper>
  );
}

// ---------- Избранное ----------

/** Горизонтальная лента избранных отелей. */
export function FavoritesCard() {
  const favorites = useFavorites();
  return (
    <Paper p={20} radius={28} bg="var(--hb-gray)">
      <Group gap={10} mb={14}>
        <IconHeart size={22} />
        <Title order={3}>{t("Избранное")}</Title>
      </Group>
      {!favorites.data ? (
        <Group gap={12} wrap="nowrap">
          {[1, 2].map((i) => <Skeleton key={i} h={150} w={180} radius={20} />)}
        </Group>
      ) : favorites.data.length === 0 ? (
        <Text c="dimmed" fz={14}>
          
          {t("Нажмите ♡ на карточке отеля — он появится здесь.")}
        </Text>
      ) : (
        <ScrollArea type="never">
          <Group gap={12} wrap="nowrap" pb={4}>
            {favorites.data.map((h) => (
              <UnstyledButton key={h.id} component={Link} href={`/hotels/${h.id}`} w={180} style={{ flexShrink: 0 }}>
                <HotelCover seed={h.id} photo={h.photos?.[0]} height={110} radius={20}>
                  <div style={{ position: "absolute", top: 8, right: 8 }}>
                    <FavoriteButton hotelId={h.id} size={32} />
                  </div>
                </HotelCover>
                <Text fw={700} mt={8} lineClamp={1}>{h.name}</Text>
                <Group gap={4} c="dimmed" fz={13} wrap="nowrap">
                  <Text inherit lineClamp={1}>{h.city}</Text>
                  {h.rating > 0 && (
                    <>
                      <Text inherit>·</Text>
                      <IconStarFilled size={12} color="#FFB800" />
                      <Text inherit>{h.rating.toFixed(1)}</Text>
                    </>
                  )}
                </Group>
              </UnstyledButton>
            ))}
          </Group>
        </ScrollArea>
      )}
    </Paper>
  );
}
