import { Text, TextInput, TextInputProps, View } from "react-native";

import { colors } from "../constants/theme";

type FormFieldProps = TextInputProps & {
  label: string;
  fontClassName?: string;
};

export function FormField({
  label,
  fontClassName = "font-body text-base",
  style,
  ...inputProps
}: FormFieldProps) {
  return (
    <View className="mt-lg">
      <Text className="mb-xs font-mono text-[11px] uppercase tracking-[0.06em] text-ink-soft">
        {label}
      </Text>
      <TextInput
        placeholderTextColor={colors.inkSoft}
        className={`border-b text-ink ${fontClassName}`}
        style={[
          {
            borderColor: colors.line,
            paddingVertical: 8,
            textAlignVertical: inputProps.multiline ? "top" : "center",
          },
          style,
        ]}
        {...inputProps}
      />
    </View>
  );
}
