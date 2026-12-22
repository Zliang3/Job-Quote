import { useCallback, useMemo, useState } from "react";
import { ScrollView, Text, View } from "react-native";
import { useFocusEffect } from "expo-router";
import { useSQLiteContext } from "expo-sqlite";
import { SafeAreaView } from "react-native-safe-area-context";

import { colors, moodColors, moodLabels } from "../constants/theme";
import { Entry, listEntries } from "../lib/db";
import { computeMoodInsights } from "../lib/insights";

export default function Insights() {
  const db = useSQLiteContext();
  const [entries, setEntries] = useState<Entry[]>([]);
  const [loaded, setLoaded] = useState(false);

  useFocusEffect(
    useCallback(() => {
      let cancelled = false;
      listEntries(db).then((rows) => {
        if (!cancelled) {
          setEntries(rows);
          setLoaded(true);
        }
      });
      return () => {
        cancelled = true;
      };
    }, [db])
  );

  const insights = useMemo(() => computeMoodInsights(entries), [entries]);

  if (!loaded) return null;

  return (
    <SafeAreaView className="flex-1 bg-paper" edges={["bottom"]}>
      <ScrollView
        className="flex-1 px-lg"
        contentContainerStyle={{ paddingTop: 8, paddingBottom: 48 }}
      >
        <Text className="font-mono text-[11px] uppercase tracking-[0.08em] text-ink-soft">
          Sorted by most logged
        </Text>

        {insights.length === 0 ? (
          <View className="mt-xl items-center">
            <Text className="text-center font-display text-xl text-ink">
              Nothing to see yet
            </Text>
            <Text className="mt-xs text-center font-body text-base leading-6 text-ink-soft">
              Tag a few entries with a mood and patterns will show up here.
            </Text>
          </View>
        ) : (
          insights.map((insight, index) => {
            const color = moodColors[insight.mood];
            return (
              <View key={insight.mood}>
                {index > 0 ? (
                  <View
                    style={{
                      height: 1,
                      backgroundColor: colors.line,
                      marginVertical: 24,
                    }}
                  />
                ) : (
                  <View style={{ height: 24 }} />
                )}
                <View
                  className="self-start rounded-sm border px-xs py-[2px]"
                  style={{ borderColor: color }}
                >
                  <Text
                    className="font-mono text-[10px] uppercase tracking-[0.06em]"
                    style={{ color }}
                  >
                    {moodLabels[insight.mood]}
                  </Text>
                </View>

                <Text className="mt-sm font-mono text-[11px] uppercase tracking-[0.06em] text-ink-soft">
                  {insight.totalCount}{" "}
                  {insight.totalCount === 1 ? "entry" : "entries"} logged
                </Text>

                <Text className="mt-xs font-display text-2xl tracking-tight text-ink">
                  {insight.topName}
                </Text>
                <Text className="mt-[2px] font-mono text-xs text-ink-soft">
                  {insight.topCount}
                  {insight.topCount === 1 ? " visit" : " visits"} under this
                  mood
                </Text>
              </View>
            );
          })
        )}
      </ScrollView>
    </SafeAreaView>
  );
}
