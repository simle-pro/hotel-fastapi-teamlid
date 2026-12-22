"use client";

import {
  ActionIcon,
  Badge,
  Box,
  Button,
  Chip,
  Grid,
  Group,
  Modal,
  NumberInput,
  Paper,
  Select,
  Skeleton,
  Stack,
  Text,
  TextInput,
  Textarea,
  Title,
  Tooltip,
} from "@mantine/core";
import { useForm } from "@mantine/form";
import { notifications } from "@mantine/notifications";
import { IconBed, IconPencil, IconPhoto, IconPlus, IconStarFilled, IconTrash } from "@tabler/icons-react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import Link from "next/link";
import { useState } from "react";

import { HotelCover } from "@/components/HotelCover";
import { PhotoGallery } from "@/components/PhotoGallery";
import { EmptyState, ErrorState } from "@/components/States";
import { AMENITIES } from "@/lib/amenities";
import { errorMessage, HotelApi, type HotelInput, type MyHotel, type RoomAdmin, type RoomInput } from "@/lib/api";
import { money, ROOM_TYPES, roomTypeLabel } from "@/lib/format";
import { t } from "@/lib/i18n";

const MY_HOTELS = ["my-hotels"];

function useInvalidate() {
  const queryClient = useQueryClient();
  return () => {
    queryClient.invalidateQueries({ queryKey: MY_HOTELS });
    queryClient.invalidateQueries({ queryKey: ["search"] });
    queryClient.invalidateQueries({ queryKey: ["hotel"] });
    queryClient.invalidateQueries({ queryKey: ["hotel-rooms"] });
  };
}

const onError = (e: unknown) => notifications.show({ color: "red", message: errorMessage(e) });

// ---------- Отель: создание и редактирование ----------

function HotelFormModal({ hotel, opened, onClose }: { hotel?: MyHotel; opened: boolean; onClose: () => void }) {
  const invalidate = useInvalidate();
  const form = useForm<HotelInput>({
    initialValues: {
      name: hotel?.name ?? "",
      city: hotel?.city ?? "",
      country: hotel?.country ?? "TJ",
      address: hotel?.address ?? "",
      description: hotel?.description ?? "",
      amenities: hotel?.amenities ?? [],
      photos: hotel?.photos ?? [],
    },
    validate: {
      photos: (v) => ((v ?? []).length <= 8 ? null : t("Не больше 8 фото")),
      name: (v) => (v.trim() ? null : t("Обязательное поле")),
      city: (v) => (v.trim() ? null : t("Обязательное поле")),
      country: (v) => (v.trim() ? null : t("Обязательное поле")),
      address: (v) => (v.trim() ? null : t("Обязательное поле")),
    },
  });
  const save = useMutation({
    mutationFn: (v: HotelInput) => (hotel ? HotelApi.updateHotel(hotel.id, v) : HotelApi.createHotel(v)),
    onSuccess: (h) => {
      notifications.show({ color: "green", message: hotel ? t("Отель сохранён") : t("Отель «{0}» создан", h.name) });
      invalidate();
      if (!hotel) form.reset();
      onClose();
    },
    onError,
  });
  return (
    <Modal opened={opened} onClose={onClose} title={hotel ? t("Изменить отель") : t("Новый отель")} radius="lg" size="lg">
      <form onSubmit={form.onSubmit((v) => save.mutate(v))}>
        <Stack gap={12}>
          <TextInput variant="default" label={t("Название")} {...form.getInputProps("name")} />
          <Grid gap={12}>
            <Grid.Col span={8}><TextInput variant="default" label={t("Город")} {...form.getInputProps("city")} /></Grid.Col>
            <Grid.Col span={4}><TextInput variant="default" label={t("Страна")} {...form.getInputProps("country")} /></Grid.Col>
          </Grid>
          <TextInput variant="default" label={t("Адрес")} {...form.getInputProps("address")} />
          <Textarea variant="default" label={t("Описание")} autosize minRows={2} {...form.getInputProps("description")} />
          <Stack gap={6}>
            <Text fw={500} fz={14}>{t("Удобства")}</Text>
            <Chip.Group multiple {...form.getInputProps("amenities")}>
              <Group gap={6}>
                {AMENITIES.map((a) => (
                  <Chip key={a.code} value={a.code} radius="xl" size="sm" color="ink" variant="light">
                    {t(a.label)}
                  </Chip>
                ))}
              </Group>
            </Chip.Group>
          </Stack>
          <PhotoGallery
            value={form.values.photos ?? []}
            onChange={(photos) => form.setFieldValue("photos", photos)}
            error={form.errors.photos as string | undefined}
          />
          <Text c="dimmed" fz={13}>{t("Рейтинг считается автоматически по оценкам гостей.")}</Text>
          <Button type="submit" loading={save.isPending}>{hotel ? t("Сохранить") : t("Создать отель")}</Button>
        </Stack>
      </form>
    </Modal>
  );
}

// ---------- Номер: создание и редактирование ----------

