"use client";

import {
  Autocomplete,
  Box,
  Button,
  Grid,
  Group,
  Select,
  SimpleGrid,
  Stack,
  Text,
  Title,
} from "@mantine/core";
import { DatePickerInput } from "@mantine/dates";
import { useMediaQuery } from "@mantine/hooks";
import { IconCalendar, IconMapPin, IconSearch } from "@tabler/icons-react";
import { useInfiniteQuery, useQueries, useQuery } from "@tanstack/react-query";
import dayjs from "dayjs";
import { usePathname, useRouter, useSearchParams } from "next/navigation";
import { useMemo, useState } from "react";

import { HotelCard, type HotelGroup } from "@/components/HotelCard";
import { PublicPromos } from "@/components/PublicPromos";
import { CardsSkeleton, EmptyState, ErrorState } from "@/components/States";
import { AMENITIES, SORTS } from "@/lib/amenities";
import { HotelApi, type Room, type SortOrder } from "@/lib/api";
import { isoDate, nightsBetween, nightsLabel, plural } from "@/lib/format";
import { t } from "@/lib/i18n";

const PAGE_SIZE = 60;
const PRICE_FILTERS = [50, 100, 150, 300];

function groupByHotel(rooms: Room[]): HotelGroup[] {
  const map = new Map<number, HotelGroup>();
  for (const room of rooms) {
    const group = map.get(room.hotel_id) ?? {
      hotel_id: room.hotel_id,
      hotel_name: room.hotel_name,
      city: room.city,
      rooms: [],
    };
    group.rooms.push(room);
    map.set(room.hotel_id, group);
  }
  return [...map.values()];
}

