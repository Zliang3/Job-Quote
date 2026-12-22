import { Pressable, Text, View } from "react-native";

type StarRatingProps = {
  rating: number;
  onChange?: (rating: number) => void;
  size?: "sm" | "lg";
};

export function StarRating({ rating, onChange, size = "sm" }: StarRatingProps) {
  const textClass = size === "lg" ? "text-2xl" : "text-sm";
  const stars = [1, 2, 3, 4, 5];

  return (
    <View className="flex-row" style={{ gap: size === "lg" ? 8 : 2 }}>
      {stars.map((star) => {
        const filled = star <= rating;
        const glyph = filled ? "★" : "☆";
        if (!onChange) {
          return (
            <Text key={star} className={`${textClass} text-gold`}>
              {glyph}
            </Text>
          );
        }
        return (
          <Pressable
            key={star}
            onPress={() => onChange(star)}
            hitSlop={8}
            accessibilityRole="button"
            accessibilityLabel={`Rate ${star} star${star === 1 ? "" : "s"}`}
          >
            <Text className={`${textClass} text-gold`}>{glyph}</Text>
          </Pressable>
        );
      })}
    </View>
  );
}