function RoomFormModal({
  hotelId,
  room,
  opened,
  onClose,
}: {
  hotelId: number;
  room?: RoomAdmin;
  opened: boolean;
  onClose: () => void;
}) {
  const invalidate = useInvalidate();
  const form = useForm<RoomInput>({
    initialValues: {
      room_type: room?.room_type ?? "standard",
      price_per_night: room?.price_per_night ?? 100,
      currency: room?.currency ?? "USD",
      total_rooms: room?.total_rooms ?? 5,
      available_rooms: room?.available_rooms ?? 5,
    },
    validate: {
      total_rooms: (v) => (v >= 1 ? null : t("Минимум 1")),
      available_rooms: (v, values) =>
        v < 0 ? t("Не меньше 0") : v > values.total_rooms ? t("Не больше общего количества") : null,
      price_per_night: (v) => (v >= 0 ? null : t("Цена не может быть отрицательной")),
    },
  });
  const save = useMutation({
    mutationFn: (v: RoomInput) => {
      const data = { ...v, price_per_night: Number(v.price_per_night), total_rooms: Number(v.total_rooms), available_rooms: Number(v.available_rooms) };
      return room ? HotelApi.updateRoom(room.id, data) : HotelApi.createRoom(hotelId, data);
    },
    onSuccess: () => {
      notifications.show({ color: "green", message: room ? t("Номер сохранён") : t("Номера добавлены") });
      invalidate();
      if (!room) form.reset();
      onClose();
    },
    onError,
  });
  return (
    <Modal opened={opened} onClose={onClose} title={room ? t("Изменить номер") : t("Новая категория номеров")} radius="lg">
      <form onSubmit={form.onSubmit((v) => save.mutate(v))}>
        <Stack gap={12}>
          <Select
            variant="default"
            label={t("Тип")}
            data={Object.entries(ROOM_TYPES).map(([value, label]) => ({ value, label: t(label) }))}
            allowDeselect={false}
            {...form.getInputProps("room_type")}
          />
          <Grid gap={12}>
            <Grid.Col span={7}>
              <NumberInput variant="default" label={t("Цена за ночь")} min={0} decimalScale={2} {...form.getInputProps("price_per_night")} />
            </Grid.Col>
            <Grid.Col span={5}>
              <Select variant="default" label={t("Валюта")} data={["USD", "EUR", "RUB", "TJS"]} allowDeselect={false} {...form.getInputProps("currency")} />
            </Grid.Col>
          </Grid>
          <Grid gap={12}>
            <Grid.Col span={6}>
              <NumberInput variant="default" label={t("Всего номеров")} min={1} {...form.getInputProps("total_rooms")} />
            </Grid.Col>
            <Grid.Col span={6}>
              <NumberInput variant="default" label={t("Из них сдаётся")} min={0} {...form.getInputProps("available_rooms")} />
            </Grid.Col>
          </Grid>
          <Button type="submit" loading={save.isPending}>{room ? t("Сохранить") : t("Добавить номера")}</Button>
        </Stack>
      </form>
    </Modal>
  );
}

// ---------- Карточка отеля с номерами ----------

