import 'dart:math';

class LoginBackgroundConfig {
  LoginBackgroundConfig._();

  static const String assetPath = 'assets/images/login/background.jpg';

  /// Фото для светлой темы. Вставляйте прямые ссылки на изображения сюда.
  static const List<String> lightNetworkUrls = [
    'https://i.pinimg.com/originals/e5/93/6c/e5936cca2f75314777b4f186074f57d6.png',
    'https://i.pinimg.com/originals/ca/ac/86/caac86d50dac6038a7fd42d373110439.jpg',
    'https://www.bruegel.org/sites/default/files/styles/og_image/public/wp_images/-shutterstock_1576413886-1.jpg?itok=hAaNAwSu',
    'https://i.pinimg.com/originals/74/d4/a0/74d4a0a53d64a71b655d227415a1b801.jpg',
    'https://i.pinimg.com/originals/d1/e2/f0/d1e2f018a8a6cb9f97ca69170fbbb1ea.jpg'
  ];

  /// Сохранённое значение фона без фотографии: заливка цветом темы.
  static const String solidBackdropId = 'solid';

  static List<String> urlsFor({required bool isDark}) =>
      isDark ? darkNetworkUrls : lightNetworkUrls;

  /// `null` — только цвет темы. Иначе конкретный адрес из списка этой темы.
  static String? resolveUrl({required bool isDark, required String? stored}) {
    final urls = urlsFor(isDark: isDark);
    if (stored == solidBackdropId) return null;
    if (stored != null && urls.contains(stored)) return stored;
    if (urls.isEmpty) return null;
    return urls.first;
  }

  /// Фото для тёмной темы. Вставляйте прямые ссылки на изображения сюда.
  static const List<String> darkNetworkUrls = [
    'https://i.pinimg.com/originals/df/b1/fa/dfb1fa9b68635d431726818d451c9434.jpg',
    'https://images.wallpaperscraft.com/image/single/night_city_skyscrapers_panorama_120591_3840x2400.jpg',
    'https://image.fonwall.ru/o/a9/moskva-reka-moskva-rossiya-moskovskiy-kreml-uqi9.jpg?auto=compress&amp;fit=crop&amp;w=2560&amp;h=1440&amp;domain=img1.fonwall.ru',
    'https://image.fonwall.ru/o/bq/moskva-noch-moskva-reka.jpg?auto=compress&fit=crop&w=1920&h=768&domain=img1.fonwall.ru',
    'https://35photo.pro/photos_main/2569/12849952.jpg',
  ];

  static String? pickRandomNetworkUrl({required bool isDark, Random? random}) {
    final urls = isDark ? darkNetworkUrls : lightNetworkUrls;
    if (urls.isEmpty) {
      return null;
    }

    final rng = random ?? Random();
    return urls[rng.nextInt(urls.length)];
  }

  /// Лёгкое затемнение поверх фото в тёмной теме.
  static const double darkOverlayOpacity = 0.10;

  /// Засветка поверх фото в светлой теме.
  static const double lightOverlayOpacity = 0.44;

  /// Блюр миниатюр фона в настройках.
  static const double previewBlurSigma = 18;

  /// Лёгкий блюр самого фото на экране входа.
  static const double backgroundBlurSigma = 4;

  /// Сильный блюр того же фото на фоне всего приложения в тёмной теме.
  static const double appBackdropBlurSigma = 36;

  /// Чуть более читаемый блюр фона в светлой теме.
  static const double appBackdropLightBlurSigma = 26;

  /// Плотная заливка цветом тёмной темы поверх размытого фото.
  static const double appBackdropDarkOverlayOpacity = 0.82;

  /// Заливка цветом светлой темы поверх размытого фото.
  static const double appBackdropLightOverlayOpacity = 0.90;
}
