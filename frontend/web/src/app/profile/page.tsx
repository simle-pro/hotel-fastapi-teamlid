"use client";

import {
  Alert,
  Badge,
  Box,
  Button,
  Grid,
  Group,
  Paper,
  SimpleGrid,
  Skeleton,
  Stack,
  Text,
  TextInput,
  ThemeIcon,
  Title,
  UnstyledButton,
} from "@mantine/core";
import { useForm } from "@mantine/form";
import { notifications } from "@mantine/notifications";
import {
  IconBuildingStore,
  IconCalendarEvent,
  IconChevronRight,
  IconClockHour4,
  IconDeviceMobile,
  IconLogout,
  IconMail,
  IconMoon,
  IconPhone,
  IconPlaneTilt,
  IconRosetteDiscountCheck,
  IconSearch,
  IconSettings,
  IconUserEdit,
} from "@tabler/icons-react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import dayjs from "dayjs";
import Link from "next/link";
import { useRouter } from "next/navigation";
import type { ReactNode } from "react";

import { AvatarPicker } from "@/components/AvatarPicker";
import { CancelButton, useCancelBooking } from "@/components/CancelBooking";
import { HotelCover } from "@/components/HotelCover";
import { FavoritesCard, SecurityCard, VerifyEmailBanner } from "@/components/ProfileSecurity";
import { RequireAuth } from "@/components/RequireAuth";
import { BookingApi, errorMessage, UserApi, type Booking, type User } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { humanDate, money, nightsLabel, plural, roomTypeLabel } from "@/lib/format";

const ROLE: Record<User["role"], { label: string; bg: string; c: string }> = {
  guest: { label: "Гость", bg: "var(--hb-gray-2)", c: "var(--mantine-color-text)" },
  manager: { label: "Менеджер", bg: "#FFDD2D", c: "#21201F" },
  admin: { label: "Администратор", bg: "#21201F", c: "#FFDD2D" },
};

const fullName = (u: User) => [u.first_name, u.last_name].filter(Boolean).join(" ");

// ---------- Шапка профиля ----------

function tripStats(bookings: Booking[]) {
  const active = bookings.filter((b) => b.status !== "cancelled");
  const upcoming = active
    .filter((b) => dayjs(b.check_out).isAfter(dayjs(), "day"))
    .sort((a, b) => a.check_in.localeCompare(b.check_in));
  const nights = active.reduce((n, b) => n + b.nights, 0);
  return { active, upcoming, nights };
}

function HeroStat({ value, label }: { value: ReactNode; label: string }) {
  return (
    <Box
      p={16}
      style={{
        borderRadius: 22,
        background: "rgba(255,255,255,0.07)",
        border: "1px solid rgba(255,255,255,0.08)",
      }}
    >
      <Text fz={28} fw={800} lh={1.1} c="white">
        {value}
      </Text>
      <Text fz={13} c="rgba(255,255,255,0.6)" mt={2}>
        {label}
      </Text>
    </Box>
  );
}

