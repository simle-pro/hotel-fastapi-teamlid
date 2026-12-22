"use client";

import {
  ActionIcon,
  Badge,
  Button,
  Checkbox,
  Group,
  Modal,
  NumberInput,
  Paper,
  Skeleton,
  Stack,
  Switch,
  Text,
  Textarea,
  TextInput,
  Tooltip,
} from "@mantine/core";
import { DatePickerInput } from "@mantine/dates";
import { notifications } from "@mantine/notifications";
import { IconEye, IconEyeOff, IconPencil, IconPlus, IconTicket, IconTrash } from "@tabler/icons-react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";

import { EmptyState, ErrorState } from "@/components/States";
import { errorMessage, PromoApi, type PromoCode, type PromoInput } from "@/lib/api";
import { humanDateYear } from "@/lib/format";
import { t } from "@/lib/i18n";

const PROMOS = ["promo-codes"];
const EMPTY: PromoInput = {
  code: "",
  percent: 10,
  description: "",
  is_public: false,
  active: true,
  valid_until: null,
  max_uses: null,
};

function PromoForm({ initial, onClose }: { initial: PromoCode | null; onClose: () => void }) {
  const queryClient = useQueryClient();
  const [form, setForm] = useState<PromoInput>(initial ?? EMPTY);
  const set = <K extends keyof PromoInput>(key: K, value: PromoInput[K]) => setForm((f) => ({ ...f, [key]: value }));

  const save = useMutation({
    mutationFn: () => {
      const data = { ...form, description: form.description?.trim() || null };
      return initial ? PromoApi.update(initial.id, data) : PromoApi.create(data);
    },
    onSuccess: (p) => {
      queryClient.invalidateQueries({ queryKey: PROMOS });
      queryClient.invalidateQueries({ queryKey: ["promo-public"] });
      notifications.show({ color: "green", message: t("Промокод {0} сохранён", p.code) });
      onClose();
    },
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });

  return (
    <Stack gap={14}>
      <TextInput
        label={t("Код")}
        description={t("Латиница и цифры, 3–20 символов")}
        placeholder="SUMMER25"
        value={form.code}
        onChange={(e) => set("code", e.currentTarget.value.toUpperCase().replace(/\s/g, ""))}
        leftSection={<IconTicket size={18} />}
        required
      />
      <Group grow align="flex-start">
        <NumberInput
          label={t("Скидка, %")}
          min={1}
          max={90}
          value={form.percent}
          onChange={(v) => set("percent", Number(v) || 1)}
          required
        />
        <NumberInput
          label={t("Лимит применений")}
          placeholder={t("Без лимита")}
          min={1}
          value={form.max_uses ?? ""}
          onChange={(v) => set("max_uses", v === "" ? null : Number(v))}
        />
      </Group>
      <DatePickerInput
        label={t("Действует до")}
        placeholder={t("Без срока")}
        clearable
        value={form.valid_until}
        onChange={(v) => set("valid_until", v)}
        valueFormat="D MMM YYYY"
      />
      <Textarea
        label={t("Описание")}
        placeholder={t("Например: скидка на первую поездку")}
        autosize
        minRows={2}
        maxLength={200}
        value={form.description ?? ""}
        onChange={(e) => set("description", e.currentTarget.value)}
      />
      <Paper p={14} radius={18} bg="var(--hb-selected)">
        <Checkbox
          size="md"
          color="ink"
          checked={form.is_public}
          onChange={(e) => set("is_public", e.currentTarget.checked)}
          label={<Text fw={700}>{t("Показать промокод всем")}</Text>}
          description={t("Код появится на главной странице сайта и в приложении. Без галочки он тоже работает, но знают его только те, кому вы его дали.")}
        />
      </Paper>
      <Switch
        label={t("Активен")}
        checked={form.active}
        onChange={(e) => set("active", e.currentTarget.checked)}
        color="green"
      />
      <Group justify="flex-end" mt={4}>
        <Button variant="subtle" color="ink" c="ink.8" onClick={onClose}>
          
          {t("Отмена")}
        </Button>
        <Button onClick={() => save.mutate()} loading={save.isPending} disabled={form.code.length < 3}>
          {initial ? t("Сохранить") : t("Создать")}
        </Button>
      </Group>
    </Stack>
  );
}

