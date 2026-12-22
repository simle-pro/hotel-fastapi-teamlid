"use client";

import { Stack, Text, Title } from "@mantine/core";

import { ManageHotels } from "@/components/ManageHotels";
import { RequireAuth } from "@/components/RequireAuth";
import { useAuth } from "@/lib/auth";
import { t } from "@/lib/i18n";

function MyHotels() {
  const { user } = useAuth();
  const isAdmin = user?.role === "admin";
  return (
    <Stack gap={24}>
      <Stack gap={4}>
        <Title order={1} fz={{ base: 30, sm: 40 }}>{isAdmin ? t("Все отели") : t("Мои отели")}</Title>
        <Text c="dimmed">
          {isAdmin
            ? t("Администратор видит и изменяет все отели")
            : t("Отели, которые вы добавили: изменяйте данные, номера и цены")}
        </Text>
      </Stack>
      <ManageHotels showOwner={isAdmin} />
    </Stack>
  );
}

export default function MyHotelsPage() {
  return (
    <RequireAuth roles={["manager", "admin"]}>
      <MyHotels />
    </RequireAuth>
  );
}
