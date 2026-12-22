import { Button, Center, Skeleton, Stack, Text, ThemeIcon, Title } from "@mantine/core";
import { IconMoodEmpty, IconPlugConnectedX } from "@tabler/icons-react";
import type { ReactNode } from "react";

import { errorMessage } from "@/lib/api";
import { t } from "@/lib/i18n";

export function EmptyState({
  title,
  text,
  action,
  icon,
}: {
  title: string;
  text?: string;
  action?: ReactNode;
  icon?: ReactNode;
}) {
  return (
    <Center py={64}>
      <Stack align="center" gap="sm" maw={420} ta="center">
        <ThemeIcon size={72} radius={36} color="ink.0" c="ink.6">
          {icon ?? <IconMoodEmpty size={36} />}
        </ThemeIcon>
        <Title order={3}>{title}</Title>
        {text && <Text c="dimmed">{text}</Text>}
        {action}
      </Stack>
    </Center>
  );
}

export function ErrorState({ error, onRetry }: { error: unknown; onRetry?: () => void }) {
  return (
    <EmptyState
      icon={<IconPlugConnectedX size={36} />}
      title={t("Не удалось загрузить")}
      text={errorMessage(error)}
      action={
        onRetry && (
          <Button variant="light" color="ink" c="ink.8" onClick={onRetry}>
            
            {t("Повторить")}
          </Button>
        )
      }
    />
  );
}

export function CardsSkeleton({ count = 6 }: { count?: number }) {
  return (
    <>
      {Array.from({ length: count }, (_, i) => (
        <Stack key={i} gap={8}>
          <Skeleton h={180} radius={24} />
          <Skeleton h={20} w="70%" radius="md" />
          <Skeleton h={14} w="50%" radius="md" />
        </Stack>
      ))}
    </>
  );
}
