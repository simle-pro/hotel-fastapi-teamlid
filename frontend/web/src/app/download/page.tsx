"use client";

import { Box, Button, Group, Paper, SimpleGrid, Skeleton, Stack, Text, ThemeIcon, Title } from "@mantine/core";
import { IconArrowRight, IconBrandAndroid, IconBrandApple, IconCheck, IconWorld } from "@tabler/icons-react";
import { useQuery } from "@tanstack/react-query";
import dayjs from "dayjs";
import Link from "next/link";
import { QRCodeSVG } from "qrcode.react";
import { useSyncExternalStore, type ReactNode } from "react";

import { PhoneFrame } from "@/components/PhoneFrame";
import { loadManifest, mb, type DownloadFile } from "@/lib/downloads";
import { t } from "@/lib/i18n";

const INK = "#21201F";

/** Адрес сайта в браузере (на сервере — пустая строка, чтобы не было расхождения при гидрации). */
function useOrigin() {
  return useSyncExternalStore(
    () => () => {},
    () => window.location.origin,
    () => "",
  );
}

/** Крупная кнопка в стиле магазинов приложений: «Скачать APK для / Android». */
function StoreButton({ file, icon, caption, title }: { file?: DownloadFile; icon: ReactNode; caption: string; title: string }) {
  const content = (
    <Group gap={12} wrap="nowrap">
      {icon}
      <Stack gap={0} align="flex-start">
        <Text fz={12} lh={1.2} c="rgba(255,255,255,.7)">
          {file ? `${caption} · ${mb(file.size)}` : t("Скоро")}
        </Text>
        <Text fz={19} fw={700} lh={1.2} c="#fff">
          {title}
        </Text>
      </Stack>
    </Group>
  );
  return file ? (
    <a className="store-btn" href={`/downloads/${file.file}`} download>
      {content}
    </a>
  ) : (
    <div className="store-btn store-btn--off" aria-disabled>
      {content}
    </div>
  );
}

function Chip({ children }: { children: ReactNode }) {
  return <div className="hero-chip">{children}</div>;
}

function DeviceCard({
  icon,
  iconBg,
  title,
  text,
  action,
}: {
  icon: ReactNode;
  iconBg: string;
  title: string;
  text: string;
  action: ReactNode;
}) {
  return (
    <Paper radius={24} p={26} bg="var(--hb-card)" withBorder style={{ borderColor: "var(--hb-border)" }}>
      <Stack gap={14} h="100%">
        <ThemeIcon size={52} radius={14} bg={iconBg}>
          {icon}
        </ThemeIcon>
        <Title order={3} fz={21}>
          {title}
        </Title>
        <Text c="dimmed" fz={15} style={{ flex: 1 }}>
          {text}
        </Text>
        {action}
      </Stack>
    </Paper>
  );
}

function Step({ n, title, text }: { n: number; title: string; text: string }) {
  return (
    <Paper radius={24} p={24} bg="var(--hb-card)" withBorder style={{ borderColor: "var(--hb-border)" }}>
      <Group gap={16} align="flex-start" wrap="nowrap">
        <ThemeIcon size={40} radius="xl" color="brand" c={INK} fw={800} fz={17}>
          {n}
        </ThemeIcon>
        <Stack gap={6}>
          <Text fw={700} fz={17}>
            {title}
          </Text>
          <Text c="dimmed" fz={14.5}>
            {text}
          </Text>
        </Stack>
      </Group>
    </Paper>
  );
}

