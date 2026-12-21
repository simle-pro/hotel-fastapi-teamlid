"use client";

import { Box } from "@mantine/core";
import { IconBuildingSkyscraper } from "@tabler/icons-react";
import { useState, type ReactNode } from "react";

import { mediaUrl } from "@/lib/api";
import { coverGradient } from "@/lib/format";

/** Обложка отеля: фото, если менеджер его добавил, иначе градиент + силуэт здания. */
export function HotelCover({
  seed,
  photo,
  height = 180,
  radius = 24,
  children,
}: {
  seed: number;
  /** Ссылка на фото (первая из hotel.photos). Не загрузилось — остаётся градиент. */
  photo?: string | null;
  height?: number | string;
  radius?: number;
  children?: ReactNode;
}) {
  const [failed, setFailed] = useState<string | null>(null);
  const showPhoto = !!photo && failed !== photo;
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
      {showPhoto ? (
        // eslint-disable-next-line @next/next/no-img-element -- внешние ссылки менеджеров, без next/image
        <img
          src={mediaUrl(photo)}
          alt=""
          loading="lazy"
          referrerPolicy="no-referrer"
          onError={() => setFailed(photo)}
          style={{ position: "absolute", inset: 0, width: "100%", height: "100%", objectFit: "cover" }}
        />
      ) : (
        <IconBuildingSkyscraper
          size={typeof height === "number" ? height * 0.9 : 200}
          stroke={1}
          color="rgba(255,255,255,0.35)"
          style={{ position: "absolute", right: -12, bottom: -18 }}
        />
      )}
      {children}
    </Box>
  );
}
