import 'dart:async';

import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get_storage/get_storage.dart';
import 'package:toastification/toastification.dart';

import 'blocs/analytics/analytics_bloc.dart';
import 'blocs/auth/auth_bloc.dart';
import 'blocs/calendar/calendar_bloc.dart';
import 'blocs/mail/mail_bloc.dart';
import 'blocs/notifications/notifications_bloc.dart';
import 'blocs/tasks/tasks_bloc.dart';
import 'blocs/theme/theme_bloc.dart';
import 'models/app_notification.dart';
import 'router/app_router.dart';
import 'router/route_paths.dart';
import 'widgets/ddt_snow.dart';
import 'widgets/login_background.dart';
import 'services/session_token_storage.dart';
import 'theme/ddt_scale.dart';
import 'theme/ddt_scroll_behavior.dart';
import 'theme/ddt_theme.dart';
import 'theme/ddt_typography.dart';
import 'utils/ddt_date_time_picker.dart';
import 'utils/notification_navigation.dart';
import 'utils/ddt_toast.dart';
import 'widgets/calendar_event_notice.dart';

const _themeStorageBox = 'ddt_storage';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DdtTypography.ensureLoaded();

  await BoltKit.initialize(
    primaryColor: DdtTheme.primaryColor,
    accentColor: DdtTheme.accentColor,
  );

  await GetStorage.init(_themeStorageBox);
  await SessionTokenStorage.prepare();

  runApp(const DdtApp());
}

class DdtApp extends StatefulWidget {
  const DdtApp({super.key});

  @override
  State<DdtApp> createState() => _DdtAppState();
}

class _DdtAppState extends State<DdtApp> {
  // AuthBloc создаётся здесь, чтобы один и тот же экземпляр мог быть
  // передан одновременно в GoRouter (для redirect) и в BlocProvider
  // (для доступа из виджетного дерева). Это исключает рассинхронизацию
  // состояния между роутером и UI.
  late final AuthBloc _authBloc;
  late final AppRouter _appRouter;
  late final ValueNotifier<bool> _onLogin;
  Timer? _mailBackgroundRefresh;
  Timer? _calendarBackgroundRefresh;
  Timer? _tasksBackgroundRefresh;
  bool _loginSyncScheduled = false;

  @override
  void initState() {
    super.initState();
    _authBloc = AuthBloc()..add(const AuthSessionRestoreRequested());
    _appRouter = createAppRouter(_authBloc);
    // До первого кадра сессия ещё не восстановлена, редирект ведёт на вход.
    _onLogin = ValueNotifier(true);
    _appRouter.router.routerDelegate.addListener(_scheduleLoginSync);
  }

  bool _routeIsLogin() {
    return _appRouter.router.routerDelegate.currentConfiguration.uri.path ==
        RoutePaths.login;
  }

