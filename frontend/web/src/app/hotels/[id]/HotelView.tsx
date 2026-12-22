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
  TextInput,
  ThemeIcon,
  Title,
  UnstyledButton,
} from "@mantine/core";
import { DatePickerInput } from "@mantine/dates";
import { notifications } from "@mantine/notifications";
import {
  IconArrowLeft,
  IconBellRinging,
  IconBed,
  IconCalendar,
  IconCheck,
  IconCircleCheckFilled,
  IconMapPin,
  IconMessageCircle,
  IconStarFilled,
  IconTicket,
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
import {
  ApiError,
  BookingApi,
  ChatApi,
  errorMessage,
  HotelApi,
  LoyaltyApi,
  PromoApi,
  WaitlistApi,
  type Booking,
  type Room,
} from "@/lib/api";
import { amenity } from "@/lib/amenities";
import { useAuth } from "@/lib/auth";
import { humanDate, isoDate, money, nightsBetween, nightsLabel, plural, roomTypeLabel } from "@/lib/format";
import { t } from "@/lib/i18n";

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
  const subtotal = selected ? selected.price_per_night * nights : 0;

  // Скидки: промокод + уровень бонусов (сервер считает так же и ограничивает 50%).
  const [promoInput, setPromoInput] = useState("");
  const [promo, setPromo] = useState<{ code: string; percent: number } | null>(null);
  const loyalty = useQuery({ queryKey: ["loyalty"], queryFn: LoyaltyApi.me, enabled: isAuthenticated });
  const loyaltyPercent = loyalty.data?.level.discount_percent ?? 0;
  const discountPercent = Math.min(50, (promo?.percent ?? 0) + loyaltyPercent);
  const discount = Math.round(subtotal * discountPercent) / 100;
  const total = subtotal - discount;

  const checkPromo = useMutation({
    mutationFn: () => PromoApi.check(promoInput.trim()),
    onSuccess: (p) => {
      setPromo(p);
      notifications.show({ color: "green", message: t("Промокод {0}: скидка {1}%", p.code, p.percent) });
    },
    onError: (e) => {
      setPromo(null);
      notifications.show({ color: "red", title: t("Промокод не подошёл"), message: errorMessage(e) });
    },
  });

  const waitlist = useMutation({
    mutationFn: (room: Room) => WaitlistApi.join(room.id, isoDate(checkIn)!, isoDate(checkOut)!),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ["waitlist"] });
      notifications.show({
        color: "green",
        title: t("Вы в листе ожидания"),
        message: t("Напишем на email, как только номер на эти даты освободится."),
      });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  const startChat = useMutation({
    mutationFn: () => ChatApi.start(hotelId),
    onSuccess: (thread) => router.push(`/chats?thread=${thread.id}`),
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  const needLogin = () => {
    const back = `${pathname}?check_in=${isoDate(checkIn) ?? ""}&check_out=${isoDate(checkOut) ?? ""}`;
    router.push(`/login?next=${encodeURIComponent(back)}`);
  };

  const book = useMutation({
    mutationFn: () =>
      BookingApi.create(
        {
          room_id: selected!.id,
          check_in: isoDate(checkIn)!,
          check_out: isoDate(checkOut)!,
          promo_code: promo?.code ?? null,
        },
        idempotencyKey.current,
      ),
    onSuccess: (booking) => {
      idempotencyKey.current = crypto.randomUUID();
      setConfirmed(booking);
      setSelectedId(null);
      setPromo(null);
      setPromoInput("");
      queryClient.invalidateQueries({ queryKey: ["bookings"] });
      queryClient.invalidateQueries({ queryKey: ["loyalty"] });
      queryClient.invalidateQueries({ queryKey: ["room"] });
      queryClient.invalidateQueries({ queryKey: ["search"] });
    },
    onError: (error) => {
      // Ошибка однозначная (нет мест и т.п.) — следующая попытка уже с новым ключом.
      if (error instanceof ApiError && error.status < 500) idempotencyKey.current = crypto.randomUUID();
      if (error instanceof ApiError && error.code.startsWith("PROMO_CODE_")) setPromo(null);
      if (error instanceof ApiError && error.code === "ROOM_NOT_AVAILABLE") {
        queryClient.invalidateQueries({ queryKey: ["room"] });
      }
      notifications.show({ color: "red", title: t("Не удалось забронировать"), message: errorMessage(error) });
    },
  });

  const onBook = () => {
    if (!isAuthenticated) return needLogin();
    book.mutate();
  };

  if (hotel.isError) return <ErrorState error={hotel.error} onRetry={() => hotel.refetch()} />;

  return (
    <Stack gap={24}>
      <Anchor component={Link} href="/" c="ink.7" fw={600}>
        <Group gap={4}>
          <IconArrowLeft size={18} />  {t("Все отели")}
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
                    : t("Нет отзывов")}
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
            <Group>
              <Button
                variant="light"
                color="ink"
                c="ink.8"
                radius="xl"
                leftSection={<IconMessageCircle size={18} />}
                loading={startChat.isPending}
                onClick={() => (isAuthenticated ? startChat.mutate() : needLogin())}
              >
                
                {t("Написать отелю")}
              </Button>
            </Group>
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
                  const name = t(label);
                  return (
                    <Group key={code} gap={6} px={12} py={6} bg="var(--hb-gray)" style={{ borderRadius: 999 }}>
                      <Icon size={16} />
                      <Text fz={14} fw={600}>{name}</Text>
                    </Group>
                  );
                })}
              </Group>
            )}
            <Title order={2}>{t("Номера")}</Title>
            {!hasDates && (
              <Alert color="brand" radius="lg" icon={<IconCalendar />} c="ink.9">
                
                {t("Выберите даты, чтобы увидеть свободные номера на весь период")}
              </Alert>
            )}
            {rooms.isPending
              ? [1, 2, 3].map((i) => <Skeleton key={i} h={96} radius={24} />)
              : roomList.map((room) => {
                  const soldOut = room.available_rooms < 1;
                  const isSelected = room.id === selectedId;
                  return (
                    <Stack key={room.id} gap={0}>
                      <UnstyledButton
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
                                  ? t("Нет свободных на эти даты")
                                  : `${hasDates ? t("На ваши даты свободно") : t("Свободно сегодня")}: ${room.available_rooms} ${plural(room.available_rooms, t("номер"), t("номера"), t("номеров"))}`}
                              </Text>
                            </Stack>
                          </Group>
                          <Group gap={12} wrap="nowrap">
                            <Text fw={800} fz={20} style={{ whiteSpace: "nowrap" }}>
                              {money(room.price_per_night, room.currency)}
                              <Text span c="dimmed" fz={14} fw={500}>  {t("/ ночь")}</Text>
                            </Text>
                            <ThemeIcon size={40} radius={20} color={isSelected ? "brand" : "var(--hb-card)"} c={isSelected ? "#21201F" : "ink.9"} visibleFrom="xs">
                              <IconCheck size={20} style={{ opacity: isSelected ? 1 : 0.25 }} />
                            </ThemeIcon>
                          </Group>
                        </Group>
                      </UnstyledButton>
                      {soldOut && hasDates && (
                        <Group justify="space-between" px={20} pt={10} gap={8}>
                          <Text fz={14} c="dimmed">{t("Освободится — сразу напишем на email")}</Text>
                          <Button
                            size="xs"
                            radius="xl"
                            leftSection={<IconBellRinging size={14} />}
                            loading={waitlist.isPending && waitlist.variables?.id === room.id}
                            onClick={() => (isAuthenticated ? waitlist.mutate(room) : needLogin())}
                          >
                            
                            {t("Сообщить, когда освободится")}
                          </Button>
                        </Group>
                      )}
                    </Stack>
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
              <Title order={3}>{t("Ваша бронь")}</Title>
              <DatePickerInput
                type="range"
                label={t("Даты проживания")}
                placeholder={t("Заезд — выезд")}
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
                    <Text c="dimmed">{t("Номер")}</Text>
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
                        <Text fw={600}>{money(subtotal, selected.currency)}</Text>
                      </Group>
                      {promo && (
                        <Group justify="space-between">
                          <Text c="dimmed">{t("Промокод")} {promo.code}</Text>
                          <Text fw={600} c="green.8">−{promo.percent}%</Text>
                        </Group>
                      )}
                      {loyaltyPercent > 0 && (
                        <Group justify="space-between">
                          <Text c="dimmed">{t("Уровень «{0}»", t(loyalty.data!.level.name))}</Text>
                          <Text fw={600} c="green.8">−{loyaltyPercent}%</Text>
                        </Group>
                      )}
                      {discount > 0 && (
                        <Group justify="space-between">
                          <Text fw={700}>{t("Скидка")}{discountPercent === 50 ? t(" (максимум 50%)") : ""}</Text>
                          <Text fw={700} c="green.8">−{money(discount, selected.currency)}</Text>
                        </Group>
                      )}
                    </>
                  )}
                </Stack>
              ) : (
                <Text c="dimmed" fz={15}>{t("Выберите номер в списке слева")}</Text>
              )}
              <Group gap={8} align="flex-end" wrap="nowrap">
                <TextInput
                  style={{ flex: 1 }}
                  label={t("Промокод")}
                  placeholder={t("Например, WELCOME10")}
                  leftSection={<IconTicket size={18} />}
                  value={promo ? promo.code : promoInput}
                  readOnly={!!promo}
                  onChange={(e) => setPromoInput(e.currentTarget.value.toUpperCase())}
                  onKeyDown={(e) => e.key === "Enter" && promoInput.trim() && checkPromo.mutate()}
                />
                {promo ? (
                  <Button
                    variant="light"
                    color="ink"
                    c="ink.8"
                    onClick={() => {
                      setPromo(null);
                      setPromoInput("");
                    }}
                  >
                    
                    {t("Убрать")}
                  </Button>
                ) : (
                  <Button
                    variant="light"
                    color="ink"
                    c="ink.8"
                    disabled={!promoInput.trim()}
                    loading={checkPromo.isPending}
                    onClick={() => (isAuthenticated ? checkPromo.mutate() : needLogin())}
                  >
                    
                    {t("Применить")}
                  </Button>
                )}
              </Group>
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
                    <span>{t("Забронировать")}</span>
                    <span>{money(total, selected.currency)}</span>
                  </Group>
                ) : (
                  t("Забронировать")
                )}
              </Button>
              <Text c="dimmed" fz={13} ta="center">
                
                {t("Подтверждение придёт на email. Отменить можно до дня заезда.")}
              </Text>
            </Stack>
          </Paper>
        </Grid.Col>
      </Grid>

      <Modal opened={!!confirmed} onClose={() => setConfirmed(null)} withCloseButton={false} size="sm">
        {confirmed && (
          <Stack align="center" ta="center" gap={12} py={8}>
            <IconCircleCheckFilled size={72} color="#3FB984" />
            <Title order={2}>{t("Бронь подтверждена")}</Title>
            <Text c="dimmed">
              №{confirmed.id} · {confirmed.hotel_name} · {nightsLabel(confirmed.nights)}
            </Text>
            <Box bg="var(--hb-gray)" w="100%" p={16} style={{ borderRadius: 20 }}>
              <Text fz={28} fw={800}>{money(confirmed.total_price, confirmed.currency)}</Text>
              {Number(confirmed.discount ?? 0) > 0 && (
                <Text c="green.8" fz={14} fw={600}>
                  
                  {t("Скидка")} {money(Number(confirmed.discount), confirmed.currency)}
                  {confirmed.promo_code ? t(" · промокод {0}", confirmed.promo_code) : ""}
                  {confirmed.loyalty_percent ? t(" · бонусы {0}%", confirmed.loyalty_percent) : ""}
                </Text>
              )}
              <Text c="dimmed" fz={14}>
                {humanDate(confirmed.check_in)} — {humanDate(confirmed.check_out)}
              </Text>
            </Box>
            <Button fullWidth size="lg" component={Link} href="/bookings">{t("Мои брони")}</Button>
            <Button fullWidth variant="subtle" color="ink" c="ink.8" onClick={() => setConfirmed(null)}>
              
              {t("Остаться здесь")}
            </Button>
            <CancelButton booking={confirmed} onClick={() => cancelBooking.ask(confirmed)} />
          </Stack>
        )}
      </Modal>
      {cancelBooking.modal}
    </Stack>
  );
}
