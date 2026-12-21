import Image from "next/image";
import type { CSSProperties } from "react";

/** Рамка телефона со скриншотом приложения (кадры лежат в public/app-screens, 660×1434). */
export function PhoneFrame({
  src,
  alt,
  width = 232,
  style,
  className,
}: {
  src: string;
  alt: string;
  width?: number;
  style?: CSSProperties;
  className?: string;
}) {
  return (
    <div className={`phone-frame ${className ?? ""}`} style={{ width, ...style }}>
      <Image src={src} alt={alt} width={660} height={1434} sizes={`${width}px`} />
    </div>
  );
}
