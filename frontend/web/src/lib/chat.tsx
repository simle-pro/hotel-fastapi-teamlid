"use client";

import { useQuery, useQueryClient } from "@tanstack/react-query";
import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from "react";

import { ChatApi, chatSocketUrl, refreshTokens, tokenStore, type ChatMessage, type ChatThread } from "./api";
import { useAuth } from "./auth";

/** События сервера по WebSocket. */
type ServerEvent =
  | { type: "hello"; user_id: number }
  | { type: "message"; message: ChatMessage; thread: ChatThread }
  | { type: "read"; thread: ChatThread }
  | { type: "pong" }
  | { type: "error"; error: { code: string; message: string } };

interface ChatSocketState {
  /** WebSocket подключён: сообщения приходят мгновенно. Иначе страницы опрашивают сервер. */
  connected: boolean;
  /** Отправить по WebSocket; false — сокета нет, нужно отправить через REST. */
  send: (payload: Record<string, unknown>) => boolean;
}

const ChatSocketContext = createContext<ChatSocketState>({
  connected: false,
  send: () => false,
});

export const CHATS = ["chats"];
export const CHAT_UNREAD = ["chat-unread"];
export const chatMessagesKey = (threadId: number) => ["chat-messages", threadId];

/** Добавить сообщение в кеш переписки (без дублей, по порядку id). */
export function mergeMessages(list: ChatMessage[] | undefined, incoming: ChatMessage[]): ChatMessage[] {
  const byId = new Map((list ?? []).map((m) => [m.id, m]));
  for (const m of incoming) byId.set(m.id, m);
  return [...byId.values()].sort((a, b) => a.id - b.id);
}

/**
 * Одно WebSocket-подключение на вкладку: новые сообщения сразу кладутся в кеш React Query,
 * счётчики непрочитанных обновляются. Обрыв — переподключение с паузой до 15 с.
 */
export function ChatSocketProvider({ children }: { children: ReactNode }) {
  const { isAuthenticated } = useAuth();
  const queryClient = useQueryClient();
  const [connected, setConnected] = useState(false);
  const socket = useRef<WebSocket | null>(null);

  useEffect(() => {
    if (!isAuthenticated) return;
    let stopped = false;
    let attempt = 0;
    let timer: ReturnType<typeof setTimeout> | undefined;
    let ping: ReturnType<typeof setInterval> | undefined;

    const onEvent = (event: ServerEvent) => {
      if (event.type === "message") {
        queryClient.setQueryData<ChatMessage[]>(chatMessagesKey(event.thread.id), (old) =>
          old ? mergeMessages(old, [event.message]) : old,
        );
        queryClient.setQueryData<ChatThread[]>(CHATS, (old) =>
          old ? [event.thread, ...old.filter((t) => t.id !== event.thread.id)] : old,
        );
        queryClient.invalidateQueries({ queryKey: CHAT_UNREAD });
        window.dispatchEvent(new CustomEvent("hb-chat-message", { detail: event }));
      } else if (event.type === "read") {
        queryClient.setQueryData<ChatThread[]>(CHATS, (old) =>
          old?.map((t) => (t.id === event.thread.id ? event.thread : t)),
        );
        queryClient.invalidateQueries({ queryKey: CHAT_UNREAD });
      }
    };

    const connect = async () => {
      const token = tokenStore.get()?.access_token;
      if (!token || stopped) return;
      const ws = new WebSocket(chatSocketUrl(token));
      socket.current = ws;
      ws.onopen = () => {
        attempt = 0;
        setConnected(true);
        ping = setInterval(() => ws.readyState === WebSocket.OPEN && ws.send('{"type":"ping"}'), 25_000);
      };
      ws.onmessage = (e) => {
        try {
          onEvent(JSON.parse(e.data as string) as ServerEvent);
        } catch {
          /* не JSON — пропускаем */
        }
      };
      ws.onclose = async (e) => {
        clearInterval(ping);
        setConnected(false);
        if (socket.current === ws) socket.current = null;
        if (stopped) return;
        // 4401 — токен истёк: обновляем и подключаемся снова.
        if (e.code === 4401 && !(await refreshTokens())) return;
        attempt += 1;
        timer = setTimeout(connect, Math.min(15_000, 1000 * 2 ** attempt));
      };
    };
    void connect();
    return () => {
      stopped = true;
      clearTimeout(timer);
      clearInterval(ping);
      socket.current?.close();
      socket.current = null;
      setConnected(false);
    };
  }, [isAuthenticated, queryClient]);

  const send = useCallback((payload: Record<string, unknown>) => {
    const ws = socket.current;
    if (!ws || ws.readyState !== WebSocket.OPEN) return false;
    ws.send(JSON.stringify(payload));
    return true;
  }, []);

  return <ChatSocketContext.Provider value={{ connected, send }}>{children}</ChatSocketContext.Provider>;
}

export const useChatSocket = () => useContext(ChatSocketContext);

/** Непрочитанные сообщения (бейдж в шапке). Без WebSocket — опрос раз в 20 с. */
export function useChatUnread() {
  const { isAuthenticated } = useAuth();
  const { connected } = useChatSocket();
  return useQuery({
    queryKey: CHAT_UNREAD,
    queryFn: ChatApi.unread,
    enabled: isAuthenticated,
    refetchInterval: connected ? 60_000 : 20_000,
    select: (d) => d.unread,
  });
}
