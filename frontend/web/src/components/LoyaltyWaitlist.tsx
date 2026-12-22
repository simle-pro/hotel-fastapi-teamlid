"use client";

import { ActionIcon, Badge, Group, Paper, Progress, Skeleton, Stack, Text, Title, Tooltip } from "@mantine/core";
import { notifications } from "@mantine/notifications";
import { IconAward, IconBellRinging, IconCrown, IconMedal, IconX } from "@tabler/icons-react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import Link from "next/link";

import { errorMessage, LoyaltyApi, WaitlistApi, type LoyaltyLevel } from "@/lib/api";
import { humanDate, humanDateYear, plural, roomTypeLabel } from "@/lib/format";
import { t } from "@/lib/i18n";

const LEVEL_ICON = { base: IconMedal, silver: IconAward, gold: IconCrown } as const;

function LevelStep({ level, reached, current }: { level: LoyaltyLevel; reached: boolean; current: boolean }) {
  const Icon = LEVEL_ICON[level.code];
  return (
    <Stack gap={2} align="center" style={{ flex: 1, opacity: reached ? 1 : 0.55 }}>
      <Icon size={22} color="#21201F" stroke={current ? 2.4 : 1.6} />
      <Text fz={13} fw={current ? 800 : 600} c="#21201F">
        {t(level.name)}
      </Text>
      <Text fz={12} c="#3d3510">
        {level.discount_percent ? `−${level.discount_percent}%` : "0%"} · {level.min_points}
      </Text>
    </Stack>
  );
}

/** Бонусы за поездки: баллы, уровень и сколько осталось до следующего. */
export function LoyaltyCard() {
  const loyalty = useQuery({ queryKey: ["loyalty"], queryFn: LoyaltyApi.me });
  const d = loyalty.data;
  if (loyalty.isPending) return <Skeleton h={220} radius={28} />;
  if (!d) return null;
  const Icon = LEVEL_ICON[d.level.code];
  const progress = d.next_level
    ? ((d.points - d.level.min_points) / (d.next_level.min_points - d.level.min_points)) * 100
    : 100;

  return (
    <Paper className="brand-hero" p={22} radius={28}>
      <span className="brand-hero__rings" aria-hidden />
      <Stack gap={14} pos="relative">
        <Group justify="space-between" align="flex-start">
          <Stack gap={2}>
            <Text fz={13} fw={700} c="#3d3510" tt="uppercase">
              
              {t("Бонусы за поездки")}
            </Text>
            <Group gap={8}>
              <Icon size={26} color="#21201F" />
              <Title order={3} c="#21201F">
                {t(d.level.name)}
              </Title>
            </Group>
          </Stack>
          <Stack gap={0} align="flex-end">
            <Text fz={32} fw={900} lh={1} c="#21201F">
              {d.points}
            </Text>
            <Text fz={13} c="#3d3510">
              {plural(d.points, t("балл"), t("балла"), t("баллов"))}
            </Text>
          </Stack>
        </Group>
        <Stack gap={6}>
          <Progress value={progress} color="#21201F" bg="rgba(255,255,255,.55)" radius="xl" size={10} aria-label={t("Прогресс уровня")} />
          <Text fz={14} c="#21201F" fw={600}>
            {d.next_level
              ? t("До уровня «{0}» осталось {1} {2}", t(d.next_level.name), d.points_to_next, plural(d.points_to_next, "балл", "балла", "баллов"))
              : t("У вас максимальный уровень")}
            {d.level.discount_percent > 0 && t(" · ваша скидка {0}% на все брони", d.level.discount_percent)}
          </Text>
        </Stack>
        <Group gap={4} wrap="nowrap" p={10} bg="rgba(255,255,255,.55)" style={{ borderRadius: 18 }}>
          {d.levels.map((l) => (
            <LevelStep key={l.code} level={l} reached={d.points >= l.min_points} current={l.code === d.level.code} />
          ))}
        </Group>
        <Text fz={12} c="#3d3510">
          {d.trips} {plural(d.trips, t("поездка"), t("поездки"), t("поездок"))} · {d.nights}{" "}
          {plural(d.nights, t("ночь"), t("ночи"), t("ночей"))}{t(". За поездку — 200 баллов, за каждую ночь — ещё 100.")}
        </Text>
      </Stack>
    </Paper>
  );
}

/** Лист ожидания: номера, о которых гость просил сообщить, когда освободятся. */
export function WaitlistCard() {
  const queryClient = useQueryClient();
  const list = useQuery({ queryKey: ["waitlist"], queryFn: WaitlistApi.mine });
  const leave = useMutation({
    mutationFn: (id: number) => WaitlistApi.leave(id),
    onSuccess: () => queryClient.invalidateQueries({ queryKey: ["waitlist"] }),
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });
  if (!list.data?.length) return null;

  return (
    <Paper p={20} radius={28} bg="var(--hb-gray)">
      <Group gap={10} mb={12}>
        <IconBellRinging size={22} />
        <Title order={3}>{t("Лист ожидания")}</Title>
      </Group>
      <Stack gap={8}>
        {list.data.map((w) => (
          <Group key={w.id} justify="space-between" wrap="nowrap" p={12} bg="var(--hb-card)" style={{ borderRadius: 18 }}>
            <Stack gap={2} style={{ minWidth: 0 }}>
              <Text fw={700} lineClamp={1} component={Link} href={w.hotel_id ? `/hotels/${w.hotel_id}?check_in=${w.check_in}&check_out=${w.check_out}` : "#"}>
                {w.hotel_name ?? t("Номер #{0}", w.room_id)}
              </Text>
              <Text fz={13} c="dimmed">
                {roomTypeLabel(w.room_type)} · {humanDate(w.check_in)} — {humanDateYear(w.check_out)}
              </Text>
            </Stack>
            <Group gap={6} wrap="nowrap">
              {w.status === "notified" ? (
                <Badge color="green">{t("Освободился!")}</Badge>
              ) : (
                <Badge color="brand" c="ink.9" variant="filled">{t("Ждём")}</Badge>
              )}
              <Tooltip label={t("Больше не ждать")}>
                <ActionIcon variant="subtle" color="ink" radius="xl" onClick={() => leave.mutate(w.id)} aria-label={t("Убрать из листа ожидания")}>
                  <IconX size={16} />
                </ActionIcon>
              </Tooltip>
            </Group>
          </Group>
        ))}
      </Stack>
    </Paper>
  );
}
