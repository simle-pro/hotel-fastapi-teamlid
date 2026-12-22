"use client";

import {
  ActionIcon,
  Avatar,
  Badge,
  Box,
  Group,
  Paper,
  ScrollArea,
  Skeleton,
  Stack,
  Text,
  Textarea,
  Title,
  Tooltip,
  UnstyledButton,
} from "@mantine/core";
import { notifications } from "@mantine/notifications";
import { IconArrowLeft, IconBuildingSkyscraper, IconSend, IconWifi, IconWifiOff } from "@tabler/icons-react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import dayjs from "dayjs";
import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import { Suspense, useEffect, useRef, useState } from "react";

import { RequireAuth } from "@/components/RequireAuth";
import { EmptyState, ErrorState } from "@/components/States";
import { ChatApi, errorMessage, type ChatMessage, type ChatThread } from "@/lib/api";
import { CHAT_UNREAD, CHATS, chatMessagesKey, mergeMessages, useChatSocket } from "@/lib/chat";
import { t } from "@/lib/i18n";

function when(iso: string | null) {
  if (!iso) return "";
  const d = dayjs(iso);
  return d.isSame(dayjs(), "day") ? d.format("HH:mm") : d.format("D MMM");
}

/** Собеседник: для гостя — отель, для персонала — гость. */
const partner = (t: ChatThread) => (t.me === "guest" ? t.hotel_name : t.guest_name);

function ThreadRow({ thread, active }: { thread: ChatThread; active: boolean }) {
  return (
    <UnstyledButton
      component={Link}
      href={`/chats?thread=${thread.id}`}
      p={12}
      style={{
        borderRadius: 20,
        background: active ? "var(--hb-selected)" : "transparent",
      }}
      className="chat-thread"
    >
      <Group wrap="nowrap" gap={12}>
        <Avatar radius="xl" size={46} color="brand" variant="filled">
          {thread.me === "guest" ? <IconBuildingSkyscraper size={22} /> : partner(thread)[0]?.toUpperCase()}
        </Avatar>
        <Stack gap={0} style={{ flex: 1, minWidth: 0 }}>
          <Group justify="space-between" wrap="nowrap" gap={8}>
            <Text fw={700} lineClamp={1}>
              {partner(thread)}
            </Text>
            <Text c="dimmed" fz={12} style={{ flexShrink: 0 }}>
              {when(thread.last_message_at ?? thread.created_at)}
            </Text>
          </Group>
          <Group justify="space-between" wrap="nowrap" gap={8}>
            <Text c="dimmed" fz={14} lineClamp={1}>
              {thread.me === "staff" && (
                <Text span c="ink.7" fw={600}>
                  {thread.hotel_name} ·{" "}
                </Text>
              )}
              {thread.last_message ?? t("Новая переписка")}
            </Text>
            {thread.unread > 0 && (
              <Badge color="red" circle size="sm">
                {thread.unread}
              </Badge>
            )}
          </Group>
        </Stack>
      </Group>
    </UnstyledButton>
  );
}

function Bubble({ message, mine }: { message: ChatMessage; mine: boolean }) {
  return (
    <Group justify={mine ? "flex-end" : "flex-start"}>
      <Box
        maw="78%"
        px={14}
        py={10}
        style={{
          borderRadius: 20,
          borderBottomRightRadius: mine ? 6 : 20,
          borderBottomLeftRadius: mine ? 20 : 6,
          background: mine ? "#FFDD2D" : "var(--hb-gray)",
          color: mine ? "#21201F" : undefined,
        }}
      >
        <Text fz={15} style={{ whiteSpace: "pre-wrap", wordBreak: "break-word" }}>
          {message.text}
        </Text>
        <Text fz={11} ta="right" mt={2} c={mine ? "rgba(33,32,31,0.6)" : "dimmed"}>
          {dayjs(message.created_at).format("HH:mm")}
        </Text>
      </Box>
    </Group>
  );
}

