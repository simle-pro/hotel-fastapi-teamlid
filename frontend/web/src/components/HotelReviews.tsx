"use client";

import { ActionIcon, Avatar, Button, Group, Paper, Rating, Skeleton, Stack, Text, Textarea, Title } from "@mantine/core";
import { notifications } from "@mantine/notifications";
import { IconMessageReply, IconStarFilled, IconTrash } from "@tabler/icons-react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import dayjs from "dayjs";
import { useState } from "react";

import { BookingApi, errorMessage, HotelApi, type Hotel, type Review } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { plural } from "@/lib/format";
import { t } from "@/lib/i18n";

function ReviewForm({ hotelId, mine }: { hotelId: number; mine?: Review }) {
  const queryClient = useQueryClient();
  const [rating, setRating] = useState(mine?.rating ?? 0);
  const [comment, setComment] = useState(mine?.comment ?? "");
  const save = useMutation({
    mutationFn: () => HotelApi.saveReview(hotelId, { rating, comment }),
    onSuccess: () => {
      notifications.show({ color: "green", message: mine ? t("Отзыв обновлён") : t("Спасибо за отзыв!") });
      queryClient.invalidateQueries({ queryKey: ["reviews", hotelId] });
      queryClient.invalidateQueries({ queryKey: ["hotel", hotelId] });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });
  return (
    <Paper p={20} radius={24} bg="var(--hb-gray)">
      <Stack gap={10}>
        <Text fw={700}>{mine ? t("Ваш отзыв") : t("Оцените отель")}</Text>
        <Rating value={rating} onChange={setRating} size="lg" />
        <Textarea
          variant="default"
          placeholder={t("Что понравилось, что нет (необязательно)")}
          autosize
          minRows={2}
          maxLength={2000}
          value={comment}
          onChange={(e) => setComment(e.currentTarget.value)}
        />
        <Button w="fit-content" disabled={rating < 1} loading={save.isPending} onClick={() => save.mutate()}>
          {mine ? t("Сохранить отзыв") : t("Отправить отзыв")}
        </Button>
      </Stack>
    </Paper>
  );
}

/** Ответ владельца отеля на отзыв: показ, а владельцу и админу — форма. */
function Reply({ review, canReply }: { review: Review; canReply: boolean }) {
  const queryClient = useQueryClient();
  const [editing, setEditing] = useState(false);
  const [text, setText] = useState(review.reply ?? "");
  const refresh = () => queryClient.invalidateQueries({ queryKey: ["reviews", review.hotel_id] });
  const save = useMutation({
    mutationFn: () => HotelApi.replyReview(review.id, text),
    onSuccess: () => {
      setEditing(false);
      notifications.show({ color: "green", message: t("Ответ опубликован") });
      refresh();
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });
  const remove = useMutation({
    mutationFn: () => HotelApi.deleteReply(review.id),
    onSuccess: () => {
      setText("");
      refresh();
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  if (editing) {
    return (
      <Stack gap={8} mt={6}>
        <Textarea
          variant="default"
          placeholder={t("Ответ гостю от имени отеля")}
          autosize
          minRows={2}
          maxLength={2000}
          value={text}
          onChange={(e) => setText(e.currentTarget.value)}
        />
        <Group gap={8}>
          <Button size="xs" disabled={!text.trim()} loading={save.isPending} onClick={() => save.mutate()}>
            
            {t("Опубликовать")}
          </Button>
          <Button size="xs" variant="subtle" color="ink" c="ink.8" onClick={() => setEditing(false)}>
            
            {t("Отмена")}
          </Button>
        </Group>
      </Stack>
    );
  }
  return (
    <>
      {review.reply && (
        <Paper mt={6} p={12} radius={16} bg="var(--hb-gray)">
          <Group gap={6} mb={4}>
            <IconMessageReply size={16} />
            <Text fw={700} fz={14}>{t("Ответ отеля")}</Text>
            {review.reply_at && <Text c="dimmed" fz={12}>{dayjs(review.reply_at).format("D MMM YYYY")}</Text>}
          </Group>
          <Text fz={14} style={{ whiteSpace: "pre-wrap" }}>{review.reply}</Text>
        </Paper>
      )}
      {canReply && (
        <Group gap={4} mt={4}>
          <Button size="compact-sm" variant="subtle" color="ink" c="ink.8" onClick={() => setEditing(true)}>
            {review.reply ? t("Изменить ответ") : t("Ответить")}
          </Button>
          {review.reply && (
            <Button size="compact-sm" variant="subtle" color="red" loading={remove.isPending} onClick={() => remove.mutate()}>
              
              {t("Удалить ответ")}
            </Button>
          )}
        </Group>
      )}
    </>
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
  // Отвечать на отзывы может владелец отеля или администратор.
  const canReply = !!user && (user.role === "admin" || (user.role === "manager" && hotel?.owner_id === user.id));

  const remove = useMutation({
    mutationFn: (id: number) => HotelApi.deleteReview(id),
    onSuccess: () => {
      notifications.show({ color: "green", message: t("Отзыв удалён") });
      queryClient.invalidateQueries({ queryKey: ["reviews", hotelId] });
      queryClient.invalidateQueries({ queryKey: ["hotel", hotelId] });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  return (
    <Stack gap={16}>
      <Group gap={10} align="baseline">
        <Title order={2}>{t("Отзывы")}</Title>
        {hotel && hotel.reviews_count > 0 && (
          <Group gap={4}>
            <IconStarFilled size={18} color="#FFB800" />
            <Text fw={700} fz={18}>{Number(hotel.rating).toFixed(1)}</Text>
            <Text c="dimmed">· {hotel.reviews_count} {plural(hotel.reviews_count, t("отзыв"), t("отзыва"), t("отзывов"))}</Text>
          </Group>
        )}
      </Group>

      {user && hotelId && canReview && <ReviewForm key={mine?.id ?? "new"} hotelId={hotelId} mine={mine} />}
      {user && !canReview && bookings.isSuccess && (
        <Text c="dimmed" fz={14}>{t("Оставить отзыв можно после бронирования в этом отеле.")}</Text>
      )}

      {reviews.isPending && <Skeleton h={80} radius={20} />}
      {reviews.data?.length === 0 && <Text c="dimmed">{t("Отзывов пока нет — станьте первым.")}</Text>}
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
                <Reply key={`${r.id}-${r.reply_at ?? ""}`} review={r} canReply={canReply} />
              </Stack>
            </Group>
            {(r.user_id === user?.id || user?.role === "admin") && (
              <ActionIcon
                variant="subtle"
                color="red"
                radius="xl"
                aria-label={t("Удалить отзыв")}
                onClick={() => {
                  if (window.confirm(t("Удалить отзыв?"))) remove.mutate(r.id);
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
