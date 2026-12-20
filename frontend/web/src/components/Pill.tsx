import { Group, Text } from "@mantine/core";
import type { ReactNode } from "react";

/** Белая «таблетка» поверх обложки — как бейджи времени доставки в Яндекс Еде (в обеих темах). */
export function Pill({ children, icon }: { children: ReactNode; icon?: ReactNode }) {
  return (
    <Group
      gap={4}
      wrap="nowrap"
      px={10}
      py={5}
      style={{
        background: "#fff",
        color: "#21201F",
        borderRadius: 999,
        boxShadow: "0 2px 8px rgba(0,0,0,.08)",
        display: "inline-flex",
      }}
    >
      {icon}
      <Text fz={13} fw={700} lh={1} c="#21201F">
        {children}
      </Text>
    </Group>
  );
}