  void _scheduleLoginSync() {
    if (_loginSyncScheduled) return;
    _loginSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loginSyncScheduled = false;
      if (!mounted) return;
      final onLogin = _routeIsLogin();
      if (_onLogin.value != onLogin) {
        _onLogin.value = onLogin;
      }
    });
  }

  @override
  void dispose() {
    _mailBackgroundRefresh?.cancel();
    _calendarBackgroundRefresh?.cancel();
    _tasksBackgroundRefresh?.cancel();
    _appRouter.router.routerDelegate.removeListener(_scheduleLoginSync);
    _onLogin.dispose();
    _appRouter.dispose();
    _authBloc.close();
    super.dispose();
  }

  void _scheduleMailBackgroundRefresh(BuildContext context) {
    _mailBackgroundRefresh?.cancel();
    _mailBackgroundRefresh = Timer(const Duration(milliseconds: 450), () {
      if (!context.mounted) return;
      context.read<MailBloc>().add(const MailInboxRefreshRequested());
    });
  }

  void _scheduleCalendarBackgroundRefresh(BuildContext context) {
    _calendarBackgroundRefresh?.cancel();
    _calendarBackgroundRefresh = Timer(const Duration(milliseconds: 450), () {
      if (!context.mounted) return;
      context.read<CalendarBloc>().add(const CalendarEventsRefreshRequested());
    });
  }

  void _scheduleTasksBackgroundRefresh(BuildContext context) {
    _tasksBackgroundRefresh?.cancel();
    _tasksBackgroundRefresh = Timer(const Duration(milliseconds: 450), () {
      if (!context.mounted) return;
      context.read<TasksBloc>().add(const TasksBoardLoadRequested());
    });
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) =>
              ThemeBloc(storage: GetStorage(_themeStorageBox))
                ..add(const ThemeLoadRequested()),
        ),
        BlocProvider(create: (_) => NotificationsBloc()),
        // BlocProvider.value — не создаём новый блок, используем _authBloc
        // из initState, который уже передан в GoRouter.
        BlocProvider.value(value: _authBloc),
        BlocProvider(create: (_) => TasksBloc()),
        BlocProvider(create: (_) => MailBloc()),
        BlocProvider(
          create: (_) => CalendarBloc(storage: GetStorage(_themeStorageBox)),
        ),
        BlocProvider(create: (_) => AnalyticsBloc()),
      ],
      child: MultiBlocListener(
        listeners: [
          // Auth управляет временем жизни персональных данных и подключений.
          BlocListener<AuthBloc, AuthState>(
            listenWhen: (previous, current) =>
                (current is AuthAuthenticated &&
                    previous is! AuthAuthenticated) ||
                (current is AuthUnauthenticated &&
                    previous is! AuthUnauthenticated),
            listener: (context, authState) {
              final notif = context.read<NotificationsBloc>();
              if (authState is AuthAuthenticated) {
                notif.add(
                  NotificationsConnectRequested(ownerEmail: authState.email),
                );
                context.read<MailBloc>().add(const MailInboxLoadRequested());
                context.read<TasksBloc>().add(const TasksBoardLoadRequested());
                context.read<CalendarBloc>().add(
                  CalendarOwnerConfigured(
                    email: authState.email,
                    displayName: authState.user.label,
                  ),
                );
                context.read<CalendarBloc>().add(
                  const CalendarEventsLoadRequested(),
                );
              } else if (authState is AuthUnauthenticated) {
                notif.add(const NotificationsDisconnectRequested());
                notif.add(const NotificationsClearAllRequested());
                context.read<TasksBloc>().add(const TasksBoardCleared());
                context.read<MailBloc>().add(const MailSessionCleared());
                context.read<CalendarBloc>().add(
                  const CalendarSessionCleared(),
                );
                context.read<AnalyticsBloc>().add(
                  const AnalyticsSessionCleared(),
                );
              }
            },
          ),
          // Notifications → Mail / Calendar
          BlocListener<NotificationsBloc, NotificationsState>(
            listenWhen: (previous, current) =>
                previous.lastIncoming?.id != current.lastIncoming?.id &&
                current.lastIncoming != null,
            listener: (context, notifState) {
              final latest = notifState.lastIncoming;
              if (latest == null) return;
              if (latest.category == AppNotificationCategory.newMail) {
                DdtToast.show(
                  title: latest.title,
                  message: latest.body,
                  type: ToastType.info,
                  duration: const Duration(seconds: 5),
                  onTap: latest.opensObject
                      ? () => requestNotificationLaunch(latest)
                      : null,
                );
              }
              switch (latest.category) {
                case AppNotificationCategory.newMail:
                case AppNotificationCategory.mailUpdated:
                  _scheduleMailBackgroundRefresh(context);
                case AppNotificationCategory.calendarUpdated:
                case AppNotificationCategory.calendarReminder:
                  _scheduleCalendarBackgroundRefresh(context);
                case AppNotificationCategory.taskAssigned:
                case AppNotificationCategory.taskUpdated:
                  _scheduleTasksBackgroundRefresh(context);
                case AppNotificationCategory.system:
                  break;
              }
            },
          ),
          BlocListener<NotificationsBloc, NotificationsState>(
            listenWhen: (previous, current) =>
                previous.reconnecting &&
                current.connected &&
                !current.reconnecting,
            listener: (context, _) {
              _scheduleMailBackgroundRefresh(context);
              _scheduleCalendarBackgroundRefresh(context);
              _scheduleTasksBackgroundRefresh(context);
            },
          ),
        ],
        child: DdtScaleScope(
          builder: (context, child) => BlocBuilder<ThemeBloc, ThemeState>(
            buildWhen: (previous, current) =>
                previous.mode != current.mode ||
                previous.snowEnabled != current.snowEnabled,
            builder: (context, themeState) => ToastificationWrapper(
              config: ToastificationConfig(
                alignment: Alignment.topRight,
                itemWidth: 380,
                maxToastLimit: 5,
                animationDuration: const Duration(milliseconds: 320),
                marginBuilder: (context, alignment) {
                  final gap = DdtTheme.shellSizeOf(context, DdtTheme.spacing);
                  final atBottom =
                      alignment.resolve(Directionality.of(context)).y >= 0.5;
                  if (atBottom) {
                    return EdgeInsets.only(right: gap, bottom: gap);
                  }
                  return EdgeInsets.only(
                    top:
                        MediaQuery.paddingOf(context).top +
                        DdtTheme.shellSizeOf(context, 88),
                    right: gap,
                  );
                },
              ),
              child: MaterialApp.router(
                routerConfig: _appRouter.router,
                title: 'Ctatyc',
                locale: ddtPickerLocale,
                supportedLocales: const [ddtPickerLocale],
                localizationsDelegates: const [
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                theme: DdtTheme.light(),
                darkTheme: DdtTheme.dark(),
                themeMode: themeState.mode,
                scrollBehavior: const DdtScrollBehavior(),
                builder: (context, child) {
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      ValueListenableBuilder<bool>(
                        valueListenable: _onLogin,
                        builder: (context, onLogin, _) =>
                            LoginBackground(appBackdrop: !onLogin),
                      ),
                      if (ddtSnowEnabled && themeState.snowEnabled)
                        const IgnorePointer(child: DdtSnowLayer(back: true)),
                      // Страница не перерисовывается вместе со снегом.
                      RepaintBoundary(
                        child: Material(
                          type: MaterialType.transparency,
                          child: DefaultTextStyle(
                            style: DdtTypography.style(
                              size: DdtTypography.bodySize,
                              color: DdtTheme.textPrimary(context),
                            ),
                            child: NotificationLaunchListener(
                              child: child ?? const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                      if (ddtSnowEnabled && themeState.snowEnabled)
                        const IgnorePointer(child: DdtSnowLayer(back: false)),
                      const CalendarEventNoticeStack(),
                    ],
                  );
                },
                debugShowCheckedModeBanner: false,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