function Conversation({ thread }: { thread: ChatThread }) {
  const queryClient = useQueryClient();
  const { connected, send } = useChatSocket();
  const [text, setText] = useState("");
  const viewport = useRef<HTMLDivElement>(null);
  const key = chatMessagesKey(thread.id);

  const messages = useQuery({
    queryKey: key,
    queryFn: async () => {
      // Без WebSocket опрашиваем только новые сообщения (after_id) и добавляем к уже загруженным.
      const old = queryClient.getQueryData<ChatMessage[]>(key);
      const after = old?.at(-1)?.id ?? 0;
      return mergeMessages(old, await ChatApi.messages(thread.id, after));
    },
    refetchInterval: connected ? false : 4000,
  });

  const markRead = () => {
    if (!send({ type: "read", thread_id: thread.id })) {
      void ChatApi.read(thread.id).then(() => {
        queryClient.invalidateQueries({ queryKey: CHATS });
        queryClient.invalidateQueries({ queryKey: CHAT_UNREAD });
      });
    }
  };

  // Открыли переписку или пришло новое сообщение в неё — отмечаем прочитанной.
  const count = messages.data?.length ?? 0;
  useEffect(() => {
    if (thread.unread > 0) markRead();
    // eslint-disable-next-line react-hooks/exhaustive-deps -- только при смене переписки/числа сообщений
  }, [thread.id, count]);

  useEffect(() => {
    viewport.current?.scrollTo({
      top: viewport.current.scrollHeight,
      behavior: "smooth",
    });
  }, [count]);

  const sendRest = useMutation({
    mutationFn: (value: string) => ChatApi.send(thread.id, value),
    onSuccess: (message) => {
      queryClient.setQueryData<ChatMessage[]>(key, (old) => mergeMessages(old, [message]));
      queryClient.invalidateQueries({ queryKey: CHATS });
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  const submit = () => {
    const value = text.trim();
    if (!value) return;
    if (!send({ type: "send", thread_id: thread.id, text: value })) sendRest.mutate(value);
    setText("");
  };

  return (
    <Stack gap={0} h="100%">
      <Group gap={12} p={16} style={{ borderBottom: "1px solid var(--hb-border)" }} wrap="nowrap">
        <ActionIcon
          component={Link}
          href="/chats"
          variant="subtle"
          color="ink"
          radius="xl"
          hiddenFrom="md"
          aria-label={t("Все переписки")}
        >
          <IconArrowLeft size={20} />
        </ActionIcon>
        <Stack gap={0} style={{ flex: 1, minWidth: 0 }}>
          <Text fw={800} fz={18} lineClamp={1}>
            {partner(thread)}
          </Text>
          <Text c="dimmed" fz={13} lineClamp={1}>
            {thread.me === "guest" ? (
              <Link href={`/hotels/${thread.hotel_id}`}>{t("Открыть страницу отеля")}</Link>
            ) : (
              t("Гость · {0}", thread.hotel_name)
            )}
          </Text>
        </Stack>
        <Tooltip
          label={
            connected
              ? t("Сообщения приходят мгновенно (WebSocket)")
              : t("Нет WebSocket: проверяем новые сообщения каждые 4 с")
          }
        >
          <Badge
            variant="light"
            color={connected ? "green" : "gray"}
            leftSection={connected ? <IconWifi size={12} /> : <IconWifiOff size={12} />}
          >
            {connected ? t("онлайн") : t("офлайн")}
          </Badge>
        </Tooltip>
      </Group>
      <ScrollArea viewportRef={viewport} style={{ flex: 1 }} px={16} py={12}>
        {messages.isPending && (
          <Stack gap={8}>
            {[1, 2, 3].map((i) => (
              <Skeleton key={i} h={44} radius={20} />
            ))}
          </Stack>
        )}
        {messages.isError && <ErrorState error={messages.error} onRetry={() => messages.refetch()} />}
        {messages.data?.length === 0 && (
          <Stack align="center" gap={4} py={40} c="dimmed" ta="center">
            <Text fw={700} c="ink.8">
              
              {t("Напишите первое сообщение")}
            </Text>
            <Text fz={14}>
              {thread.me === "guest"
                ? t("Спросите про парковку, ранний заезд или трансфер — менеджер отеля ответит здесь.")
                : t("Гость ждёт ответа.")}
            </Text>
          </Stack>
        )}
        <Stack gap={6}>
          {messages.data?.map((m) => (
            <Bubble key={m.id} message={m} mine={m.sender_role === thread.me} />
          ))}
        </Stack>
      </ScrollArea>
      <Group gap={8} p={12} align="flex-end" wrap="nowrap" style={{ borderTop: "1px solid var(--hb-border)" }}>
        <Textarea
          style={{ flex: 1 }}
          autosize
          minRows={1}
          maxRows={5}
          radius="xl"
          placeholder={t("Сообщение…")}
          value={text}
          maxLength={2000}
          onChange={(e) => setText(e.currentTarget.value)}
          onKeyDown={(e) => {
            if (e.key === "Enter" && !e.shiftKey) {
              e.preventDefault();
              submit();
            }
          }}
          aria-label={t("Сообщение")}
        />
        <ActionIcon
          size={44}
          radius="xl"
          onClick={submit}
          disabled={!text.trim()}
          loading={sendRest.isPending}
          aria-label={t("Отправить")}
        >
          <IconSend size={20} />
        </ActionIcon>
      </Group>
    </Stack>
  );
}

function Chats() {
  const params = useSearchParams();
  const router = useRouter();
  const { connected } = useChatSocket();
  const threadId = Number(params.get("thread")) || null;
  const threads = useQuery({
    queryKey: CHATS,
    queryFn: ChatApi.threads,
    refetchInterval: connected ? false : 10_000,
  });
  const active = threads.data?.find((t) => t.id === threadId) ?? null;

  // Ссылка на чужую/удалённую переписку — возвращаемся к списку.
  useEffect(() => {
    if (threadId && threads.data && !active) router.replace("/chats");
  }, [threadId, threads.data, active, router]);

  return (
    <Stack gap={20}>
      <Stack gap={4} visibleFrom={active ? "md" : undefined}>
        <Title order={1} fz={{ base: 30, sm: 40 }}>
          
          {t("Сообщения")}
        </Title>
        <Text c="dimmed">{t("Переписка с отелями: вопросы до заезда, пожелания, ранний заезд")}</Text>
      </Stack>
      <Paper
        radius={32}
        withBorder
        style={{ borderColor: "var(--hb-border)", overflow: "hidden" }}
        h={{ base: "calc(100dvh - 200px)", md: 640 }}
      >
        <Group h="100%" gap={0} wrap="nowrap" align="stretch">
          <Box
            w={{ base: "100%", md: 340 }}
            display={{ base: active ? "none" : "block", md: "block" }}
            style={{ borderRight: "1px solid var(--hb-border)", flexShrink: 0 }}
          >
            <ScrollArea h="100%" p={8}>
              {threads.isPending && (
                <Stack gap={8} p={8}>
                  {[1, 2, 3].map((i) => (
                    <Skeleton key={i} h={64} radius={20} />
                  ))}
                </Stack>
              )}
              {threads.isError && <ErrorState error={threads.error} onRetry={() => threads.refetch()} />}
              {threads.data?.length === 0 && (
                <EmptyState title={t("Переписок пока нет")} text={t("Откройте страницу отеля и нажмите «Написать отелю».")} />
              )}
              <Stack gap={2}>
                {threads.data?.map((t) => (
                  <ThreadRow key={t.id} thread={t} active={t.id === threadId} />
                ))}
              </Stack>
            </ScrollArea>
          </Box>
          <Box style={{ flex: 1, minWidth: 0 }} display={{ base: active ? "block" : "none", md: "block" }}>
            {active ? (
              <Conversation key={active.id} thread={active} />
            ) : (
              <Stack h="100%" align="center" justify="center" c="dimmed" gap={4} p={24} ta="center">
                <Text fw={700} c="ink.8">
                  
                  {t("Выберите переписку")}
                </Text>
                <Text fz={14}>{t("Новые сообщения приходят сразу, без перезагрузки страницы")}</Text>
              </Stack>
            )}
          </Box>
        </Group>
      </Paper>
    </Stack>
  );
}

export default function ChatsPage() {
  return (
    <RequireAuth>
      <Suspense>
        <Chats />
      </Suspense>
    </RequireAuth>
  );
}
