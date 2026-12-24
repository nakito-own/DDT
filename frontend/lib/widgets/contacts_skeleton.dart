import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../theme/ddt_theme.dart';
import 'analytics_charts.dart';
import 'ddt_adaptive.dart';
import 'ddt_scroll_edge_fade.dart';
import 'ddt_section_sidebar.dart';
import 'ddt_shell_metrics.dart';

/// Contacts layout placeholder with the same shimmer plates as dashboards.
class ContactsPageSkeleton extends StatelessWidget {
  const ContactsPageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return DdtAdaptiveSectionColumns(
      sheetTitle: 'Каталоги',
      sidebar: const _ContactsSidebarSkeleton(),
      body: DdtAdaptive.isCompact(context)
          ? const ContactsListSkeleton()
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Expanded(flex: 8, child: ContactsListSkeleton()),
                SizedBox(width: 8.w),
                const Expanded(flex: 9, child: ContactsDetailSkeleton()),
              ],
            ),
    );
  }
}

class ContactsListSkeleton extends StatelessWidget {
  const ContactsListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final top = DdtShellMetrics.maybeOf(context)?.contentInsetTop ?? 0;
    final bottom = DdtScrollEdgeFade.listBottomPadding(context);
    final tileExtent = 64.h + 8.h;

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height;
        final count = math.max(12, (available / tileExtent).ceil() + 2);
        return ListView.separated(
          padding: EdgeInsets.fromLTRB(0, top + 44.h, 0, bottom),
          itemCount: count,
          separatorBuilder: (_, _) => SizedBox(height: 8.h),
          itemBuilder: (_, _) => const _ContactTileSkeleton(),
        );
      },
    );
  }
}

/// Mirrors the loaded contact card: header, actions, fields, structure.
class ContactsDetailSkeleton extends StatelessWidget {
  const ContactsDetailSkeleton({super.key, this.includeTopInset = true});

  final bool includeTopInset;

  @override
  Widget build(BuildContext context) {
    final top = includeTopInset
        ? (DdtShellMetrics.maybeOf(context)?.contentInsetTop ?? 0)
        : 0.0;
    final bottom = DdtScrollEdgeFade.listBottomPadding(context);

    return ListView(
      padding: EdgeInsets.fromLTRB(4.w, top, 4.w, bottom),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnalyticsSkeletonFill(
              height: 94.w,
              width: 94.w,
              radius: BorderRadius.circular(18.r),
            ),
            SizedBox(width: 14.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnalyticsSkeletonFill(height: 18.h, width: 240.w),
                  SizedBox(height: 6.h),
                  AnalyticsSkeletonFill(height: 12.h, width: 88.w),
                  SizedBox(height: 8.h),
                  AnalyticsSkeletonFill(height: 14.h, width: 160.w),
                  SizedBox(height: 6.h),
                  AnalyticsSkeletonFill(height: 12.h, width: 200.w),
                  SizedBox(height: 6.h),
                  AnalyticsSkeletonFill(height: 12.h, width: 170.w),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: 16.h),
        Row(
          children: [
            Expanded(
              child: AnalyticsSkeletonFill(
                height: 36.h,
                radius: DdtTheme.inputControlBorderRadius,
              ),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: AnalyticsSkeletonFill(
                height: 36.h,
                radius: DdtTheme.inputControlBorderRadius,
              ),
            ),
          ],
        ),
        SizedBox(height: 16.h),
        for (var i = 0; i < 4; i++) const _InfoRowSkeleton(),
        SizedBox(height: 16.h),
        AnalyticsSkeletonFill(height: 16.h, width: 110.w),
        SizedBox(height: 12.h),
        for (var i = 0; i < 5; i++) const _OrgPersonSkeleton(),
      ],
    );
  }
}

class _ContactsSidebarSkeleton extends StatelessWidget {
  const _ContactsSidebarSkeleton();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height;
        final count = math.max(14, (available / 40.h).ceil() + 2);
        return DdtSectionSidebarPane(
          extraTopFade: 36.h,
          listTopGap: 6.h,
          pinned: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnalyticsSkeletonFill(height: 32.h),
              SizedBox(height: DdtSectionSidebar.afterPrimaryButtonGap),
              AnalyticsSkeletonFill(height: 18.h, width: 120.w),
              SizedBox(height: DdtSectionSidebar.afterTitleGap),
              AnalyticsSkeletonFill(height: 36.h),
            ],
          ),
          children: [
            for (var i = 0; i < count; i++)
              Padding(
                padding: EdgeInsets.only(bottom: 8.h),
                child: AnalyticsSkeletonFill(height: 32.h),
              ),
          ],
        );
      },
    );
  }
}

class _ContactTileSkeleton extends StatelessWidget {
  const _ContactTileSkeleton();

  @override
  Widget build(BuildContext context) {
    return DdtTheme.taskCardGlass(
      context: context,
      padding: EdgeInsets.all(12.w),
      child: Row(
        children: [
          AnalyticsSkeletonFill(
            height: 40.w,
            width: 40.w,
            radius: BorderRadius.circular(10.r),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnalyticsSkeletonFill(height: 14.h, width: 180.w),
                SizedBox(height: 8.h),
                AnalyticsSkeletonFill(height: 12.h, width: 140.w),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRowSkeleton extends StatelessWidget {
  const _InfoRowSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: AnalyticsSkeletonFill(
        height: 52.h,
        radius: BorderRadius.circular(10.r),
      ),
    );
  }
}

class _OrgPersonSkeleton extends StatelessWidget {
  const _OrgPersonSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6.h),
      child: Row(
        children: [
          AnalyticsSkeletonFill(
            height: 32.w,
            width: 32.w,
            radius: BorderRadius.circular(8.r),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnalyticsSkeletonFill(height: 13.h, width: 180.w),
                SizedBox(height: 6.h),
                AnalyticsSkeletonFill(height: 11.h, width: 120.w),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
