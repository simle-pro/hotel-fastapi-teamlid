"use client";

import { ActionIcon, Badge, Box, Group, Loader, SimpleGrid, Stack, Text, Tooltip, UnstyledButton } from "@mantine/core";
import { notifications } from "@mantine/notifications";
import {
  IconArrowLeft,
  IconArrowRight,
  IconPhotoEdit,
  IconPhotoPlus,
  IconReplace,
  IconStar,
  IconTrash,
} from "@tabler/icons-react";
import { useRef, useState, type DragEvent } from "react";

import { PhotoEditor, type PhotoSource } from "@/components/PhotoEditor";
import { errorMessage, HotelApi, mediaUrl } from "@/lib/api";
import { t } from "@/lib/i18n";

const ACCEPT = "image/jpeg,image/png,image/webp,image/heic,image/heif";
const MAX_INPUT_BYTES = 25 * 1024 * 1024;

/** Что сейчас открыто в редакторе: новое фото (index = null) или замена/правка фото index. */
interface EditJob {
  source: PhotoSource;
  index: number | null;
}

/**
 * Фото отеля: выбор файлов с диска (кнопкой или перетаскиванием), редактор перед загрузкой,
 * правка и замена уже добавленных, порядок (перетаскиванием или стрелками) и выбор обложки.
 * value — ссылки из hotel.photos; первая — обложка.
 */
