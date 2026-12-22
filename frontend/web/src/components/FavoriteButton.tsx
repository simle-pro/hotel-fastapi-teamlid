"use client";

import { ActionIcon, Tooltip } from "@mantine/core";
import { notifications } from "@mantine/notifications";
import { IconHeart, IconHeartFilled } from "@tabler/icons-react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useRouter } from "next/navigation";

import { errorMessage, HotelApi } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { t } from "@/lib/i18n";

/** Избранные отели текущего пользователя (общий кэш для всех сердечек на странице). */
export function useFavorites() {
  const { isAuthenticated } = useAuth();
  return useQuery({ queryKey: ["favorites"], queryFn: HotelApi.favorites, enabled: isAuthenticated });
}

/** Сердечко «в избранное». Гостя без входа отправляет на страницу входа. */
export function FavoriteButton({ hotelId, size = 40 }: { hotelId: number; size?: number }) {
  const { isAuthenticated } = useAuth();
  const router = useRouter();
  const queryClient = useQueryClient();
  const favorites = useFavorites();
  const active = !!favorites.data?.some((h) => h.id === hotelId);

  const toggle = useMutation({
    mutationFn: () => (active ? HotelApi.removeFavorite(hotelId) : HotelApi.addFavorite(hotelId)),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ["favorites"] });
      notifications.show({ color: "green", message: active ? t("Убрано из избранного") : t("Добавлено в избранное") });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  return (
    <Tooltip label={active ? t("Убрать из избранного") : t("В избранное")} withArrow>
      <ActionIcon
        size={size}
        radius="xl"
        variant="white"
        color={active ? "red" : "dark"}
        aria-label={active ? t("Убрать из избранного") : t("В избранное")}
        aria-pressed={active}
        loading={toggle.isPending}
        style={{ boxShadow: "0 2px 8px rgba(0,0,0,.12)" }}
        onClick={(e) => {
          // Кнопка стоит поверх ссылки-карточки: не переходим в отель.
          e.preventDefault();
          e.stopPropagation();
          if (!isAuthenticated) {
            router.push(`/login?next=${encodeURIComponent(window.location.pathname)}`);
            return;
          }
          toggle.mutate();
        }}
      >
        {active ? <IconHeartFilled size={size * 0.5} /> : <IconHeart size={size * 0.5} />}
      </ActionIcon>
    </Tooltip>
  );
}
