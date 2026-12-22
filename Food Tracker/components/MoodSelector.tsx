import { Pressable, Text, TextInput, View } from "react-native";

import {
  MoodKey,
  colors,
  moodColors,
  moodLabels,
} from "../constants/theme";

const MOOD_KEYS = Object.keys(moodLabels) as MoodKey[];

type MoodSelectorProps = {
  mood: MoodKey | null;
  moodCustom: string;
  onChangeMood: (mood: MoodKey | null) => void;
  onChangeCustom: (text: string) => void;
};

export function MoodSelector({
  mood,
  moodCustom,
  onChangeMood,
  onChangeCustom,
}: MoodSelectorProps) {
  return (
    <View>
      <View className="flex-row flex-wrap" style={{ gap: 8 }}>
        {MOOD_KEYS.map((key) => {
          const selected = mood === key;
          const color = moodColors[key];
          return (
            <Pressable
              key={key}
              onPress={() => onChangeMood(selected ? null : key)}
              className="rounded-sm border px-sm py-xs"
              style={{
                borderColor: color,
                backgroundColor: selected ? color : "transparent",
              }}
            >
              <Text
                className="font-mono text-[10px] uppercase tracking-[0.06em]"
                style={{ color: selected ? colors.paper : color }}
              >
                {moodLabels[key]}
              </Text>
            </Pressable>
          );
        })}
      </View>
      <TextInput
        value={moodCustom}
        onChangeText={(text) => {
          onChangeCustom(text);
          if (text.trim().length > 0) onChangeMood(null);
        }}
        placeholder="OR TYPE YOUR OWN"
        placeholderTextColor={colors.inkSoft}
        className="mt-sm border-b font-mono text-xs uppercase tracking-[0.04em] text-ink"
        style={{ borderColor: colors.line, paddingVertical: 6 }}
      />
    </View>
  );
}