export function PhotoGallery({
  value,
  onChange,
  max = 8,
  error,
}: {
  value: string[];
  onChange: (photos: string[]) => void;
  max?: number;
  error?: string;
}) {
  const fileInput = useRef<HTMLInputElement>(null);
  const replaceTarget = useRef<number | null>(null);
  const [queue, setQueue] = useState<EditJob[]>([]);
  const [total, setTotal] = useState(0);
  const [uploading, setUploading] = useState(false);
  const [dragFrom, setDragFrom] = useState<number | null>(null);
  const [dropHover, setDropHover] = useState(false);

  const job = queue[0] ?? null;
  const free = max - value.length;

  const enqueueFiles = (files: File[], index: number | null) => {
    const images = files.filter((f) => f.type.startsWith("image/") || /\.(heic|heif)$/i.test(f.name));
    const tooBig = images.filter((f) => f.size > MAX_INPUT_BYTES);
    if (tooBig.length) notifications.show({ color: "red", message: t("Файл больше 25 МБ — выберите фото поменьше") });
    let ok = images.filter((f) => f.size <= MAX_INPUT_BYTES);
    if (index === null && ok.length > free) {
      notifications.show({ color: "orange", message: t("Можно добавить ещё {0} фото (всего до {1})", free, max) });
      ok = ok.slice(0, Math.max(0, free));
    }
    if (!ok.length) return;
    const jobs = ok.map((source, i) => ({ source, index: index === null ? null : index + i }));
    setQueue((q) => [...q, ...jobs]);
    setTotal((t) => (queue.length ? t : 0) + jobs.length);
  };

  const nextJob = () => setQueue((q) => q.slice(1));

  const save = async (blob: Blob) => {
    if (!job) return;
    setUploading(true);
    try {
      const { url } = await HotelApi.uploadPhoto(blob);
      if (job.index === null) onChange([...value, url].slice(0, max));
      else onChange(value.map((u, i) => (i === job.index ? url : u)));
      nextJob();
    } catch (e) {
      notifications.show({ color: "red", message: errorMessage(e) });
    } finally {
      setUploading(false);
    }
  };

  const move = (from: number, to: number) => {
    if (to < 0 || to >= value.length || from === to) return;
    const next = [...value];
    const [item] = next.splice(from, 1);
    next.splice(to, 0, item);
    onChange(next);
  };

  const onDropFiles = (e: DragEvent) => {
    e.preventDefault();
    setDropHover(false);
    if (dragFrom !== null) return;
    enqueueFiles(Array.from(e.dataTransfer.files), null);
  };

  const done = total - queue.length + 1;

  return (
    <Stack gap={8}>
      <Group justify="space-between" align="baseline">
        <Text fw={500} fz={14}>
          
          {t("Фото отеля")}
        </Text>
        <Text c="dimmed" fz={13}>
          {value.length}  {t("из")} {max}  {t("· первое — обложка")}
        </Text>
      </Group>

      <Box
        onDragOver={(e) => {
          if (dragFrom === null && e.dataTransfer.types.includes("Files")) {
            e.preventDefault();
            setDropHover(true);
          }
        }}
        onDragLeave={() => setDropHover(false)}
        onDrop={onDropFiles}
        p={dropHover ? 6 : 0}
        style={{
          borderRadius: 22,
          outline: dropHover ? "2px dashed var(--mantine-color-ink-5)" : "none",
          transition: "padding .1s ease",
        }}
      >
        <SimpleGrid cols={{ base: 2, xs: 3 }} spacing={10}>
          {value.map((url, i) => (
            <Box
              key={`${url}-${i}`}
              className="photo-tile"
              draggable
              onDragStart={(e) => {
                setDragFrom(i);
                e.dataTransfer.effectAllowed = "move";
              }}
              onDragEnd={() => setDragFrom(null)}
              onDragOver={(e) => {
                if (dragFrom !== null) e.preventDefault();
              }}
              onDrop={(e) => {
                if (dragFrom === null) return;
                e.preventDefault();
                e.stopPropagation();
                move(dragFrom, i);
                setDragFrom(null);
              }}
              pos="relative"
              style={{
                aspectRatio: "16 / 10",
                borderRadius: 16,
                overflow: "hidden",
                background: "var(--hb-gray)",
                opacity: dragFrom === i ? 0.4 : 1,
                cursor: "grab",
              }}
            >
              {/* eslint-disable-next-line @next/next/no-img-element -- фото из сервиса или внешняя ссылка */}
              <img
                src={mediaUrl(url)}
                alt={t("Фото {0}", i + 1)}
                draggable={false}
                referrerPolicy="no-referrer"
                style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
              />
              {i === 0 && (
                <Badge
                  pos="absolute"
                  top={8}
                  left={8}
                  color="ink"
                  variant="filled"
                  size="sm"
                  leftSection={<IconStar size={10} />}
                >
                  
                  {t("Обложка")}
                </Badge>
              )}
              <Group
                className="photo-tile-actions"
                pos="absolute"
                left={6}
                right={6}
                bottom={6}
                justify="space-between"
                gap={4}
                wrap="nowrap"
              >
                <Group gap={4} wrap="nowrap">
                  <Tooltip label={t("Левее")}>
                    <ActionIcon
                      size="md"
                      radius="xl"
                      variant="white"
                      color="dark"
                      aria-label={t("Переместить левее")}
                      disabled={i === 0}
                      onClick={() => move(i, i - 1)}
                    >
                      <IconArrowLeft size={15} />
                    </ActionIcon>
                  </Tooltip>
                  <Tooltip label={t("Правее")}>
                    <ActionIcon
                      size="md"
                      radius="xl"
                      variant="white"
                      color="dark"
                      aria-label={t("Переместить правее")}
                      disabled={i === value.length - 1}
                      onClick={() => move(i, i + 1)}
                    >
                      <IconArrowRight size={15} />
                    </ActionIcon>
                  </Tooltip>
                </Group>
                <Group gap={4} wrap="nowrap">
                  {i > 0 && (
                    <Tooltip label={t("Сделать обложкой")}>
                      <ActionIcon
                        size="md"
                        radius="xl"
                        variant="white"
                        color="dark"
                        aria-label={t("Сделать обложкой")}
                        onClick={() => move(i, 0)}
                      >
                        <IconStar size={15} />
                      </ActionIcon>
                    </Tooltip>
                  )}
                  <Tooltip label={t("Редактировать")}>
                    <ActionIcon
                      size="md"
                      radius="xl"
                      variant="white"
                      color="dark"
                      aria-label={t("Редактировать фото")}
                      onClick={() => {
                        setQueue((q) => [...q, { source: mediaUrl(url)!, index: i }]);
                        setTotal(1);
                      }}
                    >
                      <IconPhotoEdit size={15} />
                    </ActionIcon>
                  </Tooltip>
                  <Tooltip label={t("Заменить файлом")}>
                    <ActionIcon
                      size="md"
                      radius="xl"
                      variant="white"
                      color="dark"
                      aria-label={t("Заменить фото")}
                      onClick={() => {
                        replaceTarget.current = i;
                        fileInput.current?.click();
                      }}
                    >
                      <IconReplace size={15} />
                    </ActionIcon>
                  </Tooltip>
                  <Tooltip label={t("Удалить")}>
                    <ActionIcon
                      size="md"
                      radius="xl"
                      variant="white"
                      color="red"
                      aria-label={t("Удалить фото")}
                      onClick={() => onChange(value.filter((_, j) => j !== i))}
                    >
                      <IconTrash size={15} />
                    </ActionIcon>
                  </Tooltip>
                </Group>
              </Group>
            </Box>
          ))}

          {free > 0 && (
            <UnstyledButton
              onClick={() => {
                replaceTarget.current = null;
                fileInput.current?.click();
              }}
              style={{
                aspectRatio: "16 / 10",
                borderRadius: 16,
                border: "2px dashed var(--mantine-color-gray-4)",
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
              }}
            >
              {uploading && job?.index === null ? (
                <Loader size="sm" color="ink" />
              ) : (
                <Stack gap={4} align="center">
                  <IconPhotoPlus size={26} stroke={1.6} />
                  <Text fz={13} fw={600}>
                    
                    {t("Добавить с диска")}
                  </Text>
                  <Text fz={11} c="dimmed">
                    
                    {t("или перетащите сюда")}
                  </Text>
                </Stack>
              )}
            </UnstyledButton>
          )}
        </SimpleGrid>
      </Box>
      {error && (
        <Text c="red" fz={13}>
          {error}
        </Text>
      )}

      <input
        ref={fileInput}
        type="file"
        accept={ACCEPT}
        multiple
        hidden
        onChange={(e) => {
          const files = Array.from(e.target.files ?? []);
          const target = replaceTarget.current;
          enqueueFiles(target === null ? files : files.slice(0, 1), target);
          e.target.value = "";
        }}
      />

      <PhotoEditor
        opened={!!job}
        source={job?.source ?? null}
        aspect={16 / 10}
        outputWidth={1600}
        title={job?.index === null ? t("Новое фото") : t("Редактировать фото")}
        counter={total > 1 ? t("{0} из {1}", done, total) : undefined}
        saving={uploading}
        onSave={save}
        onClose={nextJob}
      />
    </Stack>
  );
}
