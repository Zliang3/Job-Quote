import { Text, View } from "react-native";

import { MoodKey, moodColors, moodLabels } from "../constants/theme";

type MoodPillProps = {
  mood: MoodKey | null;
  moodCustom: string | null;
};

export function MoodPill({ mood, moodCustom }: MoodPillProps) {
  const label = mood ? moodLabels[mood] : moodCustom;
  if (!label) return null;

  const color = mood ? moodColors[mood] : moodColors.neutral;

  return (
    <View
      className="rounded-sm border px-xs py-[2px]"
      style={{ borderColor: color }}
    >
      <Text
        className="font-mono text-[10px] uppercase tracking-[0.06em]"
        style={{ color }}
      >
        {label}
      </Text>
    </View>
  );
}
