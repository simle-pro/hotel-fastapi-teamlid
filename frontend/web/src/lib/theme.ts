import { createTheme, virtualColor, type MantineColorsTuple } from "@mantine/core";

// Фирменный жёлтый в духе Яндекс Еды: #FFDD2D — основной, текст на нём чёрный.
const brand: MantineColorsTuple = [
  "#FFFBE0",
  "#FFF6C2",
  "#FFEF94",
  "#FFE761",
  "#FFE13A",
  "#FFDD2D",
  "#F5D000",
  "#D9B800",
  "#B89C00",
  "#967F00",
];

/** Тёплый серый для светлой темы: 0 — фон, 9 — почти чёрный текст. */
const inkLight: MantineColorsTuple = [
  "#F5F4F2",
  "#EBEAE7",
  "#D6D4D0",
  "#B8B5B0",
  "#8C8984",
  "#6B6863",
  "#4D4A46",
  "#33312E",
  "#21201F",
  "#121212",
];

/** Он же для тёмной темы: шкала перевёрнута, поэтому `c="ink.8"` — всегда «основной текст». */
const inkDark: MantineColorsTuple = [
  "#242321",
  "#2C2B29",
  "#3A3836",
  "#55524E",
  "#7C7975",
  "#A5A29E",
  "#C4C1BD",
  "#DDDAD6",
  "#EEECE9",
  "#FAF9F7",
];

/** Фоны и поверхности тёмной темы Mantine (тёплые, в тон бренду). 7 — фон страницы. */
const dark: MantineColorsTuple = [
  "#EEECE9",
  "#C4C1BD",
  "#A5A29E",
  "#7C7975",
  "#4A4845",
  "#363432",
  "#2A2927",
  "#1A1918",
  "#141312",
  "#0E0D0C",
];

export const theme = createTheme({
  primaryColor: "brand",
  primaryShade: 5,
  colors: {
    brand,
    inkLight,
    inkDark,
    dark,
    ink: virtualColor({ name: "ink", light: "inkLight", dark: "inkDark" }),
  },
  autoContrast: true,
  luminanceThreshold: 0.4,
  black: "#21201F",
  fontFamily: "var(--font-onest), system-ui, -apple-system, Segoe UI, Roboto, sans-serif",
  headings: {
    fontFamily: "var(--font-onest), system-ui, sans-serif",
    fontWeight: "800",
    sizes: {
      h1: { fontSize: "2.5rem", lineHeight: "1.1" },
      h2: { fontSize: "1.875rem", lineHeight: "1.15" },
      h3: { fontSize: "1.375rem", lineHeight: "1.2" },
    },
  },
  defaultRadius: "lg",
  radius: { xs: "8px", sm: "12px", md: "16px", lg: "20px", xl: "28px" },
  components: {
    Button: { defaultProps: { radius: "md", fw: 600 } },
    TextInput: { defaultProps: { radius: "md", size: "md", variant: "filled" } },
    PasswordInput: { defaultProps: { radius: "md", size: "md", variant: "filled" } },
    NumberInput: { defaultProps: { radius: "md", size: "md", variant: "filled" } },
    Select: { defaultProps: { radius: "md", size: "md", variant: "filled" } },
    Textarea: { defaultProps: { radius: "md", size: "md", variant: "filled" } },
    Modal: { defaultProps: { radius: "xl", centered: true, overlayProps: { blur: 2 } } },
    Card: { defaultProps: { radius: "xl" } },
    Badge: { defaultProps: { radius: "xl", variant: "light" } },
  },
});
