import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../services/owa_extension_bridge.dart';
import '../theme/ddt_icons.dart';
import '../theme/ddt_theme.dart';
import '../theme/ddt_typography.dart';
import '../utils/ddt_toast.dart';
import '../utils/owa_bridge_install.dart';
import 'ddt_icon.dart';
import 'owa_bridge_install_panel.dart';

/// Blurred status card under the login form (checkmark / cross).
class OwaBridgeLoginStatus extends StatelessWidget {
  const OwaBridgeLoginStatus({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb || !owaExtensionBridge.isSupported) {
      return const SizedBox.shrink();
    }

    return ValueListenableBuilder<bool?>(
      valueListenable: owaExtensionBridge.availability,
      builder: (context, available, _) {
        final checking = available == null;
        final connected = available == true;
        final color = checking
            ? DdtTheme.textSecondary(context)
            : connected
            ? DdtTheme.successColor
            : DdtTheme.dangerColor;
        final icon = checking
            ? DdtIcons.refresh
            : connected
            ? DdtIcons.checkCircle
            : DdtIcons.closeCircle;
        final title = checking
            ? 'Проверяем OWA Bridge…'
            : connected
            ? 'OWA Bridge подключён'
            : 'OWA Bridge не подключён';
        final subtitle = checking
            ? 'Спрашиваем расширение в браузере'
            : connected
            ? 'Почта идёт с вашего IP'
            : 'Установите расширение для входа в почту';

        return DdtTheme.glass(
          context: context,
          blurSigma: 8,
          padding: EdgeInsets.fromLTRB(16.w, 14.h, 12.w, 14.h),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 40.r,
                height: 40.r,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12.r),
                  border: Border.all(
                    color: color.withValues(alpha: 0.28),
                    width: DdtTheme.borderWidth,
                  ),
                ),
                child: checking
                    ? Padding(
                        padding: EdgeInsets.all(10.r),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: color,
                        ),
                      )
                    : DdtIcon(
                        icon,
                        color: color,
                        size: 22.r,
                        fitParent: true,
                      ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: DdtTheme.style(
                        fontSize: DdtTypography.bodySize,
                        fontWeight: FontWeight.w600,
                        color: DdtTheme.textPrimary(context),
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      subtitle,
                      style: DdtTheme.style(
                        fontSize: DdtTypography.labelSize,
                        height: 1.35,
                        color: DdtTheme.textSecondary(context),
                      ),
                    ),
                    if (!checking && !connected) ...[
                      SizedBox(height: 6.h),
                      Wrap(
                        spacing: 4.w,
                        children: [
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.symmetric(horizontal: 4.w),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () =>
                                refreshOwaBridgeStatus(announce: true),
                            child: const Text('Проверить'),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.symmetric(horizontal: 4.w),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => installOwaBridgeFromUi(context),
                            child: const Text('Установить'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Full settings card with status, check and install actions.
class OwaBridgeSettingsSection extends StatefulWidget {
  const OwaBridgeSettingsSection({super.key});

  @override
  State<OwaBridgeSettingsSection> createState() =>
      _OwaBridgeSettingsSectionState();
}

class _OwaBridgeSettingsSectionState extends State<OwaBridgeSettingsSection> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb && owaExtensionBridge.isSupported) {
      refreshOwaBridgeStatus(announce: false);
    }
  }

  Future<void> _check() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await refreshOwaBridgeStatus(announce: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _install() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await installOwaBridgeFromUi(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb || !owaExtensionBridge.isSupported) {
      return Text(
        'OWA Bridge доступен только в Chrome для веб-клиента.',
        style: DdtTheme.style(
          fontSize: DdtTypography.bodySize,
          color: DdtTheme.textSecondary(context),
        ),
      );
    }

    return ValueListenableBuilder<bool?>(
      valueListenable: owaExtensionBridge.availability,
      builder: (context, available, _) {
        final checking = available == null || _busy;
        final connected = available == true;
        final accent = checking
            ? DdtTheme.textSecondary(context)
            : connected
            ? DdtTheme.successColor
            : DdtTheme.warningColor;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36.r,
                  height: 36.r,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10.r),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.28),
                      width: DdtTheme.borderWidth,
                    ),
                  ),
                  child: DdtIcon(
                    connected ? DdtIcons.checkCircle : DdtIcons.settings,
                    color: accent,
                    size: 18.r,
                    fitParent: true,
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        checking
                            ? 'Проверка…'
                            : connected
                            ? 'Подключено'
                            : 'Не подключено',
                        style: DdtTheme.style(
                          fontSize: DdtTypography.bodySize,
                          fontWeight: FontWeight.w600,
                          color: DdtTheme.textPrimary(context),
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        connected
                            ? 'Почта и календарь идут с вашего IP через расширение.'
                            : 'Без расширения вход в почту может не пройти, '
                                  'если VPS заблокирован на owa.mos.ru.',
                        style: DdtTheme.style(
                          fontSize: DdtTypography.labelSize,
                          height: 1.4,
                          color: DdtTheme.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 14.h),
            Wrap(
              spacing: 8.w,
              runSpacing: 8.h,
              children: [
                OutlinedButton(
                  onPressed: _busy ? null : _check,
                  child: Text(_busy ? 'Проверяю…' : 'Проверить'),
                ),
                if (!connected)
                  OutlinedButton(
                    onPressed: _busy ? null : _install,
                    child: const Text('Установить'),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

Future<bool> refreshOwaBridgeStatus({required bool announce}) async {
  if (!kIsWeb || !owaExtensionBridge.isSupported) return false;
  if (announce) {
    DdtToast.show(
      title: 'Проверка расширения',
      message: 'Спрашиваем OWA Bridge…',
      type: ToastType.info,
      alignment: Alignment.bottomRight,
      duration: const Duration(seconds: 2),
    );
  }
  final available = await owaExtensionBridge.isAvailable(force: true);
  if (!announce) return available;
  if (available) {
    DdtToast.show(
      title: 'Расширение подключено',
      message: 'OWA Bridge отвечает на этой странице.',
      type: ToastType.success,
      alignment: Alignment.bottomRight,
      duration: const Duration(seconds: 5),
    );
  } else {
    DdtToast.show(
      title: 'Расширение не найдено',
      message:
          'Если только что установили — подождите секунду или обновите вкладку, '
          'затем проверьте снова.',
      type: ToastType.warning,
      alignment: Alignment.bottomRight,
      duration: const Duration(seconds: 8),
    );
  }
  return available;
}

Future<void> installOwaBridgeFromUi(BuildContext context) async {
  try {
    await downloadOwaBridgeExtension();
    if (!context.mounted) return;
    await showOwaBridgeInstallDialog(
      context,
      onCheckInstall: () => refreshOwaBridgeStatus(announce: true),
    );
  } catch (_) {
    if (!context.mounted) return;
    DdtToast.show(
      title: 'Не удалось скачать',
      message:
          'Откройте /owa-bridge.zip вручную или возьмите папку '
          'frontend/chrome_extension из репозитория.',
      type: ToastType.error,
      alignment: Alignment.bottomRight,
    );
  }
}
