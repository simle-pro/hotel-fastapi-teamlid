import { Group, Stack, Text } from "@mantine/core";
import { IconStarFilled } from "@tabler/icons-react";
import Link from "next/link";

import type { Hotel, Room } from "@/lib/api";
import { money, plural, roomTypeLabel } from "@/lib/format";

import { FavoriteButton } from "./FavoriteButton";
import { HotelCover } from "./HotelCover";
import { Pill } from "./Pill";
import { t } from "@/lib/i18n";

export interface HotelGroup {
  hotel_id: number;
  hotel_name: string;
  city: string;
  rooms: Room[];
}

export function HotelCard({
  group,
  hotel,
  query,
}: {
  group: HotelGroup;
  hotel?: Hotel;
  query: string;
}) {
  const cheapest = group.rooms.reduce((a, b) => (a.price_per_night <= b.price_per_night ? a : b));
  const free = group.rooms.reduce((sum, r) => sum + r.available_rooms, 0);
  const types = [...new Set(group.rooms.map((r) => roomTypeLabel(r.room_type)))];

  return (
    <Link href={`/hotels/${group.hotel_id}${query}`} className="card-hover" style={{ display: "block" }}>
      <HotelCover seed={group.hotel_id} photo={hotel?.photos?.[0]}>
        <div style={{ position: "absolute", top: 10, right: 10 }}>
          <FavoriteButton hotelId={group.hotel_id} size={36} />
        </div>
        <Group pos="absolute" top={12} left={12} gap={6}>
          <Pill>
            {free} {plural(free, t("номер"), t("номера"), t("номеров"))}  {t("свободно")}
          </Pill>
        </Group>
        {hotel && Number(hotel.rating) > 0 && (
          <Group pos="absolute" bottom={12} left={12}>
            <Pill icon={<IconStarFilled size={13} color="#FFB800" />}>
              {Number(hotel.rating).toFixed(1)}
            </Pill>
          </Group>
        )}
      </HotelCover>
      <Stack gap={2} mt={10} px={4}>
        <Text fw={700} fz={18} lineClamp={1}>
          {group.hotel_name}
        </Text>
        <Text c="dimmed" fz={14} lineClamp={1}>
          {group.city}
          {hotel?.address ? ` · ${hotel.address}` : ""} · {types.join(", ")}
        </Text>
        <Text fz={15} mt={2}>
          
          {t("от")} <b>{money(cheapest.price_per_night, cheapest.currency)}</b>
          <Text span c="dimmed" fz={14}>
            {" "}
            
            {t("за ночь")}
          </Text>
        </Text>
      </Stack>
    </Link>
  );
}
