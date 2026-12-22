import { useEffect, useState } from "react";
import {
  Alert,
  KeyboardAvoidingView,
  Platform,
  Pressable,
  ScrollView,
  Text,
  View,
} from "react-native";
import { router, useLocalSearchParams, useNavigation } from "expo-router";
import { useSQLiteContext } from "expo-sqlite";
import DateTimePicker from "@react-native-community/datetimepicker";
import { SafeAreaView } from "react-native-safe-area-context";

import { FormField } from "../../components/FormField";
import { MoodSelector } from "../../components/MoodSelector";
import { StarRating } from "../../components/StarRating";
import { MoodKey, colors } from "../../constants/theme";
import { Entry, deleteEntry, getEntry, upsertEntry } from "../../lib/db";
import { formatDateLabel, todayIsoDate } from "../../lib/format";
import { generateId } from "../../lib/id";

export default function EntryForm() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const isNew = id === "new";
  const db = useSQLiteContext();
  const navigation = useNavigation();

  const [entryId] = useState(() => (isNew ? generateId() : id));
  const [createdAt] = useState(() => Date.now());
  const [name, setName] = useState("");
  const [date, setDate] = useState(todayIsoDate());
  const [items, setItems] = useState("");
  const [location, setLocation] = useState("");
  const [notes, setNotes] = useState("");
  const [rating, setRating] = useState(0);
  const [mood, setMood] = useState<MoodKey | null>(null);
  const [moodCustom, setMoodCustom] = useState("");
  const [showDatePicker, setShowDatePicker] = useState(false);
  const [loaded, setLoaded] = useState(isNew);

  useEffect(() => {
    navigation.setOptions({ title: isNew ? "New Entry" : "Edit Entry" });
  }, [navigation, isNew]);

  useEffect(() => {
    if (isNew) return;
    getEntry(db, id).then((entry) => {
      if (!entry) {
        setLoaded(true);
        return;
      }
      setName(entry.name);
      setDate(entry.date);
      setItems(entry.items.join("\n"));
      setLocation(entry.location);
      setNotes(entry.notes);
      setRating(entry.rating);
      setMood(entry.mood);
      setMoodCustom(entry.moodCustom ?? "");
      setLoaded(true);
    });
  }, [db, id, isNew]);

  async function handleSave() {
    if (name.trim().length === 0) {
      Alert.alert("Name required", "Give this spot a name before saving.");
      return;
    }

    const entry: Entry = {
      id: entryId,
      name: name.trim(),
      items: items
        .split("\n")
        .map((line) => line.trim())
        .filter((line) => line.length > 0),
      date,
      location: location.trim(),
      latitude: null,
      longitude: null,
      notes: notes.trim(),
      rating,
      mood,
      moodCustom: moodCustom.trim().length > 0 ? moodCustom.trim() : null,
      photoUri: null,
      createdAt,
    };

    await upsertEntry(db, entry);
    router.back();
  }

  function handleDelete() {
    Alert.alert(
      "Delete entry",
      `Delete "${name}"? This can't be undone.`,
      [
        { text: "Cancel", style: "cancel" },
        {
          text: "Delete",
          style: "destructive",
          onPress: async () => {
            await deleteEntry(db, entryId);
            router.back();
          },
        },
      ]
    );
  }

  if (!loaded) return null;

  return (
    <SafeAreaView className="flex-1 bg-paper" edges={["bottom"]}>
      <KeyboardAvoidingView
        className="flex-1"
        behavior={Platform.OS === "ios" ? "padding" : undefined}
      >
        <ScrollView
          className="flex-1 px-lg"
          contentContainerStyle={{ paddingBottom: 64 }}
          keyboardShouldPersistTaps="handled"
        >
          <FormField
            label="Name"
            fontClassName="font-display text-2xl"
            value={name}
            onChangeText={setName}
            placeholder="The restaurant or spot"
          />

          <View className="mt-lg">
            <Text className="mb-xs font-mono text-[11px] uppercase tracking-[0.06em] text-ink-soft">
              Date
            </Text>
            <Pressable
              onPress={() => setShowDatePicker(true)}
              className="border-b py-sm"
              style={{ borderColor: colors.line }}
            >
              <Text className="font-mono text-sm text-ink">
                {formatDateLabel(date)}
              </Text>
            </Pressable>
            {showDatePicker ? (
              <DateTimePicker
                value={new Date(`${date}T00:00:00`)}
                mode="date"
                display={Platform.OS === "ios" ? "inline" : "default"}
                onChange={(event, selectedDate) => {
                  if (Platform.OS === "android") setShowDatePicker(false);
                  if (event.type === "dismissed") return;
                  if (selectedDate) {
                    setDate(selectedDate.toISOString().slice(0, 10));
                  }
                }}
              />
            ) : null}
          </View>

          <FormField
            label="What we had"
            fontClassName="font-mono text-sm"
            value={items}
            onChangeText={setItems}
            placeholder={"One item per line"}
            multiline
            numberOfLines={3}
          />

          <FormField
            label="Location"
            fontClassName="font-mono text-sm"
            value={location}
            onChangeText={setLocation}
            placeholder="Address or neighborhood"
          />

          <View className="mt-lg">
            <Text className="mb-xs font-mono text-[11px] uppercase tracking-[0.06em] text-ink-soft">
              Rating
            </Text>
            <StarRating rating={rating} onChange={setRating} size="lg" />
          </View>

          <View className="mt-lg">
            <Text className="mb-xs font-mono text-[11px] uppercase tracking-[0.06em] text-ink-soft">
              Mood
            </Text>
            <MoodSelector
              mood={mood}
              moodCustom={moodCustom}
              onChangeMood={setMood}
              onChangeCustom={setMoodCustom}
            />
          </View>

          <FormField
            label="Write-up"
            fontClassName="font-body text-base leading-6"
            value={notes}
            onChangeText={setNotes}
            placeholder="How was it?"
            multiline
            numberOfLines={6}
          />

          <Pressable
            onPress={handleSave}
            className="mt-xl items-center rounded-sm py-sm"
            style={{ backgroundColor: colors.accent }}
          >
            <Text className="font-mono text-xs uppercase tracking-[0.08em] text-paper">
              Save Entry
            </Text>
          </Pressable>

          {!isNew ? (
            <Pressable onPress={handleDelete} className="mt-md items-center py-sm">
              <Text
                className="font-mono text-xs uppercase tracking-[0.08em]"
                style={{ color: colors.inkSoft }}
              >
                Delete Entry
              </Text>
            </Pressable>
          ) : null}
        </ScrollView>
      </KeyboardAvoidingView>
    </SafeAreaView>
  );
}
