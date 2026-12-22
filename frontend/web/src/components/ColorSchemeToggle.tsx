"use client";

import { ActionIcon, Box, Tooltip, useComputedColorScheme, useMantineColorScheme } from "@mantine/core";
import { IconMoon, IconSun } from "@tabler/icons-react";
import { t } from "@/lib/i18n";

/**
 * Переключатель светлой/тёмной темы. По умолчанию тема берётся из системы,
 * после нажатия выбор запоминается (Mantine хранит его в localStorage).
 * Иконки прячутся через lightHidden/darkHidden — без мигания при гидратации.
 */
export function ColorSchemeToggle() {
  const { setColorScheme } = useMantineColorScheme();
  const computed = useComputedColorScheme("light", { getInitialValueInEffect: true });
  const next = computed === "dark" ? "light" : "dark";

  return (
    <Tooltip label={t("Сменить тему")} openDelay={400}>
      <ActionIcon
        variant="filled"
        color="var(--hb-gray)"
        c="ink.8"
        size={42}
        radius="xl"
        aria-label={t("Сменить тему")}
        onClick={() => setColorScheme(next)}
      >
        <Box component="span" darkHidden lh={0}>
          <IconMoon size={20} />
        </Box>
        <Box component="span" lightHidden lh={0}>
          <IconSun size={20} />
        </Box>
      </ActionIcon>
    </Tooltip>
  );
}
