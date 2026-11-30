// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'theme_props.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ThemeProps _$ThemePropsFromJson(Map<String, dynamic> json) => ThemeProps(
  themeMode:
      $enumDecodeNullable(_$ThemeModeEnumMap, json['themeMode']) ??
      ThemeMode.system,
  primaryColor: (json['primaryColor'] as num?)?.toInt(),
  primaryColors:
      (json['primaryColors'] as List<dynamic>?)
          ?.map((e) => (e as num).toInt())
          .toList() ??
      const [],
  schemeVariant: json['schemeVariant'] as String? ?? 'tonal_spot',
  pureBlack: json['pureBlack'] as bool? ?? false,
  textScaleFactor: (json['textScaleFactor'] as num?)?.toDouble() ?? 1.0,
);

Map<String, dynamic> _$ThemePropsToJson(ThemeProps instance) =>
    <String, dynamic>{
      'themeMode': _$ThemeModeEnumMap[instance.themeMode]!,
      'primaryColor': instance.primaryColor,
      'primaryColors': instance.primaryColors,
      'schemeVariant': instance.schemeVariant,
      'pureBlack': instance.pureBlack,
      'textScaleFactor': instance.textScaleFactor,
    };

const _$ThemeModeEnumMap = {
  ThemeMode.system: 'system',
  ThemeMode.light: 'light',
  ThemeMode.dark: 'dark',
};
