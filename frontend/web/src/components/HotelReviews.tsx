"use client";

import { ActionIcon, Avatar, Button, Group, Paper, Rating, Skeleton, Stack, Text, Textarea, Title } from "@mantine/core";
import { notifications } from "@mantine/notifications";
import { IconStarFilled, IconTrash } from "@tabler/icons-react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import dayjs from "dayjs";
import { useState } from "react";

import { BookingApi, errorMessage, HotelApi, type Hotel, type Review } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { plural } from "@/lib/format";

function ReviewForm({ hotelId, mine }: { hotelId: number; mine?: Review }) {
  const queryClient = useQueryClient();
  const [rating, setRating] = useState(mine?.rating ?? 0);
  const [comment, setComment] = useState(mine?.comment ?? "");
  const save = useMutation({
    mutationFn: () => HotelApi.saveReview(hotelId, { rating, comment }),
    onSuccess: () => {
      notifications.show({ color: "green", message: mine ? "Отзыв обновлён" : "Спасибо за отзыв!" });
      queryClient.invalidateQueries({ queryKey: ["reviews", hotelId] });
      queryClient.invalidateQueries({ queryKey: ["hotel", hotelId] });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });
  return (
    <Paper p={20} radius={24} bg="var(--hb-gray)">
      <Stack gap={10}>
        <Text fw={700}>{mine ? "Ваш отзыв" : "Оцените отель"}</Text>
        <Rating value={rating} onChange={setRating} size="lg" />
        <Textarea
          variant="default"
          placeholder="Что понравилось, что нет (необязательно)"
          autosize
          minRows={2}
          maxLength={2000}
          value={comment}
          onChange={(e) => setComment(e.currentTarget.value)}
        />
        <Button w="fit-content" disabled={rating < 1} loading={save.isPending} onClick={() => save.mutate()}>
          {mine ? "Сохранить отзыв" : "Отправить отзыв"}
        </Button>
      </Stack>
    </Paper>
  );
}

/** Оценки и отзывы. Оставить отзыв может гость с подтверждённой бронью в этом отеле. */
export function HotelReviews({ hotel }: { hotel?: Hotel }) {
  const hotelId = hotel?.id;
  const { user } = useAuth();
  const queryClient = useQueryClient();
  const reviews = useQuery({
    queryKey: ["reviews", hotelId],
    queryFn: () => HotelApi.reviews(hotelId!),
    enabled: !!hotelId,
  });
  const bookings = useQuery({ queryKey: ["bookings"], queryFn: BookingApi.list, enabled: !!user });
  const canReview = !!bookings.data?.some((b) => b.hotel_id === hotelId && b.status === "confirmed");
  const mine = reviews.data?.find((r) => r.user_id === user?.id);

  const remove = useMutation({
    mutationFn: (id: number) => HotelApi.deleteReview(id),
    onSuccess: () => {
      notifications.show({ color: "green", message: "Отзыв удалён" });
      queryClient.invalidateQueries({ queryKey: ["reviews", hotelId] });
      queryClient.invalidateQueries({ queryKey: ["hotel", hotelId] });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  return (
    <Stack gap={16}>
      <Group gap={10} align="baseline">
        <Title order={2}>Отзывы</Title>
        {hotel && hotel.reviews_count > 0 && (
          <Group gap={4}>
            <IconStarFilled size={18} color="#FFB800" />
            <Text fw={700} fz={18}>{Number(hotel.rating).toFixed(1)}</Text>
            <Text c="dimmed">· {hotel.reviews_count} {plural(hotel.reviews_count, "отзыв", "отзыва", "отзывов")}</Text>
          </Group>
        )}
      </Group>

      {user && hotelId && canReview && <ReviewForm key={mine?.id ?? "new"} hotelId={hotelId} mine={mine} />}
      {user && !canReview && bookings.isSuccess && (
        <Text c="dimmed" fz={14}>Оставить отзыв можно после бронирования в этом отеле.</Text>
      )}

      {reviews.isPending && <Skeleton h={80} radius={20} />}
      {reviews.data?.length === 0 && <Text c="dimmed">Отзывов пока нет — станьте первым.</Text>}
      {reviews.data?.map((r) => (
        <Paper key={r.id} p={18} radius={20} withBorder style={{ borderColor: "var(--hb-border)" }}>
          <Group justify="space-between" align="flex-start" wrap="nowrap">
            <Group gap={12} align="flex-start" wrap="nowrap">
              <Avatar radius="xl" color="brand" variant="filled">{r.author[0]?.toUpperCase()}</Avatar>
              <Stack gap={4}>
                <Group gap={8}>
                  <Text fw={700}>{r.author}</Text>
                  <Rating value={r.rating} readOnly size="sm" />
                  <Text c="dimmed" fz={13}>{dayjs(r.updated_at).format("D MMM YYYY")}</Text>
                </Group>
                {r.comment && <Text style={{ whiteSpace: "pre-wrap" }}>{r.comment}</Text>}
              </Stack>
            </Group>
            {(r.user_id === user?.id || user?.role === "admin") && (
              <ActionIcon
                variant="subtle"
                color="red"
                radius="xl"
                aria-label="Удалить отзыв"
                onClick={() => {
                  if (window.confirm("Удалить отзыв?")) remove.mutate(r.id);
                }}
              >
                <IconTrash size={17} />
              </ActionIcon>
            )}
          </Group>
        </Paper>
      ))}
    </Stack>
  );
}
