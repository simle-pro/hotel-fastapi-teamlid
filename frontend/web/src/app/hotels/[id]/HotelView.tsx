"use client";

import {
  Alert,
  Anchor,
  Box,
  Button,
  Divider,
  Grid,
  Group,
  Modal,
  Paper,
  Skeleton,
  Stack,
  Text,
  ThemeIcon,
  Title,
  UnstyledButton,
} from "@mantine/core";
import { DatePickerInput } from "@mantine/dates";
import { notifications } from "@mantine/notifications";
import {
  IconArrowLeft,
  IconBed,
  IconCalendar,
  IconCheck,
  IconCircleCheckFilled,
  IconMapPin,
  IconStarFilled,
} from "@tabler/icons-react";
import { useMutation, useQueries, useQuery, useQueryClient } from "@tanstack/react-query";
import dayjs from "dayjs";
import Link from "next/link";
import { useParams, usePathname, useRouter, useSearchParams } from "next/navigation";
import { useMemo, useRef, useState } from "react";

import { CancelButton, useCancelBooking } from "@/components/CancelBooking";
import { FavoriteButton } from "@/components/FavoriteButton";
import { HotelCover } from "@/components/HotelCover";
import { HotelReviews } from "@/components/HotelReviews";
import { Pill } from "@/components/Pill";
import { ErrorState } from "@/components/States";
import { ApiError, BookingApi, errorMessage, HotelApi, type Booking, type Room } from "@/lib/api";
import { amenity } from "@/lib/amenities";
import { useAuth } from "@/lib/auth";
import { humanDate, isoDate, money, nightsBetween, nightsLabel, plural, roomTypeLabel } from "@/lib/format";

