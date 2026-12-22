"use client";

import { Avatar, Indicator } from "@mantine/core";
import { IconCalendarEvent, IconHome, IconHomeFilled, IconMessageCircle, IconUser } from "@tabler/icons-react";
import Link from "next/link";
import { usePathname } from "next/navigation";

import { mediaUrl } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { useChatUnread } from "@/lib/chat";
import { t } from "@/lib/i18n";

/**
 * Нижняя панель для телефонов в стиле нового Instagram: плавающая «капсула» с размытием,
 * только иконки, активная вкладка — на серой плашке. На планшетах и компьютерах скрыта.
 */
export function TabBar() {
  const pathname = usePathname();
  const { user } = useAuth();
  const unread = useChatUnread().data ?? 0;
  const initials = user ? (user.first_name?.[0] ?? user.email[0]).toUpperCase() : "";

  const tabs = [
    {
      href: "/",
      label: t("Отели"),
      active: pathname === "/" || pathname.startsWith("/hotels"),
      icon: (active: boolean) => (active ? <IconHomeFilled size={26} /> : <IconHome size={26} stroke={1.8} />),
    },
    {
      href: user ? "/bookings" : "/login?next=%2Fbookings",
      label: t("Мои брони"),
      active: pathname.startsWith("/bookings"),
      icon: (active: boolean) => <IconCalendarEvent size={26} stroke={active ? 2.4 : 1.8} />,
    },
    {
      href: user ? "/chats" : "/login?next=%2Fchats",
      label: unread ? t("Сообщения: {0} новых", unread) : t("Сообщения"),
      active: pathname.startsWith("/chats"),
      icon: (active: boolean) => (
        <Indicator disabled={!unread} color="red" size={9} offset={3}>
          <IconMessageCircle size={26} stroke={active ? 2.4 : 1.8} />
        </Indicator>
      ),
    },
    {
      href: user ? "/profile" : "/login",
      label: t("Профиль"),
      active: ["/profile", "/login", "/register"].some((p) => pathname.startsWith(p)),
      icon: () =>
        user ? (
          <Avatar size={26} radius="xl" color="brand" variant="filled" className="tabbar__avatar" src={mediaUrl(user.avatar_url)}>
            {initials}
          </Avatar>
        ) : (
          <span className="tabbar__avatar tabbar__avatar--empty">
            <IconUser size={16} stroke={2.2} />
          </span>
        ),
    },
  ];

  return (
    <nav className="tabbar" aria-label={t("Навигация")}>
      {tabs.map((t) => (
        <Link
          key={t.label}
          href={t.href}
          aria-label={t.label}
          aria-current={t.active ? "page" : undefined}
          className="tabbar__item"
          data-active={t.active}
        >
          {t.icon(t.active)}
        </Link>
      ))}
    </nav>
  );
}
