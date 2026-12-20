"use client";

import { Button, Grid, NumberInput, Paper, Select, Stack, Text, TextInput, Textarea, Title } from "@mantine/core";
import { useForm } from "@mantine/form";
import { notifications } from "@mantine/notifications";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";

import { RequireAuth } from "@/components/RequireAuth";
import { errorMessage, HotelApi } from "@/lib/api";
import { ROOM_TYPES } from "@/lib/format";

function HotelForm() {
  const queryClient = useQueryClient();
  const form = useForm({
    initialValues: { name: "", city: "", country: "TJ", address: "", description: "", rating: 4.5 },
    validate: {
      name: (v) => (v.trim() ? null : "Обязательное поле"),
      city: (v) => (v.trim() ? null : "Обязательное поле"),
      address: (v) => (v.trim() ? null : "Обязательное поле"),
    },
  });
  const create = useMutation({
    mutationFn: (v: typeof form.values) => HotelApi.createHotel({ ...v, rating: Number(v.rating).toFixed(1) }),
    onSuccess: (h) => {
      notifications.show({ color: "green", message: `Отель «${h.name}» создан (id ${h.id})` });
      form.reset();
      queryClient.invalidateQueries();
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });
  return (
    <Paper p={24} radius={28} bg="var(--hb-gray)">
      <form onSubmit={form.onSubmit((v) => create.mutate(v))}>
        <Stack gap={12}>
          <Title order={3}>Новый отель</Title>
          <TextInput variant="default" label="Название" {...form.getInputProps("name")} />
          <Grid gap={12}>
            <Grid.Col span={8}><TextInput variant="default" label="Город" {...form.getInputProps("city")} /></Grid.Col>
            <Grid.Col span={4}><TextInput variant="default" label="Страна" {...form.getInputProps("country")} /></Grid.Col>
          </Grid>
          <TextInput variant="default" label="Адрес" {...form.getInputProps("address")} />
          <NumberInput variant="default" label="Рейтинг" min={0} max={5} step={0.1} decimalScale={1} {...form.getInputProps("rating")} />
          <Textarea variant="default" label="Описание" autosize minRows={2} {...form.getInputProps("description")} />
          <Button type="submit" loading={create.isPending}>Создать отель</Button>
        </Stack>
      </form>
    </Paper>
  );
}

function RoomForm() {
  const queryClient = useQueryClient();
  const hotels = useQuery({ queryKey: ["catalog-cities"], queryFn: () => HotelApi.search({ page_size: 100 }) });
  const form = useForm({
    initialValues: { hotel_id: "", room_type: "standard", price_per_night: 100, currency: "USD", total_rooms: 5 },
    validate: { hotel_id: (v) => (v ? null : "Выберите отель или введите id") },
  });
  const options = [...new Map((hotels.data ?? []).map((r) => [r.hotel_id, `${r.hotel_name} (${r.city})`])).entries()].map(
    ([value, label]) => ({ value: String(value), label }),
  );
  const create = useMutation({
    mutationFn: (v: typeof form.values) =>
      HotelApi.createRoom(Number(v.hotel_id), {
        room_type: v.room_type,
        price_per_night: Number(v.price_per_night),
        currency: v.currency,
        total_rooms: Number(v.total_rooms),
        available_rooms: Number(v.total_rooms),
      }),
    onSuccess: (r) => {
      notifications.show({ color: "green", message: `Номер «${r.room_type}» добавлен в ${r.hotel_name}` });
      queryClient.invalidateQueries();
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });
  return (
    <Paper p={24} radius={28} bg="var(--hb-gray)">
      <form onSubmit={form.onSubmit((v) => create.mutate(v))}>
        <Stack gap={12}>
          <Title order={3}>Новая категория номеров</Title>
          <Select variant="default" label="Отель" searchable data={options} placeholder="Выберите отель"
            description="Новый отель без номеров не попадёт в поиск — введите его id вручную"
            {...form.getInputProps("hotel_id")} />
          <TextInput variant="default" label="или id отеля" placeholder="например, 3"
            value={form.values.hotel_id} onChange={(e) => form.setFieldValue("hotel_id", e.currentTarget.value.replace(/\D/g, ""))} />
          <Select variant="default" label="Тип" data={Object.entries(ROOM_TYPES).map(([value, label]) => ({ value, label }))}
            {...form.getInputProps("room_type")} />
          <Grid gap={12}>
            <Grid.Col span={6}><NumberInput variant="default" label="Цена за ночь" min={0} decimalScale={2} {...form.getInputProps("price_per_night")} /></Grid.Col>
            <Grid.Col span={6}><Select variant="default" label="Валюта" data={["USD", "EUR", "RUB", "TJS"]} {...form.getInputProps("currency")} /></Grid.Col>
          </Grid>
          <NumberInput variant="default" label="Количество номеров" min={1} {...form.getInputProps("total_rooms")} />
          <Button type="submit" loading={create.isPending}>Добавить номера</Button>
        </Stack>
      </form>
    </Paper>
  );
}

export default function AdminPage() {
  return (
    <RequireAuth admin>
      <Stack gap={24}>
        <Stack gap={4}>
          <Title order={1} fz={{ base: 30, sm: 40 }}>Управление отелями</Title>
          <Text c="dimmed">Запросы идут в Hotel Service с вашим токеном администратора</Text>
        </Stack>
        <Grid gap={24}>
          <Grid.Col span={{ base: 12, md: 6 }}><HotelForm /></Grid.Col>
          <Grid.Col span={{ base: 12, md: 6 }}><RoomForm /></Grid.Col>
        </Grid>
      </Stack>
    </RequireAuth>
  );
}
