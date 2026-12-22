import { MoodKey } from "../constants/theme";
import { Entry } from "./db";

export type MoodInsight = {
  mood: MoodKey;
  totalCount: number;
  topName: string;
  topCount: number;
};

export function computeMoodInsights(entries: Entry[]): MoodInsight[] {
  const byMood = new Map<MoodKey, Entry[]>();
  for (const entry of entries) {
    if (!entry.mood) continue;
    const list = byMood.get(entry.mood);
    if (list) {
      list.push(entry);
    } else {
      byMood.set(entry.mood, [entry]);
    }
  }

  const insights: MoodInsight[] = [];
  for (const [mood, moodEntries] of byMood) {
    const nameCounts = new Map<string, number>();
    for (const entry of moodEntries) {
      nameCounts.set(entry.name, (nameCounts.get(entry.name) ?? 0) + 1);
    }

    let topName = "";
    let topCount = 0;
    for (const [name, count] of nameCounts) {
      if (count > topCount) {
        topName = name;
        topCount = count;
      }
    }

    insights.push({
      mood,
      totalCount: moodEntries.length,
      topName,
      topCount,
    });
  }

  return insights.sort((a, b) => b.totalCount - a.totalCount);
}

export function matchesQuery(entry: Entry, query: string): boolean {
  const q = query.trim().toLowerCase();
  if (q.length === 0) return true;
  return (
    entry.name.toLowerCase().includes(q) ||
    entry.location.toLowerCase().includes(q) ||
    entry.notes.toLowerCase().includes(q) ||
    entry.items.some((item) => item.toLowerCase().includes(q))
  );
}
