"use client";

import {
  ActionIcon,
  Box,
  Button,
  Group,
  Loader,
  Modal,
  SegmentedControl,
  Slider,
  Stack,
  Text,
  Tooltip,
} from "@mantine/core";
import { useElementSize } from "@mantine/hooks";
import {
  IconFlipVertical,
  IconRefresh,
  IconRotate2,
  IconRotateClockwise2,
  IconZoomIn,
  IconZoomOut,
} from "@tabler/icons-react";
import { useEffect, useRef, useState, type PointerEvent as ReactPointerEvent } from "react";
import { t } from "@/lib/i18n";

/** Что редактируем: новый файл с диска или уже загруженное фото (ссылка). */
export type PhotoSource = File | string;

export interface PhotoEditorProps {
  opened: boolean;
  source: PhotoSource | null;
  /** Ширина / высота кадра: 16/10 — фото отеля, 1 — аватар. */
  aspect: number;
  /** Размер готового файла в пикселях (ширина). */
  outputWidth: number;
  /** Круглая маска (для аватара). */
  round?: boolean;
  title?: string;
  /** Подпись вида «Фото 2 из 3», когда выбрано несколько файлов. */
  counter?: string;
  saving?: boolean;
  onSave: (file: Blob) => void;
  onClose: () => void;
}

interface Adjust {
  brightness: number;
  contrast: number;
  saturation: number;
}

const NO_ADJUST: Adjust = { brightness: 100, contrast: 100, saturation: 100 };

const PRESETS: { value: string; label: string; adjust: Adjust }[] = [
  { value: "none", label: "Оригинал", adjust: NO_ADJUST },
  { value: "bright", label: "Светлее", adjust: { brightness: 115, contrast: 105, saturation: 105 } },
  { value: "vivid", label: "Сочно", adjust: { brightness: 103, contrast: 115, saturation: 135 } },
  { value: "soft", label: "Мягко", adjust: { brightness: 108, contrast: 90, saturation: 90 } },
  { value: "bw", label: "Ч/Б", adjust: { brightness: 105, contrast: 115, saturation: 0 } },
];

const MAX_ZOOM = 4;

function loadImage(source: PhotoSource): Promise<{ img: HTMLImageElement; revoke?: () => void }> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    let objectUrl: string | undefined;
    if (typeof source === "string") {
      // Свои фото идут через тот же /api — canvas не «загрязняется».
      img.crossOrigin = "anonymous";
      img.src = source;
    } else {
      objectUrl = URL.createObjectURL(source);
      img.src = objectUrl;
    }
    img.onload = () => resolve({ img, revoke: objectUrl ? () => URL.revokeObjectURL(objectUrl) : undefined });
    img.onerror = () => {
      if (objectUrl) URL.revokeObjectURL(objectUrl);
      reject(new Error("load"));
    };
  });
}

/** Яркость → контраст → насыщенность, как CSS filter в превью (работает во всех браузерах). */
function applyAdjust(ctx: CanvasRenderingContext2D, width: number, height: number, a: Adjust) {
  if (a.brightness === 100 && a.contrast === 100 && a.saturation === 100) return;
  const image = ctx.getImageData(0, 0, width, height);
  const d = image.data;
  const b = a.brightness / 100;
  const c = a.contrast / 100;
  const s = a.saturation / 100;
  for (let i = 0; i < d.length; i += 4) {
    let r = d[i] * b;
    let g = d[i + 1] * b;
    let bl = d[i + 2] * b;
    r = (r - 127.5) * c + 127.5;
    g = (g - 127.5) * c + 127.5;
    bl = (bl - 127.5) * c + 127.5;
    const lum = 0.2126 * r + 0.7152 * g + 0.0722 * bl;
    d[i] = lum + (r - lum) * s;
    d[i + 1] = lum + (g - lum) * s;
    d[i + 2] = lum + (bl - lum) * s;
  }
  ctx.putImageData(image, 0, 0);
}

/**
 * Редактор фото перед загрузкой: кадрирование перетаскиванием, масштаб, поворот, отражение
 * и цвет (яркость, контраст, насыщенность, готовые фильтры). На сервер уходит уже готовый JPEG.
 */
const fileIds = new WeakMap<File, number>();
let nextFileId = 1;

