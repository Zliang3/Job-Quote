import { useCallback, useMemo, useState } from "react";
import { FlatList, Pressable, Text, TextInput, View } from "react-native";
import { StatusBar } from "expo-status-bar";
import { router, useFocusEffect } from "expo-router";
import { useSQLiteContext } from "expo-sqlite";
import { SafeAreaView } from "react-native-safe-area-context";

import { EntryRow } from "../components/EntryRow";
import { MoodFilterRow } from "../components/MoodFilterRow";
import { MoodKey, colors } from "../constants/theme";
import { Entry, listEntries } from "../lib/db";
import { matchesQuery } from "../lib/insights";

export default function Feed() {
  const db = useSQLiteContext();
  const [entries, setEntries] = useState<Entry[]>([]);
  const [loaded, setLoaded] = useState(false);
  const [query, setQuery] = useState("");
  const [moodFilter, setMoodFilter] = useState<MoodKey | null>(null);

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

  const filteredEntries = useMemo(() => {
    return entries.filter((entry) => {
      if (moodFilter && entry.mood !== moodFilter) return false;
      return matchesQuery(entry, query);
    });
  }, [entries, query, moodFilter]);

  const isFiltering = query.trim().length > 0 || moodFilter !== null;

  return (
    <SafeAreaView className="flex-1 bg-paper" edges={["top"]}>
      <StatusBar style="dark" />
      <View className="flex-row items-start justify-between px-lg pb-sm pt-sm">
        <View>
          <Text className="font-display text-3xl tracking-tight text-ink">
            Places We&apos;ve Been
          </Text>
          <Text className="mt-[2px] font-mono text-[11px] uppercase tracking-[0.08em] text-ink-soft">
            a running food journal
          </Text>
        </View>
        <View className="mt-xs items-end" style={{ gap: 8 }}>
          <Pressable onPress={() => router.push("/entry/new")}>
            <Text
              className="font-mono text-[11px] uppercase tracking-[0.06em]"
              style={{ color: colors.accent }}
            >
              + New
            </Text>
          </Pressable>
          <Pressable onPress={() => router.push("/insights")}>
            <Text
              className="font-mono text-[11px] uppercase tracking-[0.06em]"
              style={{ color: colors.inkSoft }}
            >
              Insights
            </Text>
          </Pressable>
        </View>
      </View>

      <View className="px-lg pb-sm" style={{ gap: 10 }}>
        <TextInput
          value={query}
          onChangeText={setQuery}
          placeholder="Search entries..."
          placeholderTextColor={colors.inkSoft}
          className="border-b font-mono text-sm text-ink"
          style={{ borderColor: colors.line, paddingVertical: 8 }}
        />
        <MoodFilterRow
          selected={moodFilter}
          onToggle={(mood) =>
            setMoodFilter((current) => (current === mood ? null : mood))
          }
        />
      </View>

      <View style={{ height: 1, backgroundColor: colors.line }} />

      {loaded && entries.length === 0 ? (
        <View className="flex-1 items-center justify-center px-xl">
          <Text className="text-center font-display text-xl text-ink">
            No entries yet
          </Text>
          <Text className="mt-xs text-center font-body text-base leading-6 text-ink-soft">
            Log tonight&apos;s dinner and it&apos;ll show up here.
          </Text>
        </View>
      ) : loaded && filteredEntries.length === 0 && isFiltering ? (
        <View className="flex-1 items-center justify-center px-xl">
          <Text className="text-center font-display text-xl text-ink">
            No matches
          </Text>
          <Text className="mt-xs text-center font-body text-base leading-6 text-ink-soft">
            Try a different search, or clear the mood filter.
          </Text>
        </View>
      ) : (
        <FlatList
          data={filteredEntries}
          keyExtractor={(item) => item.id}
          contentContainerStyle={{ paddingHorizontal: 24, paddingBottom: 48 }}
          ItemSeparatorComponent={() => (
            <View style={{ height: 1, backgroundColor: colors.line }} />
          )}
          renderItem={({ item }) => (
            <EntryRow
              entry={item}
              onPress={() => router.push(`/entry/${item.id}`)}
            />
          )}
        />
      )}
    </SafeAreaView>
  );
}