function ProfileHero({ user, bookings }: { user: User; bookings?: Booking[] }) {
  const role = ROLE[user.role];
  const stats = bookings ? tripStats(bookings) : null;
  const value = (n?: number) => (n === undefined ? <Skeleton h={30} w={40} radius="md" style={{ opacity: 0.2 }} /> : n);
  return (
    <Paper radius={36} p={{ base: 20, sm: 32 }} pos="relative" style={{ background: "#21201F", overflow: "hidden" }}>
      <Box
        pos="absolute"
        style={{
          width: 460,
          height: 460,
          right: -140,
          top: -240,
          borderRadius: "50%",
          background: "radial-gradient(circle, rgba(255,221,45,0.38) 0%, rgba(255,221,45,0) 70%)",
          pointerEvents: "none",
        }}
      />
      <IconPlaneTilt
        size={150}
        stroke={1}
        color="rgba(255,221,45,0.16)"
        style={{ position: "absolute", right: 28, top: 10, pointerEvents: "none" }}
      />
      <Stack gap={24} pos="relative">
        <Group gap={20} align="center" wrap="wrap">
          <AvatarPicker user={user} />
          <Stack gap={8} style={{ flex: 1, minWidth: 220 }}>
            <Group gap={10}>
              <Badge size="lg" radius="xl" fw={700} style={{ background: role.bg, color: role.c }}>
                {role.label}
              </Badge>
              {user.email_verified && (
                <Badge
                  size="lg"
                  radius="xl"
                  leftSection={<IconRosetteDiscountCheck size={14} />}
                  style={{ background: "rgba(255,255,255,0.08)", color: "rgba(255,255,255,0.85)" }}
                >
                  Email подтверждён
                </Badge>
              )}
            </Group>
            <Title order={1} fz={{ base: 28, sm: 38 }} lh={1.1} c="white">
              {fullName(user) || "Без имени"}
            </Title>
            <Group gap={8}>
              <Contact icon={<IconMail size={15} />} text={user.email} />
              {user.phone && <Contact icon={<IconPhone size={15} />} text={user.phone} />}
            </Group>
          </Stack>
        </Group>
        <SimpleGrid cols={{ base: 3 }} spacing={{ base: 8, sm: 12 }}>
          <HeroStat
            value={value(stats?.upcoming.length)}
            label={plural(stats?.upcoming.length ?? 0, "поездка впереди", "поездки впереди", "поездок впереди")}
          />
          <HeroStat value={value(stats?.active.length)} label={plural(stats?.active.length ?? 0, "бронь", "брони", "броней")} />
          <HeroStat
            value={value(stats?.nights)}
            label={`${plural(stats?.nights ?? 0, "ночь", "ночи", "ночей")} в отелях`}
          />
        </SimpleGrid>
      </Stack>
    </Paper>
  );
}

function Contact({ icon, text }: { icon: ReactNode; text: string }) {
  return (
    <Group
      gap={6}
      wrap="nowrap"
      px={12}
      py={6}
      c="rgba(255,255,255,0.8)"
      fz={14}
      style={{ borderRadius: 999, background: "rgba(255,255,255,0.08)" }}
    >
      {icon}
      <Text inherit>{text}</Text>
    </Group>
  );
}

// ---------- Ближайшая поездка ----------

function NextTrip({ bookings, onCancel }: { bookings?: Booking[]; onCancel: (b: Booking) => void }) {
  if (!bookings) return <Skeleton h={160} radius={28} />;
  const next = tripStats(bookings).upcoming[0];
  const daysLeft = next ? dayjs(next.check_in).startOf("day").diff(dayjs().startOf("day"), "day") : 0;

  return next ? (
    <Paper radius={30} p={12} bg="var(--hb-gray)">
      <Group wrap="nowrap" align="stretch" gap={16}>
        <Box visibleFrom="xs" w={170} style={{ flexShrink: 0 }}>
          <HotelCover seed={next.hotel_id ?? next.room_id} height="100%" radius={22} />
        </Box>
        <Stack gap={6} py={6} pr={6} style={{ flex: 1, minWidth: 0 }}>
          <Group gap={8}>
            <Badge radius="xl" color="brand" c="#21201F" leftSection={<IconClockHour4 size={12} />}>
              {daysLeft > 0 ? `через ${daysLeft} ${plural(daysLeft, "день", "дня", "дней")}` : "сейчас в поездке"}
            </Badge>
            <Text c="dimmed" fz={13} fw={700} tt="uppercase">
              Ближайшая поездка
            </Text>
          </Group>
          <Text fw={800} fz={22} lineClamp={1}>
            {next.hotel_name ?? `Номер #${next.room_id}`}
          </Text>
          <Text fz={15}>
            {humanDate(next.check_in)} — {humanDate(next.check_out)} · {nightsLabel(next.nights)} ·{" "}
            {roomTypeLabel(next.room_type)}
          </Text>
          <Group justify="space-between" mt="auto" gap={8}>
            <Text fw={800} fz={20}>
              {money(next.total_price, next.currency)}
            </Text>
            <Group gap={8}>
              {next.hotel_id && (
                <Button
                  component={Link}
                  href={`/hotels/${next.hotel_id}`}
                  variant="white"
                  color="ink"
                  c="ink.9"
                  radius="xl"
                  size="sm"
                >
                  Отель
                </Button>
              )}
              <CancelButton booking={next} onClick={() => onCancel(next)} />
            </Group>
          </Group>
        </Stack>
      </Group>
    </Paper>
  ) : (
    <Paper radius={30} p={24} bg="var(--hb-selected)">
      <Group justify="space-between" gap={16}>
        <Stack gap={2}>
          <Text fw={800} fz={18}>
            Поездок пока не запланировано
          </Text>
          <Text c="dimmed">Найдите отель по городу и датам — бронь появится здесь</Text>
        </Stack>
        <Button component={Link} href="/" leftSection={<IconSearch size={18} />} radius="xl">
          Найти отель
        </Button>
      </Group>
    </Paper>
  );
}

