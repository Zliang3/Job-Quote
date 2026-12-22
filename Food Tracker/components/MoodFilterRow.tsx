import { Pressable, ScrollView, Text } from "react-native";

import { MoodKey, colors, moodColors, moodLabels } from "../constants/theme";

const MOOD_KEYS = Object.keys(moodLabels) as MoodKey[];

type MoodFilterRowProps = {
  selected: MoodKey | null;
  onToggle: (mood: MoodKey) => void;
};

export function MoodFilterRow({ selected, onToggle }: MoodFilterRowProps) {
  return (
    <ScrollView
      horizontal
      showsHorizontalScrollIndicator={false}
      contentContainerStyle={{ gap: 8 }}
    >
      {MOOD_KEYS.map((key) => {
        const isSelected = selected === key;
        const color = moodColors[key];
        return (
          <Pressable
            key={key}
            onPress={() => onToggle(key)}
            className="rounded-sm border px-sm py-xs"
            style={{
              borderColor: color,
              backgroundColor: isSelected ? color : "transparent",
            }}
          >
            <Text
              className="font-mono text-[10px] uppercase tracking-[0.06em]"
              style={{ color: isSelected ? colors.paper : color }}
            >
              {moodLabels[key]}
            </Text>
          </Pressable>
        );
      })}
    </ScrollView>
  );
}
