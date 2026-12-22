// Color/font/spacing values mirror constants/theme.ts — keep both in sync.
/** @type {import('tailwindcss').Config} */
module.exports = {
  content: ["./app/**/*.{js,jsx,ts,tsx}", "./components/**/*.{js,jsx,ts,tsx}"],
  presets: [require("nativewind/preset")],
  theme: {
    extend: {
      colors: {
        paper: "#FAF7F0",
        "paper-alt": "#F1ECE0",
        line: "#DBD3C1",
        ink: "#2A2620",
        "ink-soft": "#6B6355",
        accent: "#3F5D4E",
        gold: "#B4842E",
        mood: {
          happy: "#B4842E",
          stressed: "#A64B3A",
          sad: "#3F6E8C",
          irritated: "#9C5A2E",
          pms: "#7A5279",
          neutral: "#6B6355",
        },
      },
      fontFamily: {
        display: ["Fraunces_500Medium"],
        body: ["SourceSerif4_400Regular"],
        mono: ["IBMPlexMono_400Regular"],
        "mono-medium": ["IBMPlexMono_500Medium"],
      },
      spacing: {
        xs: "4px",
        sm: "8px",
        md: "16px",
        lg: "24px",
        xl: "32px",
        xxl: "48px",
      },
      borderRadius: {
        sm: "2px",
        md: "3px",
      },
    },
  },
  plugins: [],
};