// ---------- Быстрые действия ----------

function Action({ href, icon, title, text, onClick, danger }: {
  href?: string;
  icon: ReactNode;
  title: string;
  text?: string;
  onClick?: () => void;
  danger?: boolean;
}) {
  const content = (
    <Group wrap="nowrap" gap={14} p={14} style={{ borderRadius: 20 }} className="profile-action">
      <ThemeIcon size={44} radius={14} color={danger ? "red.0" : "var(--hb-card)"} c={danger ? "red" : "ink.8"}>
        {icon}
      </ThemeIcon>
      <Stack gap={0} style={{ flex: 1, minWidth: 0 }}>
        <Text fw={700} c={danger ? "red" : undefined}>{title}</Text>
        {text && <Text c="dimmed" fz={13} lineClamp={1}>{text}</Text>}
      </Stack>
      {!danger && <IconChevronRight size={18} color="var(--hb-text-2)" />}
    </Group>
  );
  return href ? (
    <UnstyledButton component={Link} href={href}>{content}</UnstyledButton>
  ) : (
    <UnstyledButton onClick={onClick}>{content}</UnstyledButton>
  );
}

function Actions({ user }: { user: User }) {
  const { logout } = useAuth();
  const router = useRouter();
  return (
    <Paper radius={28} p={8} bg="var(--hb-gray)">
      <Stack gap={0}>
        <Action href="/bookings" icon={<IconCalendarEvent size={22} />} title="Мои брони" text="Все поездки и отмена" />
        {user.role === "manager" && (
          <Action href="/my-hotels" icon={<IconBuildingStore size={22} />} title="Мои отели" text="Отели, номера и цены" />
        )}
        {user.role === "admin" && (
          <>
            <Action href="/admin" icon={<IconSettings size={22} />} title="Админка" text="Заявки менеджеров и все отели" />
            <Action href="/my-hotels" icon={<IconBuildingStore size={22} />} title="Все отели" text="Изменение каталога" />
          </>
        )}
        <Action href="/download" icon={<IconDeviceMobile size={22} />} title="Приложение" text="Скачать для iPhone, Android и других платформ" />
        <Action
          icon={<IconLogout size={22} />}
          title="Выйти"
          danger
          onClick={() => {
            logout();
            router.push("/login");
          }}
        />
      </Stack>
    </Paper>
  );
}

// ---------- Роль менеджера ----------

