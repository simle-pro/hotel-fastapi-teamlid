import {
  IconAirBalloon,
  IconBarbell,
  IconCar,
  IconCoffee,
  IconPaw,
  IconPlaneArrival,
  IconPool,
  IconSnowflake,
  IconToolsKitchen2,
  IconWifi,
  IconYoga,
  type Icon,
} from "@tabler/icons-react";

/** Удобства отелей: коды как в Hotel Service, подписи и иконки — для сайта. */
export const AMENITIES: { code: string; label: string; icon: Icon }[] = [
  { code: "wifi", label: "Wi-Fi", icon: IconWifi },
  { code: "parking", label: "Парковка", icon: IconCar },
  { code: "breakfast", label: "Завтрак", icon: IconCoffee },
  { code: "pool", label: "Бассейн", icon: IconPool },
  { code: "gym", label: "Спортзал", icon: IconBarbell },
  { code: "spa", label: "СПА", icon: IconYoga },
  { code: "restaurant", label: "Ресторан", icon: IconToolsKitchen2 },
  { code: "ac", label: "Кондиционер", icon: IconSnowflake },
  { code: "airport", label: "Трансфер", icon: IconPlaneArrival },
  { code: "pets", label: "Можно с питомцами", icon: IconPaw },
];

export const amenity = (code: string) =>
  AMENITIES.find((a) => a.code === code) ?? { code, label: code, icon: IconAirBalloon };

export const SORTS = [
  { value: "default", label: "По умолчанию" },
  { value: "price_asc", label: "Сначала дешевле" },
  { value: "price_desc", label: "Сначала дороже" },
  { value: "rating_desc", label: "По рейтингу" },
] as const;
