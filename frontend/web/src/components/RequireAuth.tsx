"use client";

import { Center, Loader } from "@mantine/core";
import { usePathname, useRouter } from "next/navigation";
import { useEffect, type ReactNode } from "react";

import { tokenStore, type Role } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { t } from "@/lib/i18n";

export function RequireAuth({
  children,
  admin = false,
  roles,
}: {
  children: ReactNode;
  admin?: boolean;
  /** Разрешённые роли (например, ["manager", "admin"]). */
  roles?: Role[];
}) {
  const { user, isLoading } = useAuth();
  const router = useRouter();
  const pathname = usePathname();

  useEffect(() => {
    if (!isLoading && !user && !tokenStore.get()) {
      router.replace(`/login?next=${encodeURIComponent(pathname)}`);
    }
  }, [isLoading, user, router, pathname]);

  if (!user) {
    return (
      <Center py={96}>
        <Loader color="ink" />
      </Center>
    );
  }
  if (admin && user.role !== "admin") {
    return <Center py={96}>{t("Раздел доступен только администраторам")}</Center>;
  }
  if (roles && !roles.includes(user.role)) {
    return <Center py={96}>{t("Раздел доступен только менеджерам и администраторам")}</Center>;
  }
  return <>{children}</>;
}
