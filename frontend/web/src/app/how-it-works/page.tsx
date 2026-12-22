"use client";

import { Button, Group, Paper, SimpleGrid, Stack, Text, Title } from "@mantine/core";
import { IconBulb } from "@tabler/icons-react";
import Link from "next/link";

import { PhoneFrame } from "@/components/PhoneFrame";
import { t } from "@/lib/i18n";

interface HowStep {
  short: string;
  title: string;
  text: string;
  screen: string;
  tip?: string;
  /** Показать низ экрана (там, где главное — например, окно «Бронь подтверждена»). */
  bottom?: boolean;
}

// Тексты переводятся при выводе: t(s.title), t(s.text)…
const STEPS: HowStep[] = [
  {
    short: "Поиск",
    title: "Найдите отель",
    text: "Введите город или выберите Dushanbe, Khujand. Отфильтруйте отели по цене: до 50 $, до 100 $ и выше.",
    screen: "home",
  },
  {
    short: "Даты",
    title: "Выберите даты",
    text: "Отметьте день заезда и выезда в календаре. Количество ночей посчитается само.",
    screen: "cal",
  },
  {
    short: "Номер",
    title: "Выберите номер",
    text: "Откройте отель, посмотрите адрес и отзывы, выберите тип номера. Цена за весь срок видна сразу.",
    screen: "hotel",
  },
  {
    short: "Аккаунт",
    title: "Войдите или зарегистрируйтесь",
    text: "Имя, email, телефон и пароль. Если аккаунт уже есть на сайте, просто войдите им.",
    screen: "reg",
    tip: "Телефон в формате +992900000000",
  },
  {
    short: "Подтверждение",
    title: "Бронь подтверждена",
    text: "Нажмите «Забронировать». Вы увидите номер брони и итоговую сумму, а подтверждение придёт на email.",
    screen: "ok",
    bottom: true,
  },
  {
    short: "Мои брони",
    title: "Следите за бронями",
    text: "Во вкладке «Мои брони» видны все поездки. После отдыха можно оставить отзыв об отеле.",
    screen: "my",
  },
];

export default function HowItWorksPage() {
  return (
    <Stack gap={40} maw={1220} mx="auto">
      <Stack gap={14} align="center" ta="center" pt={{ base: 8, sm: 32 }}>
        <Text span fz={14} fw={700} px={14} py={7} bg="var(--hb-selected)" c="brand.8" style={{ borderRadius: 999 }}>
          {t("Займёт около 2 минут")}
        </Text>
        <Title order={1} fz={{ base: 36, sm: 56 }} fw={900} lts={-1.5} className="how-title">
          {t("Как забронировать")} <em>{t("номер")}</em>
        </Title>
        <Text c="dimmed" fz={{ base: 16, sm: 19 }} maw={640}>
          {t("Шесть простых шагов: от поиска отеля до подтверждения брони. Так же всё работает и на сайте, и в приложении.")}
        </Text>
        <Group gap={10} justify="center" mt={12}>
          {STEPS.map((s, i) => (
            <Group
              key={s.short}
              gap={8}
              px={14}
              py={8}
              bg="var(--hb-card)"
              style={{ border: "1px solid var(--hb-border)", borderRadius: 999 }}
            >
              <Text span w={22} h={22} fz={12} fw={800} bg="var(--hb-yellow)" c="#21201F" ta="center" lh="22px" style={{ borderRadius: "50%" }}>
                {i + 1}
              </Text>
              <Text span fz={14} fw={600}>
                {t(s.short)}
              </Text>
            </Group>
          ))}
        </Group>
      </Stack>

      <SimpleGrid cols={{ base: 1, sm: 2, md: 3 }} spacing={24}>
        {STEPS.map((s, i) => (
          <Paper
            key={s.screen}
            className="how-step"
            radius={28}
            bg="var(--hb-card)"
            withBorder
            style={{ borderColor: "var(--hb-border)", overflow: "hidden" }}
          >
            <div className={`how-step__shot ${s.bottom ? "how-step__shot--bottom" : ""}`}>
              <span className="how-step__num">{i + 1}</span>
              <PhoneFrame src={`/app-screens/${s.screen}.jpg`} alt={t(s.title)} width={250} />
            </div>
            <Stack gap={8} p={26}>
              <Title order={3} fz={21}>
                {t(s.title)}
              </Title>
              <Text c="dimmed" fz={15}>
                {t(s.text)}
              </Text>
              {s.tip && (
                <Group gap={8} mt={6} px={12} py={9} bg="var(--hb-selected)" style={{ borderRadius: 12 }} wrap="nowrap">
                  <IconBulb size={16} color="#B89C00" />
                  <Text fz={13.5} c="brand.9">
                    {t(s.tip)}
                  </Text>
                </Group>
              )}
            </Stack>
          </Paper>
        ))}
      </SimpleGrid>

      <div className="how-cta">
        <Stack gap={8} style={{ position: "relative", zIndex: 1 }}>
          <Title order={2} fz={{ base: 26, sm: 34 }} c="#21201F">
            {t("Готовы к поездке?")}
          </Title>
          <Text c="#3d3510" fz={17}>
            {t("Скачайте приложение или бронируйте прямо на сайте.")}
          </Text>
        </Stack>
        <Group gap={12} style={{ position: "relative", zIndex: 1 }}>
          <Button component={Link} href="/" size="lg" radius={16} color="dark" c="#fff">
            {t("Найти отель")}
          </Button>
          <Button
            component={Link}
            href="/download"
            size="lg"
            radius={16}
            variant="outline"
            color="dark"
            c="#21201F"
            style={{ borderColor: "rgba(33,32,31,.35)" }}
          >
            {t("Скачать приложение")}
          </Button>
        </Group>
      </div>
    </Stack>
  );
}