function PromoRow({ promo, onEdit }: { promo: PromoCode; onEdit: () => void }) {
  const queryClient = useQueryClient();
  const refresh = () => {
    queryClient.invalidateQueries({ queryKey: PROMOS });
    queryClient.invalidateQueries({ queryKey: ["promo-public"] });
  };
  const toggle = useMutation({
    mutationFn: (data: Partial<PromoInput>) => PromoApi.update(promo.id, data),
    onSuccess: refresh,
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });
  const remove = useMutation({
    mutationFn: () => PromoApi.remove(promo.id),
    onSuccess: refresh,
    onError: (e) => notifications.show({ color: "red", message: errorMessage(e) }),
  });
  const expired = !!promo.valid_until && new Date(promo.valid_until) < new Date(new Date().toDateString());
  const exhausted = promo.max_uses !== null && promo.uses >= promo.max_uses;

  return (
    <Paper p={16} radius={24} bg="var(--hb-gray)" style={{ opacity: promo.active ? 1 : 0.6 }}>
      <Group justify="space-between" wrap="nowrap" align="flex-start">
        <Group gap={14} wrap="nowrap" style={{ minWidth: 0 }}>
          <Paper
            radius={16}
            px={14}
            py={10}
            className="brand-hero"
            style={{ flexShrink: 0, textAlign: "center", minWidth: 76 }}
          >
            <Text fw={900} fz={22} c="#21201F" lh={1}>
              −{promo.percent}%
            </Text>
          </Paper>
          <Stack gap={4} style={{ minWidth: 0 }}>
            <Group gap={8}>
              <Text fw={800} fz={18} ff="monospace">
                {promo.code}
              </Text>
              {promo.is_public ? (
                <Badge color="brand" c="ink.9" leftSection={<IconEye size={12} />}>
                  
                  {t("Виден всем")}
                </Badge>
              ) : (
                <Badge color="gray" variant="light" leftSection={<IconEyeOff size={12} />}>
                  
                  {t("Скрытый")}
                </Badge>
              )}
              {!promo.active && <Badge color="gray">{t("Выключен")}</Badge>}
              {expired && <Badge color="red" variant="light">{t("Истёк")}</Badge>}
              {exhausted && <Badge color="red" variant="light">{t("Лимит исчерпан")}</Badge>}
            </Group>
            {promo.description && (
              <Text c="ink.7" fz={14} lineClamp={2}>
                {promo.description}
              </Text>
            )}
            <Text c="dimmed" fz={13}>
              
              {t("Применён")} {promo.uses}
              {promo.max_uses !== null ? t(" из {0}", promo.max_uses) : ""}  {t("раз")}
              {promo.valid_until ? t(" · до {0}", humanDateYear(promo.valid_until)) : t(" · без срока")}
            </Text>
          </Stack>
        </Group>
        <Group gap={4} wrap="nowrap">
          <Tooltip label={promo.is_public ? t("Скрыть с сайта и из приложения") : t("Показать всем")}>
            <ActionIcon
              variant="subtle"
              color="ink"
              size={36}
              radius="xl"
              loading={toggle.isPending}
              onClick={() => toggle.mutate({ is_public: !promo.is_public })}
              aria-label={promo.is_public ? t("Скрыть промокод") : t("Показать промокод всем")}
            >
              {promo.is_public ? <IconEyeOff size={18} /> : <IconEye size={18} />}
            </ActionIcon>
          </Tooltip>
          <Tooltip label={t("Изменить")}>
            <ActionIcon variant="subtle" color="ink" size={36} radius="xl" onClick={onEdit} aria-label={t("Изменить")}>
              <IconPencil size={18} />
            </ActionIcon>
          </Tooltip>
          <Tooltip label={t("Удалить")}>
            <ActionIcon
              variant="subtle"
              color="red"
              size={36}
              radius="xl"
              loading={remove.isPending}
              onClick={() => remove.mutate()}
              aria-label={t("Удалить промокод")}
            >
              <IconTrash size={18} />
            </ActionIcon>
          </Tooltip>
        </Group>
      </Group>
    </Paper>
  );
}

/** Админка → «Промокоды»: создание, скидка, срок, лимит и галочка «показать всем». */
export function PromoCodesPanel() {
  const promos = useQuery({ queryKey: PROMOS, queryFn: PromoApi.list });
  const [editing, setEditing] = useState<PromoCode | "new" | null>(null);

  return (
    <Stack gap={12}>
      <Group justify="space-between">
        <Text c="dimmed" maw={560}>
          
          {t("Скидка по промокоду складывается со скидкой за уровень бонусов гостя, но вместе не больше 50%.")}
        </Text>
        <Button leftSection={<IconPlus size={18} />} onClick={() => setEditing("new")}>
          
          {t("Новый промокод")}
        </Button>
      </Group>
      {promos.isPending && [1, 2].map((i) => <Skeleton key={i} h={92} radius={24} />)}
      {promos.isError && <ErrorState error={promos.error} onRetry={() => promos.refetch()} />}
      {promos.data?.length === 0 && (
        <EmptyState
          icon={<IconTicket size={32} />}
          title={t("Промокодов пока нет")}
          text={t("Создайте первый: например WELCOME10 на 10% и отметьте «Показать всем».")}
        />
      )}
      {promos.data?.map((p) => <PromoRow key={p.id} promo={p} onEdit={() => setEditing(p)} />)}
      <Modal
        opened={editing !== null}
        onClose={() => setEditing(null)}
        title={<Text fw={800} fz={20}>{editing === "new" ? t("Новый промокод") : t("Промокод")}</Text>}
        radius={28}
      >
        {editing !== null && (
          <PromoForm
            key={editing === "new" ? "new" : editing.id}
            initial={editing === "new" ? null : editing}
            onClose={() => setEditing(null)}
          />
        )}
      </Modal>
    </Stack>
  );
}
