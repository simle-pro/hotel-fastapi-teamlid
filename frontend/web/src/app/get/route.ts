import { existsSync, readFileSync } from "node:fs";
import path from "node:path";

import type { Manifest } from "@/lib/downloads";

const DOWNLOADS = path.join(process.cwd(), "public", "downloads");

/** Имя файла нужного вида из manifest.json, если файл действительно лежит в public/downloads. */
function builtFile(kind: "apk" | "ipa"): string | null {
  try {
    const manifest = JSON.parse(readFileSync(path.join(DOWNLOADS, "manifest.json"), "utf-8")) as Manifest;
    const name = manifest.files[kind]?.file;
    return name && existsSync(path.join(DOWNLOADS, name)) ? name : null;
  } catch {
    return null;
  }
}

/**
 * Ссылка из QR-кода на странице /download: iPhone и iPad получают IPA, Android — APK,
 * остальные (и телефоны, для которых сборки нет) попадают на страницу скачивания.
 */
export async function GET(request: Request) {
  const ua = request.headers.get("user-agent") ?? "";
  const kind = /iPhone|iPad|iPod/i.test(ua) ? "ipa" : /Android/i.test(ua) ? "apk" : null;
  const file = kind ? builtFile(kind) : null;
  const location = file ? `/downloads/${encodeURIComponent(file)}` : "/download";
  // Относительный адрес: так редирект работает и с IP в локальной сети, и за прокси.
  return new Response(null, { status: 302, headers: { Location: location, "Cache-Control": "no-store" } });
}
