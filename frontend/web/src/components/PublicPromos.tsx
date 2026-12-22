"use client";

import { Group, Paper, Stack, Text, UnstyledButton } from "@mantine/core";
import { useClipboard } from "@mantine/hooks";
import { notifications } from "@mantine/notifications";
import { IconCopy, IconTicket } from "@tabler/icons-react";
import { useQuery } from "@tanstack/react-query";

import { PromoApi } from "@/lib/api";
import { humanDateYear } from "@/lib/format";
import { t } from "@/lib/i18n";

/**
 * Промокоды, которые админ отметил «Показать всем». Нажатие копирует код,
 * дальше его вводят в корзине на странице отеля. Если таких кодов нет — блока нет.
 */
export function PublicPromos() {
  const promos = useQuery({ queryKey: ["promo-public"], queryFn: PromoApi.public, staleTime: 5 * 60_000 });
  const clipboard = useClipboard();
  if (!promos.data?.length) return null;

  return (
    <div className="scroll-x" style={{ gap: 12 }} aria-label={t("Промокоды")}>
      {promos.data.map((p) => (
        <UnstyledButton
          key={p.code}
          onClick={() => {
            clipboard.copy(p.code);
            notifications.show({ color: "green", message: t("Промокод {0} скопирован — введите его при бронировании", p.code) });
          }}
          aria-label={t("Скопировать промокод {0}, скидка {1}%", p.code, p.percent)}
        >
          <Paper className="brand-hero promo-ticket" radius={24} px={18} py={14} miw={260}>
            <span className="brand-hero__rings" aria-hidden />
            <Group gap={14} wrap="nowrap" pos="relative">
              <Text fw={900} fz={30} c="#21201F" lh={1}>
                −{p.percent}%
              </Text>
              <Stack gap={2} style={{ minWidth: 0 }}>
                <Group gap={6} wrap="nowrap">
                  <IconTicket size={16} color="#21201F" />
                  <Text fw={800} ff="monospace" c="#21201F">
                    {p.code}
                  </Text>
                  <IconCopy size={14} color="#3d3510" />
                </Group>
                <Text fz={13} c="#3d3510" lineClamp={1}>
                  {p.description || t("Скидка на бронирование")}
                  {p.valid_until ? t(" · до {0}", humanDateYear(p.valid_until)) : ""}
                </Text>
              </Stack>
            </Group>
          </Paper>
        </UnstyledButton>
      ))}
    </div>
  );
}
