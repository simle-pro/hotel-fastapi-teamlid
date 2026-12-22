import { t } from "@/lib/i18n";

/** Описание собранных файлов: его пишет scripts/build_mobile.sh в public/downloads/manifest.json. */
export interface DownloadFile {
  file: string;
  size: number;
}

export interface Manifest {
  version: string;
  built_at: string;
  api_base: string;
  files: Partial<Record<"apk" | "aab" | "ipa", DownloadFile>>;
}

export async function loadManifest(): Promise<Manifest | null> {
  const res = await fetch("/downloads/manifest.json", { cache: "no-store" });
  return res.ok ? ((await res.json()) as Manifest) : null;
}

export const mb = (bytes: number) => t("{0} МБ", Math.round(bytes / 1024 / 1024));
