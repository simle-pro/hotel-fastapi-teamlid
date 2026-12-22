"use client";

import { ActionIcon, Avatar, Box, Menu } from "@mantine/core";
import { notifications } from "@mantine/notifications";
import { IconCamera, IconPhotoEdit, IconPhotoUp, IconTrash } from "@tabler/icons-react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { useRef, useState } from "react";

import { PhotoEditor, type PhotoSource } from "@/components/PhotoEditor";
import { errorMessage, mediaUrl, UserApi, type User } from "@/lib/api";
import { t } from "@/lib/i18n";

/** Аватар профиля: выбор фото с диска, редактор (круглый кадр), правка текущего и удаление. */
export function AvatarPicker({ user, size = 112 }: { user: User; size?: number }) {
  const queryClient = useQueryClient();
  const input = useRef<HTMLInputElement>(null);
  const [source, setSource] = useState<PhotoSource | null>(null);
  const photo = mediaUrl(user.avatar_url);

  const done = (message: string) => {
    notifications.show({ color: "green", message });
    queryClient.invalidateQueries({ queryKey: ["me"] });
  };
  const upload = useMutation({
    mutationFn: UserApi.uploadAvatar,
    onSuccess: () => {
      setSource(null);
      done(t("Фото профиля обновлено"));
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });
  const remove = useMutation({
    mutationFn: UserApi.deleteAvatar,
    onSuccess: () => done(t("Фото профиля удалено")),
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  return (
    <Box pos="relative" w={size} h={size} style={{ flexShrink: 0 }}>
      <Avatar
        src={photo}
        size={size}
        radius={size / 2}
        fz={size * 0.4}
        style={{ border: "4px solid #ffffff", boxShadow: "0 8px 24px rgba(120,90,0,0.18)" }}
        styles={{ placeholder: { background: "#21201F", color: "#FFDD2D", fontWeight: 800 } }}
      >
        {(user.first_name?.[0] ?? user.email[0]).toUpperCase()}
      </Avatar>
      <Menu position="bottom-start" radius="lg" shadow="md" width={230}>
        <Menu.Target>
          <ActionIcon
            pos="absolute"
            right={2}
            bottom={2}
            size={38}
            radius="xl"
            loading={upload.isPending || remove.isPending}
            aria-label={t("Изменить фото профиля")}
            style={{ background: "#21201F", color: "#FFDD2D", border: "3px solid #ffffff" }}
          >
            <IconCamera size={18} />
          </ActionIcon>
        </Menu.Target>
        <Menu.Dropdown>
          <Menu.Item leftSection={<IconPhotoUp size={18} />} onClick={() => input.current?.click()}>
            {photo ? t("Загрузить новое фото") : t("Загрузить фото с диска")}
          </Menu.Item>
          {photo && (
            <>
              <Menu.Item leftSection={<IconPhotoEdit size={18} />} onClick={() => setSource(photo)}>
                
                {t("Редактировать текущее")}
              </Menu.Item>
              <Menu.Item color="red" leftSection={<IconTrash size={18} />} onClick={() => remove.mutate()}>
                
                {t("Удалить фото")}
              </Menu.Item>
            </>
          )}
        </Menu.Dropdown>
      </Menu>
      <input
        ref={input}
        type="file"
        accept="image/jpeg,image/png,image/webp,image/heic,image/heif"
        hidden
        onChange={(e) => {
          const file = e.target.files?.[0];
          if (file) setSource(file);
          e.target.value = "";
        }}
      />
      <PhotoEditor
        opened={!!source}
        source={source}
        aspect={1}
        outputWidth={512}
        round
        title={t("Фото профиля")}
        saving={upload.isPending}
        onSave={(blob) => upload.mutate(blob)}
        onClose={() => setSource(null)}
      />
    </Box>
  );
}
