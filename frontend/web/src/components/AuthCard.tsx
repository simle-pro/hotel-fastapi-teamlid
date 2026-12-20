import { Center, Paper, Stack, Text, Title } from "@mantine/core";
import type { ReactNode } from "react";

import { Logo } from "./Header";

export function AuthCard({ title, subtitle, children }: { title: string; subtitle?: string; children: ReactNode }) {
  return (
    <Center py={{ base: 16, sm: 48 }}>
      <Paper w="100%" maw={440} p={{ base: 24, sm: 36 }} radius={32} shadow="lg" withBorder style={{ borderColor: "var(--hb-border)" }}>
        <Stack gap={20}>
          <Logo />
          <Stack gap={4}>
            <Title order={2}>{title}</Title>
            {subtitle && <Text c="dimmed">{subtitle}</Text>}
          </Stack>
          {children}
        </Stack>
      </Paper>
    </Center>
  );
}
