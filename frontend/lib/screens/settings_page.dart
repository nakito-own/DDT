import 'dart:math' as math;

import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';

import '../blocs/auth/auth_bloc.dart';
import '../blocs/notifications/notifications_bloc.dart';
import '../blocs/theme/theme_bloc.dart';
import '../services/avatar_api.dart';
import '../services/browser_notification_service.dart';
import '../models/user_profile.dart';
import '../theme/ddt_theme.dart';
import '../theme/ddt_typography.dart';
import '../theme/ddt_icons.dart';
import '../utils/ddt_toast.dart';
import '../widgets/avatar_crop_dialog.dart';
import '../widgets/ddt_dialog.dart';
import '../widgets/ddt_snow.dart';
import '../widgets/ddt_icon.dart';
import '../widgets/ddt_scroll_edge_fade.dart';
import '../widgets/ddt_shell_metrics.dart';
import '../widgets/ddt_switch.dart';
import '../widgets/settings_backdrop_picker.dart';
import '../widgets/settings_devices_section.dart';
import '../widgets/ddt_user_avatar.dart';
import '../widgets/owa_bridge_status.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _systemTheme = false;
  bool _notificationsMaster = false;
  bool _emailNotifications = true;
  bool _calendarNotifications = true;
  bool _spaceNotifications = true;
  bool _automationNotifications = false;

  static const _sectionGap = 12.0;
  static const _topSectionExtraInset = 20.0;

  @override
  Widget build(BuildContext context) {
    final scrollPadding = DdtShellMetrics.scrollPadding(context);
    return DdtScrollEdgeFade(
      child: SingleChildScrollView(
        padding: scrollPadding.copyWith(
          top: scrollPadding.top + _topSectionExtraInset.h,
          bottom:
              DdtTheme.shellSizeOf(context, DdtTheme.spacing) +
              DdtScrollEdgeFade.listBottomPadding(context),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final viewportWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : DdtTheme.settingsContentMaxWidth;
            final contentWidth = math.min(
              viewportWidth,
              DdtTheme.settingsContentMaxWidth,
            );

            return Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: contentWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SettingsSection(
                      title: 'Профиль пользователя',
                      child: BlocBuilder<AuthBloc, AuthState>(
                        builder: (context, authState) {
                          if (authState is! AuthAuthenticated) {
                            return Text(
                              'Войдите через Exchange, чтобы увидеть профиль',
                              style: DdtTheme.style(
                                fontSize: DdtTypography.bodySize,
                              ),
                            );
                          }

                          final profile = authState.user;
                          final isLoggingOut = authState is AuthLoading;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _ProfileHeader(
                                profile: profile,
                                isLoggingOut: isLoggingOut,
                                onLogout: isLoggingOut
                                    ? null
                                    : () => context.read<AuthBloc>().add(
                                        const AuthLogoutRequested(),
                                      ),
                              ),
                              SizedBox(height: 16.h),
                              _ProfileDetailsTable(
                                profile: profile,
                                exchangeConnected: authState.connected,
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    SizedBox(height: _sectionGap.h),
                    const _SettingsSection(
                      title: 'Устройства',
                      child: SettingsDevicesSection(),
                    ),
                    SizedBox(height: _sectionGap.h),
                    const _SettingsSection(
                      title: 'OWA Bridge',
                      child: OwaBridgeSettingsSection(),
                    ),
                    SizedBox(height: _sectionGap.h),
                    _SettingsSection(
                      title: 'Внешний вид',
                      child: BlocBuilder<ThemeBloc, ThemeState>(
                        buildWhen: (previous, current) =>
                            previous.mode != current.mode ||
                            previous.snowEnabled != current.snowEnabled,
                        builder: (context, themeState) {
                          return Column(
                            children: [
                              _SettingsSwitchTile(
                                label: 'Тёмный режим',
                                value: themeState.isDarkMode,
                                onChanged: _systemTheme
                                    ? null
                                    : (value) {
                                        if (value != themeState.isDarkMode) {
                                          context.read<ThemeBloc>().add(
                                            const ThemeToggleRequested(),
                                          );
                                        }
                                      },
                                enabled: !_systemTheme,
                              ),
                              SizedBox(height: 8.h),
                              _SettingsSwitchTile(
                                label: 'Тема системы',
                                value: _systemTheme,
                                onChanged: (value) =>
                                    setState(() => _systemTheme = value),
                              ),
                              if (ddtSnowEnabled) ...[
                                SizedBox(height: 8.h),
                                _SettingsSwitchTile(
                                  label: 'Выключить снег',
                                  value: !themeState.snowEnabled,
                                  onChanged: (disable) {
                                    context.read<ThemeBloc>().add(
                                      ThemeSnowChanged(!disable),
                                    );
                                  },
                                ),
                              ],
                              SizedBox(height: 12.h),
                              Divider(
                                height: 1,
                                thickness: DdtTheme.borderWidth,
                                color: DdtTheme.shellSurfaceBorderColor(
                                  context,
                                ),
                              ),
                              Padding(
                                padding: _SettingsSwitchTile.padding,
                                child: const SettingsBackdropPicker(),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    SizedBox(height: _sectionGap.h),
                    _SettingsSection(
                      title: 'Уведомления',
                      child: _NotificationsSection(
                        notificationsMaster: _notificationsMaster,
                        onNotificationsMasterChanged: (v) =>
                            setState(() => _notificationsMaster = v),
                        emailNotifications: _emailNotifications,
                        calendarNotifications: _calendarNotifications,
                        spaceNotifications: _spaceNotifications,
                        automationNotifications: _automationNotifications,
                        onEmailChanged: (v) =>
                            setState(() => _emailNotifications = v),
                        onCalendarChanged: (v) =>
                            setState(() => _calendarNotifications = v),
                        onSpaceChanged: (v) =>
                            setState(() => _spaceNotifications = v),
                        onAutomationChanged: (v) =>
                            setState(() => _automationNotifications = v),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _NotificationsSection extends StatelessWidget {
  const _NotificationsSection({
    required this.notificationsMaster,
    required this.onNotificationsMasterChanged,
    required this.emailNotifications,
    required this.calendarNotifications,
    required this.spaceNotifications,
    required this.automationNotifications,
    required this.onEmailChanged,
    required this.onCalendarChanged,
    required this.onSpaceChanged,
    required this.onAutomationChanged,
  });

  final bool notificationsMaster;
  final ValueChanged<bool> onNotificationsMasterChanged;
  final bool emailNotifications;
  final bool calendarNotifications;
  final bool spaceNotifications;
  final bool automationNotifications;
  final ValueChanged<bool> onEmailChanged;
  final ValueChanged<bool> onCalendarChanged;
  final ValueChanged<bool> onSpaceChanged;
  final ValueChanged<bool> onAutomationChanged;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return BlocBuilder<NotificationsBloc, NotificationsState>(
        buildWhen: (previous, current) =>
            previous.browserPermission != current.browserPermission,
        builder: (context, state) {
          final permission = state.browserPermission ?? 'default';
          final isGranted = permission == 'granted';
          final isDenied = permission == 'denied';
          final isUnsupported =
              permission == BrowserNotificationService.unsupportedPermission;
          final String? subtitle;
          if (isUnsupported) {
            subtitle = 'Этот браузер не поддерживает уведомления';
          } else if (isDenied) {
            subtitle = 'Разрешите уведомления в настройках браузера';
          } else {
            subtitle = null;
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SettingsSwitchTile(
                label: 'Допуск уведомлений',
                subtitle: subtitle,
                value: isGranted,
                onChanged: isDenied || isUnsupported
                    ? null
                    : (value) {
                        if (value && !isGranted) {
                          context.read<NotificationsBloc>().add(
                            const NotificationsBrowserPermissionRequested(),
                          );
                        }
                      },
                enabled: !isDenied && !isUnsupported,
              ),
              SizedBox(height: 12.h),
              _NotificationSubSwitches(
                masterEnabled: isGranted,
                emailNotifications: emailNotifications,
                calendarNotifications: calendarNotifications,
                spaceNotifications: spaceNotifications,
                automationNotifications: automationNotifications,
                onEmailChanged: onEmailChanged,
                onCalendarChanged: onCalendarChanged,
                onSpaceChanged: onSpaceChanged,
                onAutomationChanged: onAutomationChanged,
              ),
            ],
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsSwitchTile(
          label: 'Допуск уведомлений',
          value: notificationsMaster,
          onChanged: onNotificationsMasterChanged,
        ),
        SizedBox(height: 12.h),
        _NotificationSubSwitches(
          masterEnabled: notificationsMaster,
          emailNotifications: emailNotifications,
          calendarNotifications: calendarNotifications,
          spaceNotifications: spaceNotifications,
          automationNotifications: automationNotifications,
          onEmailChanged: onEmailChanged,
          onCalendarChanged: onCalendarChanged,
          onSpaceChanged: onSpaceChanged,
          onAutomationChanged: onAutomationChanged,
        ),
      ],
    );
  }
}

class _NotificationSubSwitches extends StatelessWidget {
  const _NotificationSubSwitches({
    required this.masterEnabled,
    required this.emailNotifications,
    required this.calendarNotifications,
    required this.spaceNotifications,
    required this.automationNotifications,
    required this.onEmailChanged,
    required this.onCalendarChanged,
    required this.onSpaceChanged,
    required this.onAutomationChanged,
  });

  final bool masterEnabled;
  final bool emailNotifications;
  final bool calendarNotifications;
  final bool spaceNotifications;
  final bool automationNotifications;
  final ValueChanged<bool> onEmailChanged;
  final ValueChanged<bool> onCalendarChanged;
  final ValueChanged<bool> onSpaceChanged;
  final ValueChanged<bool> onAutomationChanged;

  @override
  Widget build(BuildContext context) {
    final dividerColor = DdtTheme.shellSurfaceBorderColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(
          height: 1,
          thickness: DdtTheme.borderWidth,
          color: dividerColor,
        ),
        SizedBox(height: 12.h),
        _SettingsSwitchTile(
          label: 'Допуск уведомлений почты',
          value: emailNotifications,
          onChanged: masterEnabled ? onEmailChanged : null,
          enabled: masterEnabled,
        ),
        SizedBox(height: 8.h),
        _SettingsSwitchTile(
          label: 'Допуск уведомлений календаря',
          value: calendarNotifications,
          onChanged: masterEnabled ? onCalendarChanged : null,
          enabled: masterEnabled,
        ),
        SizedBox(height: 8.h),
        _SettingsSwitchTile(
          label: 'Допуск уведомлений пространства',
          value: spaceNotifications,
          onChanged: masterEnabled ? onSpaceChanged : null,
          enabled: masterEnabled,
        ),
        SizedBox(height: 8.h),
        _SettingsSwitchTile(
          label: 'Допуск уведомлений автоматизации',
          value: automationNotifications,
          onChanged: masterEnabled ? onAutomationChanged : null,
          enabled: masterEnabled,
        ),
      ],
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: DdtTheme.style(
            fontSize: DdtTypography.panelTitleSize,
            fontWeight: FontWeight.w700,
            color: DdtTheme.taskCardTextPrimary(context),
          ),
        ),
        SizedBox(height: 12.h),
        DdtTheme.glass(
          context: context,
          padding: EdgeInsets.all(16.w),
          child: child,
        ),
      ],
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  const _SettingsSwitchTile({
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.enabled = true,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? subtitle;
  final bool enabled;

  static EdgeInsets get padding =>
      EdgeInsets.symmetric(horizontal: 14.w, vertical: 11.h);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: DdtTheme.inputFillColor(context),
        borderRadius: DdtTheme.inputControlBorderRadius,
        border: Border.all(
          color: DdtTheme.borderSubtle(context),
          width: DdtTheme.borderWidth,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: DdtTheme.style(
                    fontSize: DdtTypography.bodySize,
                    fontWeight: FontWeight.w500,
                    color: enabled
                        ? DdtTheme.taskCardTextPrimary(context)
                        : DdtTheme.taskCardTextSecondary(context),
                  ),
                ),
                if (subtitle != null) ...[
                  SizedBox(height: 4.h),
                  Text(
                    subtitle!,
                    style: DdtTheme.style(
                      fontSize: DdtTypography.labelSmallSize,
                      color: DdtTheme.taskCardTextSecondary(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: 12.w),
          DdtSwitch(value: value, onChanged: onChanged, enabled: enabled),
        ],
      ),
    );
  }
}

/// Profile block. [card] draws the additions layout on the scaffold.
class UserProfileSettingsSection extends StatelessWidget {
  const UserProfileSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, authState) {
        if (authState is! AuthAuthenticated) {
          return Text(
            'Войдите через Exchange, чтобы увидеть профиль',
            style: DdtTheme.style(fontSize: DdtTypography.bodySize),
          );
        }
        return _AdditionsProfile(
          profile: authState.user,
          isLoggingOut: authState is AuthLoading,
          exchangeConnected: authState.connected,
        );
      },
    );
  }
}

class _AdditionsProfile extends StatefulWidget {
  const _AdditionsProfile({
    required this.profile,
    required this.isLoggingOut,
    required this.exchangeConnected,
  });

  final UserProfile profile;
  final bool isLoggingOut;
  final bool exchangeConnected;

  @override
  State<_AdditionsProfile> createState() => _AdditionsProfileState();
}

class _AdditionsProfileState extends State<_AdditionsProfile> {
  bool _busy = false;

  bool get _canEdit => !_busy && !widget.isLoggingOut;

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final cropped = await showAvatarCropDialog(context, bytes);
      if (cropped == null || !mounted) return;
      await _run(
        () => uploadMyAvatar(cropped),
        success: 'Фотография обновлена',
      );
    } catch (error) {
      if (!mounted) return;
      DdtToast.show(
        message: error.toString().replaceFirst('Exception: ', ''),
        type: ToastType.error,
      );
    }
  }

  Future<void> _removePhoto() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить фотографию?'),
        content: const Text('Вместо неё снова будет показана иконка.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(deleteMyAvatar, success: 'Фотография удалена');
  }

  Future<void> _run(
    Future<UserProfile> Function() action, {
    required String success,
  }) async {
    setState(() => _busy = true);
    try {
      final user = await action();
      if (!mounted) return;
      context.read<AuthBloc>().add(AuthUserUpdated(user));
      DdtToast.show(message: success, type: ToastType.success);
    } catch (error) {
      if (!mounted) return;
      DdtToast.show(
        message: error.toString().replaceFirst('Exception: ', ''),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openAvatar() {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Фотография',
      barrierColor: Colors.black.withValues(alpha: 0.88),
      pageBuilder: (dialogContext, _, _) {
        final size = MediaQuery.sizeOf(dialogContext).shortestSide * 0.78;
        return SafeArea(
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => Navigator.of(dialogContext).pop(),
                  ),
                ),
                Center(
                  child: DdtUserAvatar(
                    size: size,
                    userId: widget.profile.id,
                    avatarVersion: widget.profile.avatarVersion,
                    versionIsKnown: true,
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 24,
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      _AvatarActionButton(
                        icon: DdtIcons.camera,
                        label: widget.profile.hasAvatar
                            ? 'Изменить фото'
                            : 'Загрузить фото',
                        onPressed: _canEdit
                            ? () {
                                Navigator.of(dialogContext).pop();
                                _pickPhoto();
                              }
                            : null,
                      ),
                      if (widget.profile.hasAvatar)
                        _AvatarActionButton(
                          icon: DdtIcons.trash,
                          label: 'Удалить',
                          danger: true,
                          onPressed: _canEdit
                              ? () {
                                  Navigator.of(dialogContext).pop();
                                  _removePhoto();
                                }
                              : null,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    return Column(
      children: [
        SizedBox(height: 8.h),
        GestureDetector(
          onTap: _openAvatar,
          child: DdtUserAvatar(
            size: 96.w,
            userId: profile.id,
            avatarVersion: profile.avatarVersion,
            versionIsKnown: true,
            showBorder: true,
          ),
        ),
        SizedBox(height: 14.h),
        Text(
          profile.label,
          textAlign: TextAlign.center,
          style: DdtTheme.style(
            fontSize: DdtTypography.entityTitleSize,
            fontWeight: FontWeight.w700,
            color: DdtTheme.textPrimary(context),
          ),
        ),
        SizedBox(height: 12.h),
        _ProfileFactChips(
          profile: profile,
          exchangeConnected: widget.exchangeConnected,
        ),
      ],
    );
  }
}

class _ProfileFactChips extends StatelessWidget {
  const _ProfileFactChips({
    required this.profile,
    required this.exchangeConnected,
  });

  final UserProfile profile;
  final bool exchangeConnected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? DdtTheme.accentColor : DdtTheme.primaryColor;
    final facts = <(IconData, String)>[
      (DdtIcons.mail, profile.email),
      if (profile.jobTitle != null && profile.jobTitle!.trim().isNotEmpty)
        (DdtIcons.briefcase, profile.jobTitle!.trim()),
      if (profile.phone != null && profile.phone!.trim().isNotEmpty)
        (DdtIcons.phone, profile.phone!.trim()),
      if (profile.officeLocation != null &&
          profile.officeLocation!.trim().isNotEmpty)
        (DdtIcons.location, profile.officeLocation!.trim()),
      (
        exchangeConnected ? DdtIcons.checkCircle : DdtIcons.warning,
        exchangeConnected ? 'Exchange подключён' : 'Нет связи с Exchange',
      ),
    ];
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8.w,
      runSpacing: 8.h,
      children: [
        for (final fact in facts)
          Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.16 : 0.08),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DdtIcon(fact.$1, size: 12.sp, color: accent),
                SizedBox(width: 6.w),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 220.w),
                  child: Text(
                    fact.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DdtTheme.style(
                      fontSize: DdtTypography.labelSmallSize,
                      fontWeight: FontWeight.w600,
                      color: DdtTheme.textPrimary(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ProfileHeader extends StatefulWidget {
  const _ProfileHeader({
    required this.profile,
    required this.isLoggingOut,
    required this.onLogout,
  });

  final UserProfile profile;
  final bool isLoggingOut;
  final VoidCallback? onLogout;

  @override
  State<_ProfileHeader> createState() => _ProfileHeaderState();
}

class _ProfileHeaderState extends State<_ProfileHeader> {
  static const double _avatarSize = 48;

  bool _busy = false;

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final cropped = await showAvatarCropDialog(context, bytes);
      if (cropped == null || !mounted) return;
      await _run(
        () => uploadMyAvatar(cropped),
        success: 'Фотография обновлена',
      );
    } catch (error) {
      if (!mounted) return;
      DdtToast.show(message: _errorText(error), type: ToastType.error);
    }
  }

  Future<void> _removePhoto() async {
    final confirmed = await showDdtConfirm(
      context,
      title: 'Удалить фотографию?',
      message: 'Вместо неё снова будет показана иконка.',
    );
    if (confirmed != true || !mounted) return;
    await _run(deleteMyAvatar, success: 'Фотография удалена');
  }

  Future<void> _run(
    Future<UserProfile> Function() action, {
    required String success,
  }) async {
    setState(() => _busy = true);
    try {
      final user = await action();
      if (!mounted) return;
      context.read<AuthBloc>().add(AuthUserUpdated(user));
      DdtToast.show(message: success, type: ToastType.success);
    } catch (error) {
      if (!mounted) return;
      DdtToast.show(message: _errorText(error), type: ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _errorText(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final nickname = profile.username?.trim();
    final department = profile.department?.trim();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? DdtTheme.accentColor : DdtTheme.primaryColor;
    final canEdit = !_busy && !widget.isLoggingOut;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Stack(
              children: [
                DdtUserAvatar(
                  size: _avatarSize.w,
                  userId: profile.id,
                  avatarVersion: profile.avatarVersion,
                  versionIsKnown: true,
                  borderRadius: BorderRadius.circular(10.r),
                  showBorder: true,
                ),
                if (_busy)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: Center(
                        child: SizedBox(
                          width: 16.sp,
                          height: 16.sp,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(width: 14.w),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DdtTheme.style(
                      fontSize: DdtTypography.bodyLargeSize,
                      fontWeight: FontWeight.w600,
                      color: DdtTheme.taskCardTextPrimary(context),
                    ),
                  ),
                  if (nickname != null && nickname.isNotEmpty) ...[
                    SizedBox(height: 3.h),
                    Text(
                      nickname.startsWith('@') ? nickname : '@$nickname',
                      style: DdtTheme.style(
                        fontSize: DdtTypography.labelSize,
                        color: DdtTheme.taskCardTextSecondary(context),
                      ),
                    ),
                  ],
                  if (department != null && department.isNotEmpty) ...[
                    SizedBox(height: 2.h),
                    Text(
                      department,
                      style: DdtTheme.style(
                        fontSize: DdtTypography.labelSize,
                        color: accent,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(width: 8.w),
            _ProfileLogoutIconButton(
              isLoading: widget.isLoggingOut,
              onPressed: widget.onLogout,
            ),
          ],
        ),
        SizedBox(height: 12.h),
        Wrap(
          spacing: 8.w,
          runSpacing: 8.h,
          children: [
            _AvatarActionButton(
              icon: DdtIcons.camera,
              label: profile.hasAvatar ? 'Изменить фото' : 'Загрузить фото',
              onPressed: canEdit ? _pickPhoto : null,
            ),
            if (profile.hasAvatar)
              _AvatarActionButton(
                icon: DdtIcons.trash,
                label: 'Удалить',
                danger: true,
                onPressed: canEdit ? _removePhoto : null,
              ),
          ],
        ),
      ],
    );
  }
}

class _AvatarActionButton extends StatelessWidget {
  const _AvatarActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final color = danger ? DdtTheme.dangerColor : DdtTheme.primaryColor;
    return TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        disabledForegroundColor: color.withValues(alpha: 0.4),
        backgroundColor: color.withValues(alpha: enabled ? 0.08 : 0.04),
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8.r),
          side: BorderSide(
            color: color.withValues(alpha: enabled ? 0.28 : 0.14),
            width: DdtTheme.borderWidth,
          ),
        ),
      ),
      icon: DdtIcon(
        icon,
        size: 13.sp,
        color: color.withValues(alpha: enabled ? 1 : 0.4),
      ),
      label: Text(
        label,
        style: DdtTheme.style(
          fontSize: DdtTypography.labelSize,
          fontWeight: FontWeight.w600,
          color: color.withValues(alpha: enabled ? 1 : 0.4),
        ),
      ),
    );
  }
}

class _ProfileDetailsTable extends StatelessWidget {
  const _ProfileDetailsTable({
    required this.profile,
    required this.exchangeConnected,
  });

  final UserProfile profile;
  final bool exchangeConnected;

  @override
  Widget build(BuildContext context) {
    final rows = <_ProfileTableRowData>[
      _ProfileTableRowData(label: 'Email', value: profile.email),
      if (profile.jobTitle != null && profile.jobTitle!.trim().isNotEmpty)
        _ProfileTableRowData(label: 'Должность', value: profile.jobTitle!),
      if (profile.phone != null && profile.phone!.trim().isNotEmpty)
        _ProfileTableRowData(label: 'Телефон', value: profile.phone!),
      if (profile.officeLocation != null &&
          profile.officeLocation!.trim().isNotEmpty)
        _ProfileTableRowData(label: 'Офис', value: profile.officeLocation!),
      _ProfileTableRowData(
        label: 'Exchange',
        value: exchangeConnected ? 'Подключён' : 'Нет связи',
      ),
    ];

    final borderColor = DdtTheme.shellSurfaceBorderColor(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: borderColor, width: DdtTheme.borderWidth),
        borderRadius: BorderRadius.circular(DdtTheme.inputControlRadius.r),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(DdtTheme.inputControlRadius.r),
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: DdtTheme.borderWidth,
                  color: borderColor,
                ),
              _ProfileTableRow(data: rows[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileTableRowData {
  const _ProfileTableRowData({required this.label, required this.value});

  final String label;
  final String value;
}

class _ProfileTableRow extends StatelessWidget {
  const _ProfileTableRow({required this.data});

  final _ProfileTableRowData data;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110.w,
            child: Text(
              data.label,
              style: DdtTheme.style(
                fontSize: DdtTypography.labelSmallSize,
                color: DdtTheme.taskCardTextSecondary(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              data.value,
              style: DdtTheme.style(
                fontSize: DdtTypography.bodySize,
                fontWeight: FontWeight.w500,
                color: DdtTheme.taskCardTextPrimary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileLogoutIconButton extends StatefulWidget {
  const _ProfileLogoutIconButton({
    required this.isLoading,
    required this.onPressed,
  });

  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  State<_ProfileLogoutIconButton> createState() =>
      _ProfileLogoutIconButtonState();
}

class _ProfileLogoutIconButtonState extends State<_ProfileLogoutIconButton> {
  bool _hovered = false;

  static const double _size = 34;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.isLoading;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Tooltip(
      message: 'Выйти',
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: enabled ? (_) => setState(() => _hovered = false) : null,
        child: GestureDetector(
          onTap: enabled ? widget.onPressed : null,
          child: AnimatedContainer(
            duration: DdtTheme.selectionAnimationDuration,
            curve: DdtTheme.selectionAnimationCurve,
            width: _size.w,
            height: _size.w,
            decoration: BoxDecoration(
              color: enabled
                  ? DdtTheme.dangerColor.withValues(
                      alpha: _hovered ? (isDark ? 0.22 : 0.14) : 0.08,
                    )
                  : DdtTheme.dangerColor.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(8.r),
              border: Border.all(
                color: DdtTheme.dangerColor.withValues(
                  alpha: enabled ? (_hovered ? 0.55 : 0.32) : 0.18,
                ),
                width: DdtTheme.borderWidth,
              ),
            ),
            child: Center(
              child: widget.isLoading
                  ? SizedBox(
                      width: 14.sp,
                      height: 14.sp,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.error.withValues(alpha: 0.85),
                      ),
                    )
                  : DdtIcon(
                      DdtIcons.signOut,
                      size: 15.sp,
                      color: AppColors.error.withValues(
                        alpha: enabled ? 0.92 : 0.45,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
