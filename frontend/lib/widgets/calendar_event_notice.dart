import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:intl/intl.dart';
import 'package:toastification/toastification.dart';
import 'package:url_launcher/url_launcher.dart';

import '../blocs/notifications/notifications_bloc.dart';
import '../models/app_notification.dart';
import '../models/calendar_meeting_link.dart';
import '../theme/ddt_icons.dart';
import '../theme/ddt_theme.dart';
import '../theme/ddt_typography.dart';
import '../utils/calendar_body_html.dart';
import '../utils/notification_navigation.dart';
import 'ddt_icon.dart';

/// Напоминания о мероприятиях через toastification, справа снизу.
/// Закрываются только крестиком.
class CalendarEventNoticeStack extends StatefulWidget {
  const CalendarEventNoticeStack({super.key});

  @override
  State<CalendarEventNoticeStack> createState() =>
      _CalendarEventNoticeStackState();
}

class _CalendarEventNoticeStackState extends State<CalendarEventNoticeStack> {
  final Map<String, String> _toastIds = {};

  void _onState(NotificationsState state) {
    final latest = state.lastIncoming;
    if (state.items.isEmpty && latest == null) {
      _dismissAll();
      return;
    }
    if (latest == null || latest.silent || !latest.isCalendarReminder) return;
    _show(latest);
  }

  void _show(AppNotification notification) {
    final previous = _toastIds.remove(notification.id);
    if (previous != null) {
      toastification.dismissById(previous, showRemoveAnimation: false);
    }
    final item = toastification.showCustom(
      context: context,
      alignment: Alignment.bottomRight,
      autoCloseDuration: null,
      builder: (context, item) => _CalendarEventNoticeCard(
        notification: notification,
        onClose: () {
          _toastIds.remove(notification.id);
          toastification.dismissById(item.id);
        },
      ),
    );
    _toastIds[notification.id] = item.id;
  }