export function HomeView() {
  const router = useRouter();
  const pathname = usePathname();
  const params = useSearchParams();

  const city = params.get("city") ?? "";
  const checkIn = params.get("check_in") ?? undefined;
  const checkOut = params.get("check_out") ?? undefined;
  const maxPrice = params.get("max_price") ? Number(params.get("max_price")) : undefined;
  const amenities = (params.get("amenities") ?? "").split(",").filter(Boolean);
  const sort = (params.get("sort") ?? "default") as SortOrder;
  const toggleAmenity = (code: string) => {
    const next = amenities.includes(code) ? amenities.filter((a) => a !== code) : [...amenities, code];
    setParams({ amenities: next.join(",") || null });
  };

  const wide = useMediaQuery("(min-width: 62em)");
  const [cityInput, setCityInput] = useState(city);
  const [dates, setDates] = useState<[string | null, string | null]>([
    checkIn ?? null,
    checkOut ?? null,
  ]);

  const setParams = (patch: Record<string, string | number | undefined | null>) => {
    const next = new URLSearchParams(params.toString());
    for (const [k, v] of Object.entries(patch)) {
      if (v === undefined || v === null || v === "") next.delete(k);
      else next.set(k, String(v));
    }
    router.replace(`${pathname}?${next.toString()}`, { scroll: false });
  };

  // Список городов для чипов и подсказок — из общего каталога.
  const catalog = useQuery({
    queryKey: ["catalog-cities"],
    queryFn: () => HotelApi.search({ page_size: 100 }),
    staleTime: 5 * 60_000,
  });
  const cities = useMemo(
    () => [...new Set((catalog.data ?? []).map((r) => r.city))].sort(),
    [catalog.data],
  );

  const filters = {
    city: city || undefined,
    check_in: checkIn,
    check_out: checkOut,
    max_price: maxPrice,
    amenities: amenities.join(",") || undefined,
    sort: sort === "default" ? undefined : sort,
  };
  const search = useInfiniteQuery({
    queryKey: ["search", filters],
    queryFn: ({ pageParam }) => HotelApi.search({ ...filters, page: pageParam, page_size: PAGE_SIZE }),
    initialPageParam: 1,
    getNextPageParam: (last, all) => (last.length === PAGE_SIZE ? all.length + 1 : undefined),
  });

  const groups = useMemo(() => groupByHotel(search.data?.pages.flat() ?? []), [search.data]);

  const hotelQueries = useQueries({
    queries: groups.map((g) => ({
      queryKey: ["hotel", g.hotel_id],
      queryFn: () => HotelApi.hotel(g.hotel_id),
      staleTime: 5 * 60_000,
    })),
  });

  const nights = nightsBetween(checkIn, checkOut);
  const hotelQuery = checkIn && checkOut ? `?check_in=${checkIn}&check_out=${checkOut}` : "";

  const submit = () => {
    const [from, to] = dates;
    setParams({
      city: cityInput.trim() || null,
      check_in: from && to ? isoDate(from) : null,
      check_out: from && to ? isoDate(to) : null,
    });
  };

  return (
    <Stack gap={32}>
      {/* Hero с поиском */}
      <Box
        p={{ base: 20, sm: 40 }}
        style={{
          background: "linear-gradient(120deg, #FFDD2D 0%, #FFE761 60%, #FFF1A0 100%)",
          borderRadius: 32,
          position: "relative",
          overflow: "hidden",
        }}
      >
        <Stack gap={8} maw={640} pos="relative" style={{ zIndex: 1 }}>
          <Title order={1} fz={{ base: 30, sm: 44 }} c="#21201F">
            
            {t("Отели для любой поездки")}
          </Title>
          <Text fz={{ base: 16, sm: 18 }} c="#4D4A46">
            
            {t("Выберите город и даты — покажем, где есть свободные номера")}
          </Text>
        </Stack>

        <Box
          mt={24}
          p={8}
          bg="var(--hb-card)"
          style={{ borderRadius: 24, boxShadow: "0 12px 32px rgba(0,0,0,.08)", position: "relative", zIndex: 1 }}
        >
          <Grid gap={8} align="center">
            <Grid.Col span={{ base: 12, md: 4.5 }}>
              <Autocomplete
                aria-label={t("Город")}
                placeholder={t("Город")}
                data={cities}
                value={cityInput}
                onChange={setCityInput}
                leftSection={<IconMapPin size={18} />}
                variant="filled"
                size="lg"
                radius="lg"
                onKeyDown={(e) => e.key === "Enter" && submit()}
              />
            </Grid.Col>
            <Grid.Col span={{ base: 12, md: 5 }}>
              <DatePickerInput
                type="range"
                aria-label={t("Даты заезда и выезда")}
                placeholder={t("Заезд — выезд")}
                value={dates}
                onChange={setDates}
                minDate={dayjs().format("YYYY-MM-DD")}
                leftSection={<IconCalendar size={18} />}
                valueFormat="D MMM"
                variant="filled"
                size="lg"
                radius="lg"
                clearable
                numberOfColumns={wide ? 2 : 1}
                allowSingleDateInRange={false}
              />
            </Grid.Col>
            <Grid.Col span={{ base: 12, md: 2.5 }}>
              <Button fullWidth size="lg" radius="lg" color="var(--hb-strong)" c="var(--hb-on-strong)" onClick={submit}
                leftSection={<IconSearch size={18} />}>
                
                {t("Найти")}
              </Button>
            </Grid.Col>
          </Grid>
        </Box>
      </Box>

      <PublicPromos />

      {/* Чипы: города и цена — как категории в Яндекс Еде */}
      <Stack gap={12}>
        <div className="scroll-x">
          <button className="chip" data-active={!city} onClick={() => { setCityInput(""); setParams({ city: null }); }}>
            
            {t("Все города")}
          </button>
          {cities.map((c) => (
            <button key={c} className="chip" data-active={city.toLowerCase() === c.toLowerCase()}
              onClick={() => { setCityInput(c); setParams({ city: c }); }}>
              {c}
            </button>
          ))}
        </div>
        <div className="scroll-x">
          {PRICE_FILTERS.map((p) => (
            <button key={p} className="chip" data-active={maxPrice === p}
              onClick={() => setParams({ max_price: maxPrice === p ? null : p })}>
              
              {t("до")} {p}  {t("$ за ночь")}
            </button>
          ))}
        </div>
        <div className="scroll-x">
          {AMENITIES.map(({ code, label, icon: Icon }) => (
            <button key={code} className="chip" data-active={amenities.includes(code)} onClick={() => toggleAmenity(code)}>
              <Icon size={16} style={{ marginRight: 6, verticalAlign: -3 }} />
              {t(label)}
            </button>
          ))}
        </div>
      </Stack>

      {/* Результаты */}
      <Stack gap={20}>
        <Group justify="space-between" align="baseline">
          <Title order={2}>
            {city ? t("Отели: {0}", city) : t("Все отели")}
            {!search.isPending && (
              <Text span c="dimmed" fz={22} fw={600}> · {groups.length}</Text>
            )}
          </Title>
          <Group gap={12}>
            {nights > 0 && (
              <Text c="dimmed" fw={500}>
                {dayjs(checkIn).format("D MMM")} — {dayjs(checkOut).format("D MMM")}, {nightsLabel(nights)}
              </Text>
            )}
            <Select
              aria-label={t("Сортировка")}
              data={SORTS.map((s) => ({ value: s.value, label: t(s.label) }))}
              value={sort}
              onChange={(v) => setParams({ sort: !v || v === "default" ? null : v })}
              allowDeselect={false}
              radius="xl"
              w={200}
            />
          </Group>
        </Group>

        {search.isError ? (
          <ErrorState error={search.error} onRetry={() => search.refetch()} />
        ) : !search.isPending && groups.length === 0 ? (
          <EmptyState
            title={t("Ничего не нашлось")}
            text={t("На эти даты свободных номеров нет. Попробуйте другие даты, город, цену или удобства.")}
          />
        ) : (
          <SimpleGrid cols={{ base: 1, xs: 2, md: 3, lg: 4 }} spacing={24} verticalSpacing={32}>
            {search.isPending ? (
              <CardsSkeleton count={8} />
            ) : (
              groups.map((g, i) => (
                <HotelCard key={g.hotel_id} group={g} hotel={hotelQueries[i]?.data} query={hotelQuery} />
              ))
            )}
          </SimpleGrid>
        )}

        {search.hasNextPage && (
          <Group justify="center">
            <Button variant="light" color="ink" c="ink.8" size="md"
              loading={search.isFetchingNextPage} onClick={() => search.fetchNextPage()}>
              
              {t("Показать ещё")}
            </Button>
          </Group>
        )}
        {groups.length > 0 && (
          <Text c="dimmed" ta="center" fz={14}>
            {groups.length} {plural(groups.length, t("отель"), t("отеля"), t("отелей"))}  {t("со свободными номерами")}
          </Text>
        )}
      </Stack>
    </Stack>
  );
}