function ManagerCard({ user }: { user: User }) {
  const queryClient = useQueryClient();
  const apply = useMutation({
    mutationFn: UserApi.requestManager,
    onSuccess: () => {
      notifications.show({ color: "green", message: "Заявка отправлена администратору" });
      queryClient.invalidateQueries({ queryKey: ["me"] });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  if (user.role !== "guest") return null;
  if (user.manager_status === "pending") {
    return (
      <Alert color="yellow" radius={24} icon={<IconClockHour4 />} title="Заявка менеджера на рассмотрении">
        Администратор получил уведомление. После одобрения появится раздел «Мои отели».
      </Alert>
    );
  }
  return (
    <Paper p={20} radius={28} style={{ background: "#21201F" }}>
      <Group justify="space-between" gap={12} wrap="nowrap">
        <Stack gap={4}>
          <Text fw={800} fz={18} c="#FFDD2D">Сдаёте отели?</Text>
          <Text fz={14} c="rgba(255,255,255,0.75)">
            {user.manager_status === "rejected"
              ? "Прошлая заявка отклонена — можно подать снова."
              : "Станьте менеджером и размещайте свои отели."}
          </Text>
        </Stack>
        <Button radius="xl" loading={apply.isPending} onClick={() => apply.mutate()} style={{ flexShrink: 0 }}>
          Стать менеджером
        </Button>
      </Group>
    </Paper>
  );
}

// ---------- Личные данные ----------

function PersonalData({ user }: { user: User }) {
  const queryClient = useQueryClient();
  const form = useForm({
    initialValues: {
      first_name: user.first_name ?? "",
      last_name: user.last_name ?? "",
      phone: user.phone ?? "",
    },
    validate: { phone: (v) => (!v || /^\+\d{7,15}$/.test(v) ? null : "Формат: +992900000000") },
  });

  const save = useMutation({
    mutationFn: (v: typeof form.values) =>
      UserApi.update(user.id, { first_name: v.first_name || null, last_name: v.last_name || null, phone: v.phone || null }),
    onSuccess: () => {
      notifications.show({ color: "green", message: "Профиль сохранён" });
      form.resetDirty();
      queryClient.invalidateQueries({ queryKey: ["me"] });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  return (
    <Paper p={24} radius={28} bg="var(--hb-gray)">
      <form onSubmit={form.onSubmit((v) => save.mutate(v))}>
        <Stack gap={14}>
          <Group gap={10}>
            <IconUserEdit size={22} />
            <Title order={3}>Личные данные</Title>
          </Group>
          <SimpleGrid cols={{ base: 1, xs: 2 }} spacing={12}>
            <TextInput label="Имя" variant="default" {...form.getInputProps("first_name")} />
            <TextInput label="Фамилия" variant="default" {...form.getInputProps("last_name")} />
          </SimpleGrid>
          <TextInput label="Телефон" variant="default" placeholder="+992900000000" {...form.getInputProps("phone")} />
          <TextInput label="Email" variant="default" value={user.email} disabled description="Email изменить нельзя" />
          <Button type="submit" size="md" radius="xl" loading={save.isPending} disabled={!form.isDirty()}>
            Сохранить
          </Button>
        </Stack>
      </form>
    </Paper>
  );
}

function Profile() {
  const { user } = useAuth();
  const bookings = useQuery({ queryKey: ["bookings"], queryFn: BookingApi.list, enabled: !!user });
  const cancel = useCancelBooking();
  if (!user) return null;
  return (
    <Stack gap={20} maw={1100} mx="auto">
      <ProfileHero user={user} bookings={bookings.data} />
      <VerifyEmailBanner user={user} />
      <Grid gap={20}>
        <Grid.Col span={{ base: 12, md: 7 }}>
          <Stack gap={20}>
            <NextTrip bookings={bookings.data} onCancel={cancel.ask} />
            <FavoritesCard />
            <ManagerCard user={user} />
            <PersonalData key={user.id} user={user} />
          </Stack>
        </Grid.Col>
        <Grid.Col span={{ base: 12, md: 5 }}>
          <Stack gap={20}>
            <Actions user={user} />
            <SecurityCard user={user} />
            <Group gap={8} c="dimmed" fz={13} px={8}>
              <IconMoon size={16} />
              <Text inherit>Тёмная тема переключается кнопкой в шапке</Text>
            </Group>
          </Stack>
        </Grid.Col>
      </Grid>
      {cancel.modal}
    </Stack>
  );
}

export default function ProfilePage() {
  return (
    <RequireAuth>
      <Profile />
    </RequireAuth>
  );
}
