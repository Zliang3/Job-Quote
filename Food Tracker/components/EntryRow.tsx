import { Pressable, Text, View } from "react-native";

import { Entry } from "../lib/db";
import { excerpt, formatDateLabel } from "../lib/format";
import { MoodPill } from "./MoodPill";
import { StarRating } from "./StarRating";

type EntryRowProps = {
  entry: Entry;
  onPress: () => void;
};

export function EntryRow({ entry, onPress }: EntryRowProps) {
  return (
    <Pressable onPress={onPress} className="py-lg">
      <View className="flex-row items-center" style={{ gap: 8 }}>
        <Text className="font-mono text-[11px] uppercase tracking-[0.06em] text-ink-soft">
          {formatDateLabel(entry.date)}
        </Text>
        <MoodPill mood={entry.mood} moodCustom={entry.moodCustom} />
      </View>

      <Text className="mt-xs font-display text-2xl tracking-tight text-ink">
        {entry.name}
      </Text>

      {entry.location ? (
        <Text className="mt-[2px] font-mono text-[11px] text-ink-soft">
          {entry.location}
        </Text>
      ) : null}

      {entry.items.length > 0 ? (
        <Text className="mt-sm font-mono text-xs text-ink-soft">
          {entry.items.join(" · ")}
        </Text>
      ) : null}

      {entry.notes ? (
        <Text className="mt-sm font-body text-base leading-6 text-ink">
          {excerpt(entry.notes)}
        </Text>
      ) : null}

      <View className="mt-sm">
        <StarRating rating={entry.rating} />
      </View>
    </Pressable>
  );
}
