export const colors = {
  paper: "#FAF7F0",
  paperAlt: "#F1ECE0",
  line: "#DBD3C1",
  ink: "#2A2620",
  inkSoft: "#6B6355",
  accent: "#3F5D4E",
  gold: "#B4842E",
} as const;

export const moodColors = {
  happy: "#B4842E",
  stressed: "#A64B3A",
  sad: "#3F6E8C",
  irritated: "#9C5A2E",
  pms: "#7A5279",
  neutral: "#6B6355",
} as const;

export type MoodKey = keyof typeof moodColors;

export const moodLabels: Record<MoodKey, string> = {
  happy: "Happy / Celebrating",
  stressed: "Stressed",
  sad: "Sad / Down",
  irritated: "Irritated / Mad",
  pms: "PMS / Period",
  neutral: "Just Because",
};

export const fonts = {
  display: "Fraunces_500Medium",
  body: "SourceSerif4_400Regular",
  mono: "IBMPlexMono_400Regular",
  monoMedium: "IBMPlexMono_500Medium",
} as const;

export const spacing = {
  xs: 4,
  sm: 8,
  md: 16,
  lg: 24,
  xl: 32,
  xxl: 48,
} as const;

export const radii = {
  sm: 2,
  md: 3,
} as const;
