"use client";

import { Button, Menu } from "@mantine/core";
import { IconCheck, IconLanguage } from "@tabler/icons-react";

import { LANGS, t, useLang } from "@/lib/i18n";

/** Переключатель языка: русский, таджикский, английский. Выбор сохраняется в браузере. */
export function LanguageSwitch({ compact = false }: { compact?: boolean }) {
  const { lang, setLang } = useLang();
  const currentLang = LANGS.find((l) => l.code === lang)!;
  return (
    <Menu position="bottom-end" radius="lg" shadow="lg" width={180}>
      <Menu.Target>
        <Button
          variant={compact ? "subtle" : "light"}
          color="ink"
          c="ink.8"
          size={compact ? "xs" : "md"}
          radius="xl"
          px={compact ? 6 : 12}
          leftSection={<IconLanguage size={compact ? 14 : 18} />}
          aria-label={`${t("Язык")}: ${currentLang.label}`}
        >
          {compact ? currentLang.label : currentLang.short}
        </Button>
      </Menu.Target>
      <Menu.Dropdown>
        {LANGS.map((l) => (
          <Menu.Item
            key={l.code}
            onClick={() => setLang(l.code)}
            rightSection={l.code === lang ? <IconCheck size={16} /> : null}
            lang={l.code}
          >
            {l.label}
          </Menu.Item>
        ))}
      </Menu.Dropdown>
    </Menu>
  );
}
