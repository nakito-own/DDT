import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:toastification/toastification.dart';
import '../theme/ddt_icons.dart';

import '../theme/ddt_theme.dart';
import '../theme/ddt_typography.dart';
import '../widgets/ddt_icon.dart';

abstract final class DdtToast {
  static void show({
    required String message,
    required ToastType type,
    String? title,
<<<<<<< HEAD
    Duration duration = const Duration(seconds: 3),
=======
    Duration? duration = const Duration(seconds: 3),
    Alignment alignment = Alignment.topRight,
>>>>>>> chrome-extension-pipline-trial
    VoidCallback? onTap,
  }) {
    final accentColor = switch (type) {
      ToastType.success => DdtTheme.successColor,
      ToastType.error => DdtTheme.dangerColor,
      ToastType.info => DdtTheme.primaryColor,
      ToastType.warning => DdtTheme.warningColor,
    };
    final icon = switch (type) {
      ToastType.success => DdtIcons.success,
      ToastType.error => DdtIcons.error,
      ToastType.info => DdtIcons.info,
      ToastType.warning => DdtIcons.warning,
    };

    toastification.showCustom(
      alignment: alignment,
      autoCloseDuration: duration,
      builder: (context, item) => MouseRegion(
        onEnter: (_) => item.pause(),
        onExit: (_) => item.start(),
        child: Padding(
          padding: EdgeInsets.only(bottom: 10.h),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: DdtTheme.radius,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: Theme.of(context).brightness == Brightness.dark
                        ? 0.34
                        : 0.14,
                  ),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap == null
                  ? null
                  : () {
                      toastification.dismissById(item.id);
                      onTap();
                    },
              child: DdtTheme.notificationGlass(
                context: context,
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
                child: Semantics(
                  liveRegion: true,
                  label: [title, message].whereType<String>().join('. '),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 34.r,
                        height: 34.r,
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8.r),
                          border: Border.all(
                            color: accentColor.withValues(alpha: 0.28),
                            width: DdtTheme.borderWidth,
                          ),
                        ),
                        child: DdtIcon(
                          icon,
                          color: accentColor,
                          size: 18.r,
                          fitParent: true,
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(top: 1.h),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (title != null) ...[
                                Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: DdtTheme.style(
                                    fontSize: DdtTypography.bodySize,
                                    fontWeight: FontWeight.w700,
                                    color: DdtTheme.taskCardTextPrimary(
                                      context,
                                    ),
                                  ),
                                ),
                                SizedBox(height: 3.h),
                              ],
                              Text(
                                message,
                                maxLines: 5,
                                overflow: TextOverflow.ellipsis,
                                style: DdtTheme.style(
                                  fontSize: DdtTypography.labelSize,
                                  height: 1.35,
                                  color: title == null
                                      ? DdtTheme.taskCardTextPrimary(context)
                                      : DdtTheme.taskCardTextSecondary(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(width: 4.w),
                      IconButton(
                        tooltip: 'Закрыть',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: BoxConstraints.tightFor(
                          width: 28.r,
                          height: 28.r,
                        ),
                        onPressed: () => toastification.dismissById(item.id),
                        icon: DdtIcon(
                          DdtIcons.close,
                          size: 18.r,
                          color: DdtTheme.taskCardIconMuted(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
