"use client";

import {
  Alert,
  Anchor,
  Badge,
  Button,
  Code,
  CopyButton,
  Group,
  List,
  Paper,
  SimpleGrid,
  Skeleton,
  Stack,
  Text,
  ThemeIcon,
  Title,
} from "@mantine/core";
import {
  IconBrandAndroid,
  IconBrandApple,
  IconBrandGooglePlay,
  IconCheck,
  IconCopy,
  IconDownload,
  IconInfoCircle,
  IconWorld,
} from "@tabler/icons-react";
import { useQuery } from "@tanstack/react-query";
import Link from "next/link";
import type { ReactNode } from "react";

/** Описание собранных файлов: его пишет scripts/build_mobile.sh в public/downloads/manifest.json. */
interface Manifest {
  version: string;
  built_at: string;
  api_base: string;
  files: Partial<Record<"apk" | "aab" | "ipa", { file: string; size: number }>>;
}

async function loadManifest(): Promise<Manifest | null> {
  const res = await fetch("/downloads/manifest.json", { cache: "no-store" });
  return res.ok ? ((await res.json()) as Manifest) : null;
}

const mb = (bytes: number) => `${(bytes / 1024 / 1024).toFixed(1)} МБ`;

function FormatCard({
  icon,
  color,
  platform,
  format,
  text,
  file,
  missing,
}: {
  icon: ReactNode;
  color: string;
  platform: string;
  format: string;
  text: string;
  file?: { file: string; size: number };
  missing: ReactNode;
}) {
  return (
    <Paper radius={28} p={22} bg="var(--hb-gray)">
      <Stack gap={14} h="100%">
        <Group justify="space-between" align="flex-start">
          <ThemeIcon size={56} radius={18} color={color}>
            {icon}
          </ThemeIcon>
          <Badge variant="filled" color="ink" radius="xl" size="lg">
            {format}
          </Badge>
        </Group>
        <Stack gap={4}>
          <Title order={3}>{platform}</Title>
          <Text c="dimmed" fz={14}>
            {text}
          </Text>
        </Stack>
        <div style={{ marginTop: "auto" }}>
          {file ? (
            <Stack gap={6}>
            <Button
              component="a"
              href={`/downloads/${file.file}`}
              download
              fullWidth
              size="md"
              radius="xl"
              leftSection={<IconDownload size={18} />}
            >
              Скачать {format}
            </Button>
            <Text c="dimmed" fz={13} ta="center">
              {mb(file.size)}
            </Text>
            </Stack>
          ) : (
            <Text c="dimmed" fz={13}>
              {missing}
            </Text>
          )}
        </div>
      </Stack>
    </Paper>
  );
}