export default function DownloadPage() {
  const manifest = useQuery({ queryKey: ["mobile-manifest"], queryFn: loadManifest });
  const m = manifest.data;
  const origin = useOrigin();
  // Телефон не откроет localhost, поэтому в QR — адрес компьютера в локальной сети из manifest.json.
  const siteBase = m?.api_base ? m.api_base.replace(/\/api\/?$/, "") : origin;
  const smartLink = siteBase ? `${siteBase}/get` : "";
  const apk = m?.files.apk;
  const ipa = m?.files.ipa;
  const updated = m ? dayjs(m.built_at).format("D MMMM") : null;

  return (
    <Stack gap={56} maw={1220} mx="auto">
      <section className="dl-hero">
        <div className="dl-hero__rings" aria-hidden />
        <Stack gap={0} className="dl-hero__text">
          {m && (
            <span className="dl-hero__badge">
              <i />
              {t("Версия {0}", m.version)}
              {updated && t(" · обновлено {0}", updated)}
            </span>
          )}
          <Title order={1} className="dl-hero__title">
            {t("Бронируйте отели")}
            <br />
            {t("в пару касаний")}
          </Title>
          <Text className="dl-hero__lead">
            {t("Ищите, сравнивайте и бронируйте номера прямо с телефона. Вход тем же аккаунтом, что и на сайте.")}
          </Text>

          {manifest.isPending ? (
            <Group gap={14} mt={32}>
              <Skeleton h={64} w={220} radius={16} />
              <Skeleton h={64} w={250} radius={16} />
            </Group>
          ) : (
            <Group gap={14} mt={32}>
              <StoreButton
                file={apk}
                caption={t("Скачать APK для")}
                title="Android"
                icon={<IconBrandAndroid size={28} color="#3DDC84" />}
              />
              <StoreButton
                file={ipa}
                caption={t("Скачать IPA для")}
                title={t("iPhone и iPad")}
                icon={<IconBrandApple size={28} color="#fff" />}
              />
            </Group>
          )}

          <div className="dl-hero__qr">
            <Box className="dl-hero__qr-code">
              {smartLink ? <QRCodeSVG value={smartLink} size={96} fgColor={INK} /> : <Skeleton w={96} h={96} />}
            </Box>
            <Stack gap={4}>
              <Text fw={700} fz={16} c={INK}>
                {t("Один QR-код для всех телефонов")}
              </Text>
              <Text fz={14} c="#6B6863">
                {t("iPhone скачает IPA, Android скачает APK")}
              </Text>
              <Link href="/how-it-works" className="dl-hero__link">
                {t("Как забронировать номер")} <IconArrowRight size={15} />
              </Link>
            </Stack>
          </div>
        </Stack>

        <div className="dl-hero__phones" aria-hidden>
          <PhoneFrame src="/app-screens/hotel.jpg" alt="" className="dl-hero__phone dl-hero__phone--back" />
          <PhoneFrame src="/app-screens/home.jpg" alt="" className="dl-hero__phone dl-hero__phone--front" />
          <Chip>
            <span className="hero-chip__ok">
              <IconCheck size={18} stroke={3} />
            </span>
            <div>
              <b>{t("Бронь подтверждена")}</b>
              <small>Pamir Garden · 11 {t("ночей")}</small>
            </div>
          </Chip>
        </div>
      </section>

      <Stack gap={20}>
        <Title order={2} fz={28}>
          {t("Выберите устройство")}
        </Title>
        <SimpleGrid cols={{ base: 1, sm: 3 }} spacing={20}>
          <DeviceCard
            icon={<IconBrandAndroid size={28} color="#2E9D3A" />}
            iconBg="#E3F6E1"
            title="Android"
            text={t("Скачайте файл и установите приложение за минуту. Android 7 и новее.")}
            action={
              <Button component="a" href={apk ? `/downloads/${apk.file}` : undefined} download disabled={!apk} radius={12} size="md" c={INK}>
                {apk ? t("Скачать APK") : t("Скоро")}
              </Button>
            }
          />
          <DeviceCard
            icon={<IconBrandApple size={28} color={INK} />}
            iconBg="#EEEEEC"
            title={t("iPhone и iPad")}
            text={t("Скачайте IPA и установите приложение на iPhone или iPad.")}
            action={
              <Button component="a" href={ipa ? `/downloads/${ipa.file}` : undefined} download disabled={!ipa} radius={12} size="md" color="dark" bg={ipa ? INK : undefined}>
                {ipa ? t("Скачать IPA") : t("Скоро")}
              </Button>
            }
          />
          <DeviceCard
            icon={<IconWorld size={28} color="#2F72D6" />}
            iconBg="#E2EEFC"
            title={t("Браузер")}
            text={t("Ничего не нужно устанавливать: сайт работает на любом устройстве.")}
            action={
              <Button component={Link} href="/" variant="light" color="ink" c="ink.8" radius={12} size="md">
                {t("Открыть сайт")}
              </Button>
            }
          />
        </SimpleGrid>
      </Stack>

      <Stack gap={20}>
        <Title order={2} fz={28}>
          {t("Как установить")}
        </Title>
        <SimpleGrid cols={{ base: 1, sm: 3 }} spacing={20}>
          <Step n={1} title={t("Скачайте")} text={t("Отсканируйте QR-код: телефон сам получит нужный файл, APK или IPA.")} />
          <Step
            n={2}
            title={t("Установите")}
            text={t("Android: разрешите установку из этого источника. iPhone: доверьте разработчику в Настройках.")}
          />
          <Step n={3} title={t("Войдите")} text={t("Запустите «Отели» и войдите своим аккаунтом сайта.")} />
        </SimpleGrid>
      </Stack>
    </Stack>
  );
}