/** Ключ источника: новый файл или новая ссылка — редактор открывается «с нуля». */
function sourceKey(source: PhotoSource): string {
  if (typeof source === "string") return source;
  if (!fileIds.has(source)) fileIds.set(source, nextFileId++);
  return `file-${fileIds.get(source)}`;
}

export function PhotoEditor({
  opened,
  source,
  title = t("Редактор фото"),
  counter,
  round = false,
  onClose,
  ...rest
}: PhotoEditorProps) {
  return (
    <Modal
      opened={opened}
      onClose={onClose}
      title={
        <Group gap={10}>
          <Text fw={700} fz={18}>
            {title}
          </Text>
          {counter && (
            <Text c="dimmed" fz={14}>
              {counter}
            </Text>
          )}
        </Group>
      }
      size={round ? "md" : "lg"}
      radius="lg"
      centered
    >
      {opened && source && (
        <EditorBody key={sourceKey(source)} source={source} round={round} onClose={onClose} {...rest} />
      )}
    </Modal>
  );
}

function EditorBody({
  source,
  aspect,
  outputWidth,
  round = false,
  saving = false,
  onSave,
  onClose,
}: Omit<PhotoEditorProps, "opened" | "title" | "counter" | "source"> & { source: PhotoSource }) {
  const { ref: frameRef, width: frameW } = useElementSize();
  const frameH = frameW / aspect;
  const [img, setImg] = useState<HTMLImageElement | null>(null);
  const [preview, setPreview] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [zoom, setZoom] = useState(1);
  const [rotation, setRotation] = useState(0); // градусы, кратно 90
  const [flipped, setFlipped] = useState(false);
  // Сдвиг центра фото относительно центра кадра — в долях ширины/высоты кадра.
  const [offset, setOffset] = useState({ x: 0, y: 0 });
  const [adjust, setAdjust] = useState<Adjust>(NO_ADJUST);
  const [preset, setPreset] = useState("none");
  const [exporting, setExporting] = useState(false);
  const drag = useRef<{ x: number; y: number; ox: number; oy: number } | null>(null);
  const [dragging, setDragging] = useState(false);

  const reset = () => {
    setZoom(1);
    setRotation(0);
    setFlipped(false);
    setOffset({ x: 0, y: 0 });
    setAdjust(NO_ADJUST);
    setPreset("none");
  };

  useEffect(() => {
    let cancelled = false;
    let revoke: (() => void) | undefined;
    loadImage(source)
      .then((r) => {
        revoke = r.revoke;
        if (cancelled) return revoke?.();
        setImg(r.img);
        setPreview(r.img.src);
      })
      .catch(() => {
        if (!cancelled) setError(t("Не удалось открыть файл. Подойдут фото JPEG, PNG или WebP."));
      });
    return () => {
      cancelled = true;
      revoke?.();
    };
  }, [source]);

  // Размер фото после поворота и масштаб «заполнить кадр».
  const turned = rotation % 180 !== 0;
  const natW = img?.naturalWidth ?? 1;
  const natH = img?.naturalHeight ?? 1;
  const rw = turned ? natH : natW;
  const rh = turned ? natW : natH;
  const cover = (fw: number, fh: number) => Math.max(fw / rw, fh / rh);

  /** Ограничиваем сдвиг, чтобы фото всегда закрывало кадр целиком. */
  const clamp = (o: { x: number; y: number }, z = zoom) => {
    const s = cover(1, 1 / aspect) * z; // в единицах ширины кадра = 1
    const maxX = Math.max(0, (rw * s - 1) / 2);
    const maxY = Math.max(0, (rh * s - 1 / aspect) / 2) * aspect;
    return { x: Math.min(maxX, Math.max(-maxX, o.x)), y: Math.min(maxY, Math.max(-maxY, o.y)) };
  };

  const setZoomClamped = (z: number) => {
    const next = Math.min(MAX_ZOOM, Math.max(1, z));
    setZoom(next);
    setOffset((o) => clamp(o, next));
  };

  const rotate = (dir: 1 | -1) => {
    setRotation((r) => (r + dir * 90 + 360) % 360);
    setOffset({ x: 0, y: 0 });
  };

  const onPointerDown = (e: ReactPointerEvent<HTMLDivElement>) => {
    e.currentTarget.setPointerCapture(e.pointerId);
    drag.current = { x: e.clientX, y: e.clientY, ox: offset.x, oy: offset.y };
    setDragging(true);
  };
  const onPointerMove = (e: ReactPointerEvent<HTMLDivElement>) => {
    if (!drag.current || !frameW) return;
    const dx = (e.clientX - drag.current.x) / frameW;
    const dy = (e.clientY - drag.current.y) / frameH;
    setOffset(clamp({ x: drag.current.ox + dx, y: drag.current.oy + dy }));
  };
  const onPointerUp = () => {
    drag.current = null;
    setDragging(false);
  };

  const exportPhoto = async () => {
    if (!img) return;
    setExporting(true);
    try {
      const outW = outputWidth;
      const outH = Math.round(outputWidth / aspect);
      const canvas = document.createElement("canvas");
      canvas.width = outW;
      canvas.height = outH;
      const ctx = canvas.getContext("2d");
      if (!ctx) throw new Error("canvas");
      ctx.fillStyle = "#fff";
      ctx.fillRect(0, 0, outW, outH);
      const s = cover(outW, outH) * zoom;
      ctx.translate(outW / 2 + offset.x * outW, outH / 2 + offset.y * outH);
      ctx.rotate((rotation * Math.PI) / 180);
      ctx.scale(flipped ? -s : s, s);
      ctx.imageSmoothingQuality = "high";
      ctx.drawImage(img, -natW / 2, -natH / 2);
      ctx.setTransform(1, 0, 0, 1, 0, 0);
      applyAdjust(ctx, outW, outH, adjust);
      const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, "image/jpeg", 0.88));
      if (!blob) throw new Error("blob");
      onSave(blob);
    } catch {
      setError(t("Это фото открыто по внешней ссылке — его нельзя изменить. Замените его файлом с диска."));
    } finally {
      setExporting(false);
    }
  };

  const scale = frameW ? cover(frameW, frameH) * zoom : 0;
  const cssFilter = `brightness(${adjust.brightness}%) contrast(${adjust.contrast}%) saturate(${adjust.saturation}%)`;

  return (
    <Stack gap={16}>
      <Box
        ref={frameRef}
        pos="relative"
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerUp={onPointerUp}
        onPointerCancel={onPointerUp}
        onWheel={(e) => setZoomClamped(zoom - e.deltaY * 0.0015)}
        style={{
          aspectRatio: String(aspect),
          borderRadius: 20,
          overflow: "hidden",
          background: "repeating-conic-gradient(#eee 0 25%, #f8f8f8 0 50%) 0 0 / 20px 20px",
          cursor: img ? "grab" : "default",
          touchAction: "none",
          userSelect: "none",
        }}
      >
        {img && preview && frameW > 0 && (
          // eslint-disable-next-line @next/next/no-img-element -- превью из файла/blob, next/image не нужен
          <img
            src={preview}
            alt=""
            draggable={false}
            style={{
              position: "absolute",
              left: "50%",
              top: "50%",
              width: natW * scale,
              height: natH * scale,
              maxWidth: "none",
              transform: `translate(-50%, -50%) translate(${offset.x * frameW}px, ${offset.y * frameH}px) rotate(${rotation}deg) scaleX(${flipped ? -1 : 1})`,
              filter: cssFilter,
              pointerEvents: "none",
            }}
          />
        )}
        {round && img && (
          <Box
            pos="absolute"
            inset={0}
            style={{ pointerEvents: "none", boxShadow: "0 0 0 999px rgba(0,0,0,0.45)", borderRadius: "50%" }}
          />
        )}
        {!img && !error && (
          <Group pos="absolute" inset={0} justify="center">
            <Loader color="ink" />
          </Group>
        )}
        {img && (
          <Box
            pos="absolute"
            inset={0}
            style={{
              pointerEvents: "none",
              backgroundImage:
                "linear-gradient(rgba(255,255,255,.35) 1px, transparent 1px), linear-gradient(90deg, rgba(255,255,255,.35) 1px, transparent 1px)",
              backgroundSize: "33.333% 33.333%",
              backgroundPosition: "-1px -1px",
              opacity: dragging ? 1 : 0.6,
            }}
          />
        )}
      </Box>

      {error && (
        <Text c="red" fz={14}>
          {error}
        </Text>
      )}

      <Group justify="space-between" wrap="nowrap" gap={12}>
        <Group gap={8} wrap="nowrap" style={{ flex: 1 }}>
          <ActionIcon
            variant="subtle"
            color="ink"
            radius="xl"
            aria-label={t("Уменьшить")}
            onClick={() => setZoomClamped(zoom - 0.25)}
          >
            <IconZoomOut size={18} />
          </ActionIcon>
          <Slider
            style={{ flex: 1 }}
            color="ink"
            min={1}
            max={MAX_ZOOM}
            step={0.01}
            value={zoom}
            onChange={setZoomClamped}
            label={(v) => `${Math.round(v * 100)}%`}
            aria-label={t("Масштаб")}
          />
          <ActionIcon
            variant="subtle"
            color="ink"
            radius="xl"
            aria-label={t("Увеличить")}
            onClick={() => setZoomClamped(zoom + 0.25)}
          >
            <IconZoomIn size={18} />
          </ActionIcon>
        </Group>
        <Group gap={4} wrap="nowrap">
          <Tooltip label={t("Повернуть влево")}>
            <ActionIcon
              variant="light"
              color="ink"
              radius="xl"
              size="lg"
              aria-label={t("Повернуть влево")}
              onClick={() => rotate(-1)}
            >
              <IconRotate2 size={18} />
            </ActionIcon>
          </Tooltip>
          <Tooltip label={t("Повернуть вправо")}>
            <ActionIcon
              variant="light"
              color="ink"
              radius="xl"
              size="lg"
              aria-label={t("Повернуть вправо")}
              onClick={() => rotate(1)}
            >
              <IconRotateClockwise2 size={18} />
            </ActionIcon>
          </Tooltip>
          <Tooltip label={t("Отразить")}>
            <ActionIcon
              variant="light"
              color="ink"
              radius="xl"
              size="lg"
              aria-label={t("Отразить")}
              onClick={() => setFlipped((f) => !f)}
            >
              <IconFlipVertical size={18} style={{ transform: "rotate(90deg)" }} />
            </ActionIcon>
          </Tooltip>
          <Tooltip label={t("Сбросить всё")}>
            <ActionIcon variant="light" color="ink" radius="xl" size="lg" aria-label={t("Сбросить")} onClick={reset}>
              <IconRefresh size={18} />
            </ActionIcon>
          </Tooltip>
        </Group>
      </Group>

      <SegmentedControl
        fullWidth
        radius="xl"
        value={preset}
        onChange={(v) => {
          setPreset(v);
          setAdjust(PRESETS.find((p) => p.value === v)?.adjust ?? NO_ADJUST);
        }}
        data={PRESETS.map((p) => ({ value: p.value, label: t(p.label) }))}
      />

      <Stack gap={8}>
        {(
          [
            ["brightness", t("Яркость")],
            ["contrast", t("Контраст")],
            ["saturation", t("Насыщенность")],
          ] as const
        ).map(([key, label]) => (
          <Group key={key} gap={12} wrap="nowrap">
            <Text fz={14} w={110}>
              {label}
            </Text>
            <Slider
              style={{ flex: 1 }}
              color="ink"
              min={key === "saturation" ? 0 : 50}
              max={key === "saturation" ? 200 : 150}
              value={adjust[key]}
              onChange={(v) => {
                setPreset("");
                setAdjust((a) => ({ ...a, [key]: v }));
              }}
              label={(v) => `${v}%`}
              aria-label={label}
            />
          </Group>
        ))}
      </Stack>

      <Text c="dimmed" fz={13}>
        
        {t("Перетащите фото, чтобы выбрать кадр. Колесо мыши — масштаб.")}
      </Text>

      <Group justify="flex-end" gap={8}>
        <Button variant="subtle" color="ink" onClick={onClose}>
          
          {t("Отмена")}
        </Button>
        <Button onClick={exportPhoto} loading={exporting || saving} disabled={!img}>
          
          {t("Сохранить фото")}
        </Button>
      </Group>
    </Stack>
  );
}
