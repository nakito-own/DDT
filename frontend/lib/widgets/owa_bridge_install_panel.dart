import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../theme/ddt_theme.dart';
import '../theme/ddt_typography.dart';
import '../utils/ddt_toast.dart';
import 'ddt_dialog.dart';

const _extensionsUrl = 'chrome://extensions';

/// Opens the system [DdtDialog] with manual install steps for OWA Bridge.
Future<void> showOwaBridgeInstallDialog(
  BuildContext context, {
  Future<void> Function()? onCheckInstall,
}) {
  return showDdtDialog<void>(
    context: context,
    width: DdtDialog.wideWidth,
    height: DdtDialog.tallHeight,
    builder: (dialogContext) {
      return DdtDialog(
        title: 'Установка OWA Bridge',
        message: 'Расширение не в Chrome Web Store — ставится один раз вручную.',
        expandBody: true,
        body: const _OwaBridgeInstallSteps(),
        actions: [
          if (onCheckInstall != null)
            DdtDialogAction(
              label: 'Проверить установку',
              onPressed: () {
                Navigator.of(dialogContext).pop();
                onCheckInstall();
              },
            ),
          DdtDialogAction(
            label: 'Понятно',
            kind: DdtDialogActionKind.primary,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
        ],
      );
    },
  );
}

class _OwaBridgeInstallSteps extends StatelessWidget {
  const _OwaBridgeInstallSteps();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _InstallStep(
            index: 1,
            title: 'Распакуйте архив',
            child: Text(
              'Файл ctatyc-owa-bridge.zip уже скачан. Откройте папку '
              'chrome_extension внутри архива.',
              style: _bodyStyle(context),
            ),
          ),
          _InstallStep(
            index: 2,
            title: 'Откройте страницу расширений',
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Перейдите по адресу ', style: _bodyStyle(context)),
                const _ChromeExtensionsLink(),
                Text(
                  ' — страница откроется только из адресной строки Chrome.',
                  style: _bodyStyle(context),
                ),
              ],
            ),
          ),
          _InstallStep(
            index: 3,
            title: 'Включите режим разработчика',
            child: Text(
              'Переключатель в правом верхнем углу страницы расширений.',
              style: _bodyStyle(context),
            ),
          ),
          _InstallStep(
            index: 4,
            title: 'Загрузите папку',
            child: Text(
              '«Загрузить распакованное расширение» → выберите '
              'папку chrome_extension.',
              style: _bodyStyle(context),
            ),
          ),
          _InstallStep(
            index: 5,
            title: 'Вернитесь в Ctatyc',
            isLast: true,
            child: Text(
              'Нажмите «Проверить установку» на форме входа.',
              style: _bodyStyle(context),
            ),
          ),
        ],
      ),
    );
  }

  TextStyle _bodyStyle(BuildContext context) {
    return DdtTheme.style(
      fontSize: DdtTypography.labelSize,
      height: 1.4,
      color: DdtTheme.textSecondary(context),
    );
  }
}

class _InstallStep extends StatelessWidget {
  const _InstallStep({
    required this.index,
    required this.title,
    required this.child,
    this.isLast = false,
  });

  final int index;
  final String title;
  final Widget child;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final accent = DdtTheme.primaryColor;
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 24.r,
                height: 24.r,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent.withValues(alpha: 0.35),
                    width: DdtTheme.borderWidth,
                  ),
                ),
                child: Text(
                  '$index',
                  style: DdtTheme.style(
                    fontSize: DdtTypography.captionSize,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              if (!isLast)
                Container(
                  width: 1.5,
                  height: 18.h,
                  margin: EdgeInsets.only(top: 4.h),
                  color: accent.withValues(alpha: 0.18),
                ),
            ],
          ),
          SizedBox(width: 10.w),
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
                SizedBox(height: 3.h),
                child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChromeExtensionsLink extends StatelessWidget {
  const _ChromeExtensionsLink();

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () async {
          await Clipboard.setData(const ClipboardData(text: _extensionsUrl));
          DdtToast.show(
            title: 'Ссылка скопирована',
            message:
                'Вставьте chrome://extensions в адресную строку Chrome '
                '(сайт не может открыть этот адрес сам).',
            type: ToastType.info,
            alignment: Alignment.bottomRight,
            duration: const Duration(seconds: 5),
          );
        },
        child: Text(
          _extensionsUrl,
          style: DdtTheme.style(
            fontSize: DdtTypography.labelSize,
            fontWeight: FontWeight.w600,
            height: 1.4,
            color: DdtTheme.primaryColor,
            decoration: TextDecoration.underline,
          ),
        ),
      ),
    );
  }
}