export default function DownloadPage() {
  const manifest = useQuery({ queryKey: ["mobile-manifest"], queryFn: loadManifest });
  const m = manifest.data;
  const notBuilt = (
    <>
      Ещё не собран. Соберите командой <Code>./scripts/build_mobile.sh</Code> из корня проекта.
    </>
  );

  return (
    <Stack gap={28} maw={1100} mx="auto">
      <Stack gap={6}>
        <Title order={1} fz={{ base: 30, sm: 44 }}>
          Приложение «Отели»
        </Title>
        <Text c="dimmed" fz={17}>
          Ищите и бронируйте отели с телефона. Приложение на Flutter — выберите свою платформу.
          {m && ` Версия ${m.version}.`}
        </Text>
      </Stack>

      {manifest.isPending ? (
        <SimpleGrid cols={{ base: 1, sm: 2, md: 4 }} spacing={16}>
          {[1, 2, 3, 4].map((i) => <Skeleton key={i} h={260} radius={28} />)}
        </SimpleGrid>
      ) : (
        <SimpleGrid cols={{ base: 1, sm: 2, md: 4 }} spacing={16}>
          <FormatCard
            icon={<IconBrandAndroid size={30} />}
            color="green"
            platform="Android"
            format="APK"
            text="Установка на телефон напрямую, без магазина. Android 7 и новее."
            file={m?.files.apk}
            missing={notBuilt}
          />
          <FormatCard
            icon={<IconBrandGooglePlay size={28} />}
            color="teal"
            platform="Google Play"
            format="AAB"
            text="Android App Bundle — файл для публикации в Google Play. На телефон напрямую не ставится."
            file={m?.files.aab}
            missing={
              <>
                Собирается командой <Code>./scripts/build_mobile.sh --aab</Code>.
              </>
            }
          />
          <FormatCard
            icon={<IconBrandApple size={30} />}
            color="dark"
            platform="iPhone и iPad"
            format="IPA"
            text="Сборка для iOS возможна только на Mac с Xcode и аккаунтом Apple Developer для подписи."
            file={m?.files.ipa}
            missing={
              <>
                Соберите на Mac: <Code>flutter build ipa</Code>, затем положите файл в{" "}
                <Code style={{ wordBreak: "break-all" }}>frontend/web/public/downloads/hotel-booking.ipa</Code> и пересоберите сайт.
              </>
            }
          />
          <Paper radius={28} p={22} bg="var(--hb-gray)">
            <Stack gap={14} h="100%">
              <Group justify="space-between" align="flex-start">
                <ThemeIcon size={56} radius={18} color="blue">
                  <IconWorld size={30} />
                </ThemeIcon>
                <Badge variant="filled" color="ink" radius="xl" size="lg">
                  WEB
                </Badge>
              </Group>
              <Stack gap={4}>
                <Title order={3}>Браузер</Title>
                <Text c="dimmed" fz={14}>
                  Ничего не нужно устанавливать: этот сайт работает на любом устройстве.
                </Text>
              </Stack>
              <Button component={Link} href="/" variant="white" color="ink" c="ink.9" radius="xl" size="md" mt="auto">
                Открыть сайт
              </Button>
            </Stack>
          </Paper>
        </SimpleGrid>
      )}

      <SimpleGrid cols={{ base: 1, md: 2 }} spacing={16}>
        <Paper radius={28} p={24} withBorder style={{ borderColor: "var(--hb-border)" }}>
          <Stack gap={10}>
            <Title order={3}>Как установить APK</Title>
            <List spacing={6} type="ordered">
              <List.Item>Нажмите «Скачать APK» на телефоне (или перешлите файл на телефон).</List.Item>
              <List.Item>Откройте скачанный файл. Android попросит разрешить установку из этого источника — разрешите.</List.Item>
              <List.Item>Запустите «Отели» и войдите своим аккаунтом сайта.</List.Item>
            </List>
          </Stack>
        </Paper>
        <Paper radius={28} p={24} withBorder style={{ borderColor: "var(--hb-border)" }}>
          <Stack gap={10}>
            <Title order={3}>Адрес сервера</Title>
            <Text c="dimmed" fz={15}>
              Приложение работает с этим же сервером. Телефон и компьютер должны быть в одной сети Wi-Fi.
              Адрес можно поменять в приложении: «Профиль → Сервер».
            </Text>
            {m?.api_base ? (
              <Group gap={8}>
                <Code fz={15} p={8}>
                  {m.api_base}
                </Code>
                <CopyButton value={m.api_base}>
                  {({ copied, copy }) => (
                    <Button size="xs" variant="light" color="ink" c="ink.8" onClick={copy}
                      leftSection={copied ? <IconCheck size={14} /> : <IconCopy size={14} />}>
                      {copied ? "Скопировано" : "Копировать"}
                    </Button>
                  )}
                </CopyButton>
              </Group>
            ) : null}
            {m?.api_base && (
              <Text fz={14}>
                Открыть эту страницу с телефона:{" "}
                <Anchor href={m.api_base.replace(/\/api$/, "/download")} fw={600}>
                  {m.api_base.replace(/\/api$/, "/download")}
                </Anchor>
              </Text>
            )}
          </Stack>
        </Paper>
      </SimpleGrid>

      {m && (
        <Alert color="gray" radius={20} icon={<IconInfoCircle />}>
          Сборка от {new Date(m.built_at).toLocaleString("ru")}.
        </Alert>
      )}
    </Stack>
  );
}