export function HotelView() {
  const { id } = useParams<{ id: string }>();
  const hotelId = Number(id);
  const router = useRouter();
  const pathname = usePathname();
  const params = useSearchParams();
  const queryClient = useQueryClient();
  const { isAuthenticated } = useAuth();

  const [dates, setDates] = useState<[string | null, string | null]>([
    params.get("check_in"),
    params.get("check_out"),
  ]);
  const [checkIn, checkOut] = dates;
  const hasDates = !!checkIn && !!checkOut;
  const nights = nightsBetween(checkIn, checkOut);

  const [selectedId, setSelectedId] = useState<number | null>(null);
  const [confirmed, setConfirmed] = useState<Booking | null>(null);
  // Один Idempotency-Key на попытку: повторное нажатие не создаст вторую бронь.
  const idempotencyKey = useRef<string>(crypto.randomUUID());
  const cancelBooking = useCancelBooking(() => setConfirmed(null));

  const hotel = useQuery({ queryKey: ["hotel", hotelId], queryFn: () => HotelApi.hotel(hotelId) });
  const rooms = useQuery({ queryKey: ["hotel-rooms", hotelId], queryFn: () => HotelApi.rooms(hotelId) });

  // Остаток на выбранные даты — отдельным запросом по каждому номеру.
  const onDates = useQueries({
    queries: (rooms.data ?? []).map((r) => ({
      queryKey: ["room", r.id, checkIn, checkOut],
      queryFn: () => HotelApi.room(r.id, isoDate(checkIn)!, isoDate(checkOut)!),
      enabled: hasDates,
    })),
  });

  const roomList: Room[] = useMemo(
    () => (rooms.data ?? []).map((r, i) => (hasDates && onDates[i]?.data) || r),
    [rooms.data, onDates, hasDates],
  );
  const selected = roomList.find((r) => r.id === selectedId) ?? null;
  const total = selected ? selected.price_per_night * nights : 0;

  const book = useMutation({
    mutationFn: () =>
      BookingApi.create(
        { room_id: selected!.id, check_in: isoDate(checkIn)!, check_out: isoDate(checkOut)! },
        idempotencyKey.current,
      ),
    onSuccess: (booking) => {
      idempotencyKey.current = crypto.randomUUID();
      setConfirmed(booking);
      setSelectedId(null);
      queryClient.invalidateQueries({ queryKey: ["bookings"] });
      queryClient.invalidateQueries({ queryKey: ["room"] });
      queryClient.invalidateQueries({ queryKey: ["search"] });
    },
    onError: (error) => {
      // Ошибка однозначная (нет мест и т.п.) — следующая попытка уже с новым ключом.
      if (error instanceof ApiError && error.status < 500) idempotencyKey.current = crypto.randomUUID();
      if (error instanceof ApiError && error.code === "ROOM_NOT_AVAILABLE") {
        queryClient.invalidateQueries({ queryKey: ["room"] });
      }
      notifications.show({ color: "red", title: "Не удалось забронировать", message: errorMessage(error) });
    },
  });

  const onBook = () => {
    if (!isAuthenticated) {
      const back = `${pathname}?check_in=${isoDate(checkIn) ?? ""}&check_out=${isoDate(checkOut) ?? ""}`;
      router.push(`/login?next=${encodeURIComponent(back)}`);
      return;
    }
    book.mutate();
  };

  if (hotel.isError) return <ErrorState error={hotel.error} onRetry={() => hotel.refetch()} />;

  return (
    <Stack gap={24}>
      <Anchor component={Link} href="/" c="ink.7" fw={600}>
        <Group gap={4}>
          <IconArrowLeft size={18} /> Все отели
        </Group>
      </Anchor>

      {/* Обложка */}
      <HotelCover seed={hotelId} photo={hotel.data?.photos?.[0]} height={260} radius={32}>
        {hotel.data?.photos?.[0] && (
          <Box pos="absolute" inset={0} style={{ background: "linear-gradient(180deg, transparent 40%, rgba(0,0,0,.55))" }} />
        )}
        <Box pos="absolute" top={20} right={20}>
          <FavoriteButton hotelId={hotelId} size={44} />
        </Box>
        <Stack pos="absolute" left={24} right={24} bottom={24} gap={10}>
          {hotel.data ? (
            <>
              <Title order={1} fz={{ base: 28, sm: 44 }} c={hotel.data.photos?.[0] ? "white" : "#21201F"}>
                {hotel.data.name}
              </Title>
              <Group gap={8}>
                <Pill icon={<IconStarFilled size={13} color="#FFB800" />}>
                  {hotel.data.reviews_count > 0
                    ? `${Number(hotel.data.rating).toFixed(1)} · ${hotel.data.reviews_count}`
                    : "Нет отзывов"}
                </Pill>
                <Pill icon={<IconMapPin size={13} />}>
                  {hotel.data.city}, {hotel.data.address}
                </Pill>
              </Group>
            </>
          ) : (
            <Skeleton h={44} w={320} radius="md" />
          )}
        </Stack>
      </HotelCover>

      <Grid gap={32}>
        {/* Номера — «меню» */}
        <Grid.Col span={{ base: 12, md: 8 }}>
          <Stack gap={16}>
            {hotel.data?.description && <Text c="ink.7" fz={17}>{hotel.data.description}</Text>}
            {(hotel.data?.photos?.length ?? 0) > 1 && (
              <div className="scroll-x" style={{ gap: 12 }}>
                {hotel.data!.photos!.slice(1).map((url) => (
                  <HotelCover key={url} seed={hotelId} photo={url} height={120} radius={20}>
                    <div style={{ width: 180 }} />
                  </HotelCover>
                ))}
              </div>
            )}
            {(hotel.data?.amenities?.length ?? 0) > 0 && (
              <Group gap={8}>
                {hotel.data!.amenities!.map((code) => {
                  const { label, icon: Icon } = amenity(code);
                  return (
                    <Group key={code} gap={6} px={12} py={6} bg="var(--hb-gray)" style={{ borderRadius: 999 }}>
                      <Icon size={16} />
                      <Text fz={14} fw={600}>{label}</Text>
                    </Group>
                  );
                })}
              </Group>
            )}
            <Title order={2}>Номера</Title>
            {!hasDates && (
              <Alert color="brand" radius="lg" icon={<IconCalendar />} c="ink.9">
                Выберите даты, чтобы увидеть свободные номера на весь период
              </Alert>
            )}
            {rooms.isPending
              ? [1, 2, 3].map((i) => <Skeleton key={i} h={96} radius={24} />)
              : roomList.map((room) => {
                  const soldOut = room.available_rooms < 1;
                  const isSelected = room.id === selectedId;
                  return (
                    <UnstyledButton
                      key={room.id}
                      disabled={soldOut}
                      onClick={() => setSelectedId(isSelected ? null : room.id)}
                      style={{
                        borderRadius: 24,
                        padding: 20,
                        background: isSelected ? "var(--hb-selected)" : "var(--hb-gray)",
                        outline: isSelected ? "2px solid #FFDD2D" : "none",
                        opacity: soldOut ? 0.55 : 1,
                        cursor: soldOut ? "not-allowed" : "pointer",
                      }}
                    >
                      <Group justify="space-between" wrap="nowrap">
                        <Group wrap="nowrap" gap={16}>
                          <ThemeIcon size={56} radius={18} color="var(--hb-card)" c="ink.8">
                            <IconBed size={28} />
                          </ThemeIcon>
                          <Stack gap={2}>
                            <Text fw={700} fz={18}>{roomTypeLabel(room.room_type)}</Text>
                            <Text c={soldOut ? "red" : "dimmed"} fz={14}>
                              {soldOut
                                ? "Нет свободных на эти даты"
                                : `${hasDates ? "На ваши даты свободно" : "Свободно сегодня"}: ${room.available_rooms} ${plural(room.available_rooms, "номер", "номера", "номеров")}`}
                            </Text>
                          </Stack>
                        </Group>
                        <Group gap={12} wrap="nowrap">
                          <Text fw={800} fz={20} style={{ whiteSpace: "nowrap" }}>
                            {money(room.price_per_night, room.currency)}
                            <Text span c="dimmed" fz={14} fw={500}> / ночь</Text>
                          </Text>
                          <ThemeIcon size={40} radius={20} color={isSelected ? "brand" : "var(--hb-card)"} c={isSelected ? "#21201F" : "ink.9"} visibleFrom="xs">
                            <IconCheck size={20} style={{ opacity: isSelected ? 1 : 0.25 }} />
                          </ThemeIcon>
                        </Group>
                      </Group>
                    </UnstyledButton>
                  );
                })}
            <Box mt={16}>
              <HotelReviews hotel={hotel.data} />
            </Box>
          </Stack>
        </Grid.Col>

        {/* Ваша бронь — «корзина» */}
        <Grid.Col span={{ base: 12, md: 4 }}>
          <Paper className="sticky-panel" p={24} radius={28} shadow="md" withBorder style={{ borderColor: "var(--hb-border)" }}>
            <Stack gap={16}>
              <Title order={3}>Ваша бронь</Title>
              <DatePickerInput
                type="range"
                label="Даты проживания"
                placeholder="Заезд — выезд"
                value={dates}
                onChange={setDates}
                minDate={dayjs().format("YYYY-MM-DD")}
                valueFormat="D MMM YYYY"
                leftSection={<IconCalendar size={18} />}
                allowSingleDateInRange={false}
                clearable
              />
              {selected ? (
                <Stack gap={6}>
                  <Group justify="space-between">
                    <Text c="dimmed">Номер</Text>
                    <Text fw={600}>{roomTypeLabel(selected.room_type)}</Text>
                  </Group>
                  {hasDates && (
                    <>
                      <Group justify="space-between">
                        <Text c="dimmed">{humanDate(isoDate(checkIn)!)} — {humanDate(isoDate(checkOut)!)}</Text>
                        <Text fw={600}>{nightsLabel(nights)}</Text>
                      </Group>
                      <Group justify="space-between">
                        <Text c="dimmed">{money(selected.price_per_night, selected.currency)} × {nights}</Text>
                        <Text fw={600}>{money(total, selected.currency)}</Text>
                      </Group>
                    </>
                  )}
                </Stack>
              ) : (
                <Text c="dimmed" fz={15}>Выберите номер в списке слева</Text>
              )}
              <Divider color="var(--hb-border)" />
              <Button
                size="lg"
                radius="lg"
                fullWidth
                disabled={!selected || !hasDates || selected.available_rooms < 1}
                loading={book.isPending}
                onClick={onBook}
              >
                {selected && hasDates ? (
                  <Group justify="space-between" w="100%" wrap="nowrap" gap={8}>
                    <span>Забронировать</span>
                    <span>{money(total, selected.currency)}</span>
                  </Group>
                ) : (
                  "Забронировать"
                )}
              </Button>
              <Text c="dimmed" fz={13} ta="center">
                Подтверждение придёт на email. Отменить можно до дня заезда.
              </Text>
            </Stack>
          </Paper>
        </Grid.Col>
      </Grid>

      <Modal opened={!!confirmed} onClose={() => setConfirmed(null)} withCloseButton={false} size="sm">
        {confirmed && (
          <Stack align="center" ta="center" gap={12} py={8}>
            <IconCircleCheckFilled size={72} color="#3FB984" />
            <Title order={2}>Бронь подтверждена</Title>
            <Text c="dimmed">
              №{confirmed.id} · {confirmed.hotel_name} · {nightsLabel(confirmed.nights)}
            </Text>
            <Box bg="var(--hb-gray)" w="100%" p={16} style={{ borderRadius: 20 }}>
              <Text fz={28} fw={800}>{money(confirmed.total_price, confirmed.currency)}</Text>
              <Text c="dimmed" fz={14}>
                {humanDate(confirmed.check_in)} — {humanDate(confirmed.check_out)}
              </Text>
            </Box>
            <Button fullWidth size="lg" component={Link} href="/bookings">Мои брони</Button>
            <Button fullWidth variant="subtle" color="ink" c="ink.8" onClick={() => setConfirmed(null)}>
              Остаться здесь
            </Button>
            <CancelButton booking={confirmed} onClick={() => cancelBooking.ask(confirmed)} />
          </Stack>
        )}
      </Modal>
      {cancelBooking.modal}
    </Stack>
  );
}