function HotelCardAdmin({ hotel, showOwner }: { hotel: MyHotel; showOwner: boolean }) {
  const invalidate = useInvalidate();
  const [editHotel, setEditHotel] = useState(false);
  const [roomModal, setRoomModal] = useState<{ room?: RoomAdmin } | null>(null);

  const removeHotel = useMutation({
    mutationFn: () => HotelApi.deleteHotel(hotel.id),
    onSuccess: () => {
      notifications.show({ color: "green", message: t("Отель «{0}» удалён", hotel.name) });
      invalidate();
    },
    onError,
  });
  const removeRoom = useMutation({
    mutationFn: (id: number) => HotelApi.deleteRoom(id),
    onSuccess: () => {
      notifications.show({ color: "green", message: t("Номер удалён") });
      invalidate();
    },
    onError,
  });

  return (
    <Paper p={{ base: 12, sm: 14 }} radius={30} bg="var(--hb-gray)">
      <Group align="stretch" gap={18} wrap="nowrap">
        <Box visibleFrom="sm" w={230} style={{ flexShrink: 0 }}>
          <HotelCover seed={hotel.id} photo={hotel.photos?.[0]} height="100%" radius={22}>
            <Group pos="absolute" left={10} bottom={10} gap={6}>
              <Badge variant="white" color="dark" size="sm" leftSection={<IconPhoto size={11} />}>
                {hotel.photos?.length ?? 0}
              </Badge>
              <Badge variant="white" color="dark" size="sm" leftSection={<IconBed size={11} />}>
                {hotel.rooms.reduce((n, r) => n + r.total_rooms, 0)}
              </Badge>
            </Group>
          </HotelCover>
        </Box>
        <Stack gap={14} py={{ base: 4, sm: 6 }} pr={{ base: 4, sm: 6 }} style={{ flex: 1, minWidth: 0 }}>
          <Group justify="space-between" align="flex-start" wrap="nowrap">
            <Stack gap={4}>
              <Group gap={8}>
                <Title order={3}>
                  <Link href={`/hotels/${hotel.id}`}>{hotel.name}</Link>
                </Title>
                <Badge color="ink" variant="light" leftSection={<IconStarFilled size={11} color="#FFB800" />}>
                  {hotel.reviews_count > 0 ? `${Number(hotel.rating).toFixed(1)} · ${hotel.reviews_count}` : t("нет отзывов")}
                </Badge>
              </Group>
              <Text c="dimmed" fz={14}>
                {hotel.city}, {hotel.country} · {hotel.address}
                {showOwner && t(" · владелец id {0}", hotel.owner_id ?? "—")}
              </Text>
            </Stack>
            <Group gap={6} wrap="nowrap">
              <Tooltip label={t("Изменить отель")}>
                <ActionIcon variant="light" color="ink" size="lg" radius="xl" onClick={() => setEditHotel(true)} aria-label={t("Изменить отель")}>
                  <IconPencil size={18} />
                </ActionIcon>
              </Tooltip>
              <Tooltip label={t("Удалить отель")}>
                <ActionIcon
                  variant="light"
                  color="red"
                  size="lg"
                  radius="xl"
                  loading={removeHotel.isPending}
                  aria-label={t("Удалить отель")}
                  onClick={() => {
                    if (window.confirm(t("Удалить отель «{0}» вместе с номерами?", hotel.name))) removeHotel.mutate();
                  }}
                >
                  <IconTrash size={18} />
                </ActionIcon>
              </Tooltip>
            </Group>
          </Group>

          <Stack gap={8}>
            {hotel.rooms.length === 0 && <Text c="dimmed" fz={14}>{t("Номеров пока нет — без них отель не попадёт в поиск.")}</Text>}
            {hotel.rooms.map((room) => (
              <Group key={room.id} justify="space-between" wrap="nowrap" p={12} bg="var(--hb-card)" style={{ borderRadius: 18, boxShadow: "0 1px 2px rgba(0,0,0,0.04)" }}>
                <Group gap={12} wrap="nowrap">
                  <IconBed size={22} />
                  <Stack gap={0}>
                    <Text fw={600}>{roomTypeLabel(room.room_type)}</Text>
                    <Text c="dimmed" fz={13}>
                      {money(room.price_per_night, room.currency)}  {t("/ ночь · сдаётся")} {room.available_rooms}  {t("из")} {room.total_rooms}
                    </Text>
                  </Stack>
                </Group>
                <Group gap={6} wrap="nowrap">
                  <ActionIcon variant="subtle" color="ink" radius="xl" aria-label={t("Изменить номер")} onClick={() => setRoomModal({ room })}>
                    <IconPencil size={17} />
                  </ActionIcon>
                  <ActionIcon
                    variant="subtle"
                    color="red"
                    radius="xl"
                    aria-label={t("Удалить номер")}
                    onClick={() => {
                      if (window.confirm(t("Удалить эту категорию номеров?"))) removeRoom.mutate(room.id);
                    }}
                  >
                    <IconTrash size={17} />
                  </ActionIcon>
                </Group>
              </Group>
            ))}
            <Button variant="light" color="ink" c="ink.8" leftSection={<IconPlus size={16} />} onClick={() => setRoomModal({})} w="fit-content">
              
              {t("Добавить номера")}
            </Button>
          </Stack>
        </Stack>
      </Group>

      <HotelFormModal key={`h-${hotel.id}-${editHotel}`} hotel={hotel} opened={editHotel} onClose={() => setEditHotel(false)} />
      {roomModal && (
        <RoomFormModal hotelId={hotel.id} room={roomModal.room} opened onClose={() => setRoomModal(null)} />
      )}
    </Paper>
  );
}

/** Раздел «Мои отели»: менеджеру — свои отели, администратору — все (showOwner). */
export function ManageHotels({ showOwner = false }: { showOwner?: boolean }) {
  const hotels = useQuery({ queryKey: MY_HOTELS, queryFn: HotelApi.myHotels });
  const [creating, setCreating] = useState(false);

  return (
    <Stack gap={16}>
      <Group justify="space-between">
        <Text c="dimmed">{hotels.data ? t("Отелей: {0}", hotels.data.length) : " "}</Text>
        <Button leftSection={<IconPlus size={18} />} onClick={() => setCreating(true)}>{t("Добавить отель")}</Button>
      </Group>
      {hotels.isPending && [1, 2].map((i) => <Skeleton key={i} h={160} radius={28} />)}
      {hotels.isError && <ErrorState error={hotels.error} onRetry={() => hotels.refetch()} />}
      {hotels.data?.length === 0 && (
        <EmptyState title={t("Отелей пока нет")} text={t("Добавьте первый отель, затем номера — и он появится в поиске.")} />
      )}
      {hotels.data?.map((hotel) => <HotelCardAdmin key={hotel.id} hotel={hotel} showOwner={showOwner} />)}
      <HotelFormModal key={`new-${creating}`} opened={creating} onClose={() => setCreating(false)} />
    </Stack>
  );
}