  void _dismissAll() {
    final ids = _toastIds.values.toList();
    _toastIds.clear();
    for (final id in ids) {
      toastification.dismissById(id, showRemoveAnimation: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<NotificationsBloc, NotificationsState>(
      listenWhen: (previous, current) =>
          previous.lastIncoming?.id != current.lastIncoming?.id ||
          (current.items.isEmpty && previous.items.isNotEmpty),
      listener: (context, state) => _onState(state),
      child: const SizedBox.shrink(),
    );
  }
}

class _CalendarEventNoticeCard extends StatelessWidget {
  const _CalendarEventNoticeCard({
    required this.notification,
    required this.onClose,
  });

  final AppNotification notification;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final event = notification.calendarEvent;
    final subject = (event?.subject.trim().isNotEmpty ?? false)
        ? event!.subject.trim()
        : notification.title;
    final reason = notification.title.trim();
    final showReason = reason.isNotEmpty && reason != subject;
    final place = locationWithoutLinks(event?.location);
    final link = meetingLinkFor(location: event?.location, html: event?.agenda);
    final when = _whenLabel(event?.start ?? notification.focusAt, event?.end);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        openAppNotification(context, notification);
        onClose();
      },
      child: Padding(
        padding: EdgeInsets.only(top: 10.h),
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
          child: DdtTheme.notificationGlass(
            context: context,
            padding: EdgeInsets.fromLTRB(14.w, 10.h, 8.w, 14.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(top: 6.h),
                        child: Text(
                          subject,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: DdtTheme.style(
                            fontSize: DdtTypography.bodyLargeSize,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            color: DdtTheme.taskCardTextPrimary(context),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Закрыть',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: BoxConstraints.tightFor(
                        width: 28.r,
                        height: 28.r,
                      ),
                      onPressed: onClose,
                      icon: DdtIcon(
                        DdtIcons.close,
                        size: 18.r,
                        color: DdtTheme.taskCardIconMuted(context),
                      ),
                    ),
                  ],
                ),
                if (showReason) ...[
                  SizedBox(height: 2.h),
                  Text(
                    reason,
                    style: DdtTheme.style(
                      fontSize: DdtTypography.labelSize,
                      height: 1.35,
                      color: DdtTheme.taskCardTextSecondary(context),
                    ),
                  ),
                ],
                if (when != null) ...[
                  SizedBox(height: 8.h),
                  Text(
                    when,
                    style: DdtTheme.style(
                      fontSize: DdtTypography.bodySize,
                      height: 1.35,
                      color: DdtTheme.taskCardTextPrimary(context),
                    ),
                  ),
                ],
                if ((place != null && place.isNotEmpty) || link != null) ...[
                  SizedBox(height: 8.h),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (place != null && place.isNotEmpty)
                        Expanded(
                          child: Text(
                            place,
                            style: DdtTheme.style(
                              fontSize: DdtTypography.bodySize,
                              fontWeight: FontWeight.w500,
                              height: 1.35,
                              color: DdtTheme.taskCardTextPrimary(context),
                            ),
                          ),
                        ),
                      if (link != null) ...[
                        if (place != null && place.isNotEmpty)
                          SizedBox(width: 8.w),
                        _JoinButton(link: link),
                      ],
                    ],
                  ),
                ],
                if (event != null && event.hasAgenda) ...[
                  SizedBox(height: 10.h),
                  Text(
                    'Повестка',
                    style: DdtTheme.style(
                      fontSize: DdtTypography.labelSize,
                      fontWeight: FontWeight.w600,
                      color: DdtTheme.taskCardTextSecondary(context),
                    ),
                  ),
                  SizedBox(height: 4.h),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: 180.h),
                    child: SingleChildScrollView(
                      child: event.agendaType == 'html'
                          ? _AgendaHtml(html: event.agenda)
                          : Text(
                              event.agenda.trim(),
                              style: DdtTheme.style(
                                fontSize: DdtTypography.bodySize,
                                height: 1.45,
                                color: DdtTheme.taskCardTextPrimary(context),
                              ),
                            ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JoinButton extends StatelessWidget {
  const _JoinButton({required this.link});

  final CalendarMeetingLink link;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      borderRadius: DdtTheme.radius,
      child: InkWell(
        borderRadius: DdtTheme.radius,
        onTap: () => _openUrl(link.url),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (link.asset.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(4.r),
                  child: Image.asset(
                    link.asset,
                    width: 16.w,
                    height: 16.w,
                    fit: BoxFit.contain,
                  ),
                )
              else
                DdtIcon(DdtIcons.link, size: 14.sp, color: Colors.white),
              SizedBox(width: 8.w),
              Text(
                'Подключиться',
                style: DdtTheme.style(
                  fontSize: DdtTypography.bodySize,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                  color: Colors.white,
                ),
              ),
              SizedBox(width: 8.w),
              DdtIcon(DdtIcons.arrowUpRight, size: 13.sp, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

class _AgendaHtml extends StatelessWidget {
  const _AgendaHtml({required this.html});

  final String html;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = DdtTheme.taskCardTextPrimary(context);
    final link = _cssColor(DdtTheme.primaryColor);
    return HtmlWidget(
      adaptCalendarBodyHtml(html, isDark: isDark),
      textStyle: DdtTheme.style(
        fontSize: DdtTypography.bodySize,
        height: 1.45,
        color: color,
      ),
      onTapUrl: _openUrl,
      customStylesBuilder: (element) {
        switch (element.localName) {
          case 'a':
            return {'color': link, 'text-decoration': 'underline'};
          case 'p':
            return {'margin-top': '0', 'margin-bottom': '0.65em'};
          default:
            return null;
        }
      },
    );
  }
}

Future<bool> _openUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

String _cssColor(Color color) {
  final value = color.toARGB32() & 0xFFFFFF;
  return '#${value.toRadixString(16).padLeft(6, '0')}';
}

const _weekdays = [
  'Понедельник',
  'Вторник',
  'Среда',
  'Четверг',
  'Пятница',
  'Суббота',
  'Воскресенье',
];

const _months = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];

String? _whenLabel(DateTime? start, DateTime? end) {
  final localStart = start?.toLocal();
  if (localStart == null) return null;
  final time = DateFormat('HH:mm');
  final head =
      '${_weekdays[localStart.weekday - 1]}, ${localStart.day} ${_months[localStart.month - 1]}';
  final localEnd = end?.toLocal();
  if (localEnd == null) return '$head, ${time.format(localStart)}';
  final sameDay =
      localStart.year == localEnd.year &&
      localStart.month == localEnd.month &&
      localStart.day == localEnd.day;
  if (sameDay) {
    return '$head, ${time.format(localStart)} — ${time.format(localEnd)}';
  }
  final endHead =
      '${_weekdays[localEnd.weekday - 1]}, ${localEnd.day} ${_months[localEnd.month - 1]}';
  return '$head, ${time.format(localStart)} — $endHead, ${time.format(localEnd)}';
}
