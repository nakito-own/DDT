part of 'theme_bloc.dart';

final class ThemeState extends Equatable {
  const ThemeState({
    this.mode = ThemeMode.light,
    this.snowEnabled = true,
    this.lightBackdrop,
    this.darkBackdrop,
  });

  final ThemeMode mode;
  final bool snowEnabled;

  /// `null` — первое фото темы, `solid` — цвет без фото, иначе адрес картинки.
  final String? lightBackdrop;
  final String? darkBackdrop;

  bool get isDarkMode => mode == ThemeMode.dark;

  String? backdropFor(bool isDark) => isDark ? darkBackdrop : lightBackdrop;

  ThemeState copyWith({
    ThemeMode? mode,
    bool? snowEnabled,
    String? lightBackdrop,
    String? darkBackdrop,
  }) {
    return ThemeState(
      mode: mode ?? this.mode,
      snowEnabled: snowEnabled ?? this.snowEnabled,
      lightBackdrop: lightBackdrop ?? this.lightBackdrop,
      darkBackdrop: darkBackdrop ?? this.darkBackdrop,
    );
  }

  @override
  List<Object?> get props => [mode, snowEnabled, lightBackdrop, darkBackdrop];
}
