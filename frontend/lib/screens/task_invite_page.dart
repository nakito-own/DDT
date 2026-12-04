import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tasks_view_mode.dart';
import '../router/route_paths.dart';
import '../services/task_access_api.dart';
import '../theme/ddt_theme.dart';
import '../theme/ddt_typography.dart';

/// Принимает ссылку-приглашение и открывает очередь владельца.
class TaskInvitePage extends StatefulWidget {
  const TaskInvitePage({super.key, required this.token});

  final String token;

  @override
  State<TaskInvitePage> createState() => _TaskInvitePageState();
}

class _TaskInvitePageState extends State<TaskInvitePage> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _accept();
  }

  Future<void> _accept() async {
    try {
      final queue = await taskAccessApi.acceptInvite(widget.token);
      notifyTaskAccessChanged();
      if (!mounted) return;
      context.go(
        TasksViewMode.list.routePathForOwner(queue.ownerId.toString()),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: error == null
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    error,
                    textAlign: TextAlign.center,
                    style: DdtTheme.style(fontSize: DdtTypography.bodySize),
                  ),
                  const SizedBox(height: 16),
                  Button(
                    text: 'К моим задачам',
                    onPressed: () => context.go(RoutePaths.tasksList),
                    borderRadius: DdtTheme.radius,
                  ),
                ],
              ),
      ),
    );
  }
}
