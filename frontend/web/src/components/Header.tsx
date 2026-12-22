"use client";

import { ActionIcon, Avatar, Badge, Box, Button, Group, Indicator, Menu, Text, UnstyledButton } from "@mantine/core";
import {
  IconBuildingSkyscraper,
  IconBuildingStore,
  IconCalendarEvent,
  IconChevronDown,
  IconDeviceMobile,
  IconHelpCircle,
  IconLogout,
  IconMessageCircle,
  IconSettings,
  IconUser,
} from "@tabler/icons-react";
import Link from "next/link";
import { useRouter } from "next/navigation";

import { mediaUrl } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { useChatUnread } from "@/lib/chat";

import { ColorSchemeToggle } from "./ColorSchemeToggle";
import { LanguageSwitch } from "./LanguageSwitch";
import { usePendingRequests } from "./ManagerRequests";
import { t } from "@/lib/i18n";

export function Logo() {
  return (
    <Group gap={10} wrap="nowrap">
      <Box
        w={40}
        h={40}
        bg="#21201F"
        style={{ borderRadius: 12, display: "grid", placeItems: "center" }}
      >
        <IconBuildingSkyscraper size={22} color="#FFDD2D" stroke={2.2} />
      </Box>
      <Text fw={800} fz={20} lh={1} visibleFrom="xs">
        
        {t("Отели")}
      </Text>
    </Group>
  );
}

export function Header() {
  const { user, isAuthenticated, isLoading, logout } = useAuth();
  const router = useRouter();
  const initials = user ? (user.first_name?.[0] ?? user.email[0]).toUpperCase() : "";
  const isAdmin = user?.role === "admin";
  const pending = usePendingRequests(isAdmin).data?.length ?? 0;
  const unread = useChatUnread().data ?? 0;

  return (
    <Box
      component="header"
      style={{
        position: "sticky",
        top: 0,
        zIndex: 100,
        background: "var(--hb-header)",
        backdropFilter: "blur(12px)",
        borderBottom: "1px solid var(--hb-border)",
      }}
    >
      <Group justify="space-between" h={72} px={{ base: 16, sm: 24 }} maw={1280} mx="auto">
        <Link href="/" aria-label={t("На главную")}>
          <Logo />
        </Link>

        <Group gap={8}>
          <Box visibleFrom="sm">
            <LanguageSwitch />
          </Box>
          <ColorSchemeToggle />
          <Button
            component={Link}
            href="/how-it-works"
            variant="subtle"
            color="ink"
            c="ink.8"
            size="md"
            leftSection={<IconHelpCircle size={18} />}
            visibleFrom="lg"
          >
            {t("Как это работает")}
          </Button>
          <Button
            component={Link}
            href="/download"
            variant="subtle"
            color="ink"
            c="ink.8"
            size="md"
            leftSection={<IconDeviceMobile size={18} />}
            visibleFrom="md"
          >
            
            {t("Приложение")}
          </Button>
          {isAuthenticated && (
            <Indicator disabled={!unread} label={unread} size={18} color="red" offset={6}>
              <ActionIcon
                component={Link}
                href="/chats"
                variant="light"
                color="ink"
                c="ink.8"
                size={42}
                radius="xl"
                aria-label={unread ? t("Сообщения: {0} новых", unread) : t("Сообщения")}
              >
                <IconMessageCircle size={20} />
              </ActionIcon>
            </Indicator>
          )}
          {isAuthenticated && (
            <Button
              component={Link}
              href="/bookings"
              variant="light"
              color="ink"
              c="ink.8"
              leftSection={<IconCalendarEvent size={18} />}
              size="md"
            >
              <Text span visibleFrom="xs" fw={600}>
                
                {t("Мои брони")}
              </Text>
            </Button>
          )}

          {isAuthenticated && user ? (
            <Menu position="bottom-end" radius="lg" shadow="lg" width={220}>
              <Menu.Target>
                <UnstyledButton
                  aria-label={t("Профиль")}
                  style={{ borderRadius: 999, padding: 4, background: "var(--hb-gray)" }}
                >
                  <Group gap={6} pr={8}>
                    <Indicator disabled={!pending} color="red" size={10} offset={4}>
                      <Avatar radius="xl" size={36} color="brand" variant="filled" src={mediaUrl(user?.avatar_url)}>
                        {initials}
                      </Avatar>
                    </Indicator>
                    <IconChevronDown size={16} />
                  </Group>
                </UnstyledButton>
              </Menu.Target>
              <Menu.Dropdown>
                <Menu.Label>{user.email}</Menu.Label>
                <Menu.Item leftSection={<IconUser size={16} />} component={Link} href="/profile">
                  {t("Профиль")}
                </Menu.Item>
                <Menu.Item leftSection={<IconDeviceMobile size={16} />} component={Link} href="/download">
                  {t("Приложение")}
                </Menu.Item>
                <Menu.Item leftSection={<IconHelpCircle size={16} />} component={Link} href="/how-it-works">
                  {t("Как это работает")}
                </Menu.Item>
                <Menu.Item
                  leftSection={<IconCalendarEvent size={16} />}
                  component={Link}
                  href="/bookings"
                >
                  {t("Мои брони")}
                </Menu.Item>
                <Menu.Item
                  leftSection={<IconMessageCircle size={16} />}
                  component={Link}
                  href="/chats"
                  rightSection={unread > 0 ? <Badge color="red" size="sm" circle>{unread}</Badge> : null}
                >
                  
                  {t("Сообщения")}
                </Menu.Item>
                {user.role === "manager" && (
                  <Menu.Item leftSection={<IconBuildingStore size={16} />} component={Link} href="/my-hotels">
                    
                    {t("Мои отели")}
                  </Menu.Item>
                )}
                {isAdmin && (
                  <Menu.Item
                    leftSection={<IconSettings size={16} />}
                    component={Link}
                    href="/admin"
                    rightSection={pending > 0 ? <Badge color="red" size="sm" circle>{pending}</Badge> : null}
                  >
                    
                    {t("Админка")}
                  </Menu.Item>
                )}
                <Menu.Divider />
                <Menu.Item
                  color="red"
                  leftSection={<IconLogout size={16} />}
                  onClick={() => {
                    logout();
                    router.push("/");
                  }}
                >
                  
                  {t("Выйти")}
                </Menu.Item>
              </Menu.Dropdown>
            </Menu>
          ) : (
            <Group gap={8} wrap="nowrap">
              <Button component={Link} href="/register" variant="light" color="ink" c="ink.8" size="md" visibleFrom="sm">
                
                {t("Регистрация")}
              </Button>
              <Button component={Link} href="/login" size="md" loading={isLoading} leftSection={<IconUser size={18} />}>
                
                {t("Войти")}
              </Button>
            </Group>
          )}
        </Group>
      </Group>
    </Box>
  );
}
