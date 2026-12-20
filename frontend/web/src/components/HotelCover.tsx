import { Box } from "@mantine/core";
import { IconBuildingSkyscraper } from "@tabler/icons-react";
import type { ReactNode } from "react";

import { coverGradient } from "@/lib/format";

/** Обложка отеля: в API нет фотографий, поэтому градиент + силуэт здания. */
export function HotelCover({
  seed,
  height = 180,
  radius = 24,
  children,
}: {
  seed: number;
  height?: number | string;
  radius?: number;
  children?: ReactNode;
}) {
  return (
    <Box
      className="cover"
      pos="relative"
      h={height}
      style={{
        background: coverGradient(seed),
        borderRadius: radius,
        overflow: "hidden",
        transition: "filter .15s ease",
      }}
    >
      <IconBuildingSkyscraper
        size={typeof height === "number" ? height * 0.9 : 200}
        stroke={1}
        color="rgba(255,255,255,0.35)"
        style={{ position: "absolute", right: -12, bottom: -18 }}
      />
      {children}
    </Box>
  );
}
