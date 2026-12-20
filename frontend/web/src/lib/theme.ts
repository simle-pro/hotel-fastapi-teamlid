import { createTheme, type MantineColorsTuple } from "@mantine/core";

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

const ink: MantineColorsTuple = [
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

export const theme = createTheme({
  primaryColor: "brand",
  primaryShade: 5,
  colors: { brand, ink },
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
