import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/connection/requests.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/dns_queries.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'card.dart';
import 'current_outbound.dart';
import 'detail_header.dart';

/// Enough to fill the tallest card several times over; the full feed is a
/// tap away.
const _maxFeedRows = 100;
const _midTableWidth = 620.0;
const _wideTableWidth = 880.0;
const _cellInset = 8.0;
const _headerHeight = 32.0;
const _minRows = 3;

double connectionsTableMinHeight(double scale) =>
    (DashboardDetailHeader.height +
        DashboardDetailHeader.preferredRowHeight * _minRows) *
    scale;

enum DashboardFeed {
  connections,
  requests,
  dns;

  String get label => switch (this) {
    connections => currentAppLocalizations.liveConnections,
    requests => currentAppLocalizations.recentRequests,
    dns => PageLabel.dns.label,
  };
}

void openDashboardFeed(BuildContext context, DashboardFeed feed) {
  showSnapSheet(
    context,
    initialScrollOffset: feed == DashboardFeed.connections
        ? 0
        : double.maxFinite,
    builder: (_, controller) => NestedPagedSheet(
      builder: (_) => switch (feed) {
        DashboardFeed.connections => RequestsView(
          scrollController: controller,
          initialFeed: RequestFeed.live,
        ),
        DashboardFeed.requests => RequestsView(
          scrollController: controller,
          initialFeed: RequestFeed.recent,
        ),
        DashboardFeed.dns => DnsQueriesView(scrollController: controller),
      },
    ),
  );
}

/// Polls the live connections while the dashboard is shown: the whole list
/// while its table is open, only the count otherwise.
mixin ConnectionsPolling<T extends ConsumerStatefulWidget>
    on
        ConsumerState<T>,
        WidgetsBindingObserver,
        ActivePollingMixin<T>,
        RouteMotionHoldMixin<T> {
  final connectionCount = ValueNotifier(0);
  List<TrackerInfo> connections = const [];
  var tcpCount = 0;
  var udpCount = 0;

  bool get pollsConnections;

  Widget feedCount(DashboardFeed feed, Widget Function(int) builder) =>
      switch (feed) {
        DashboardFeed.connections => ValueListenableBuilder(
          valueListenable: connectionCount,
          builder: (_, count, _) => builder(count),
        ),
        DashboardFeed.requests || DashboardFeed.dns => _ThrottledCount(
          key: ValueKey(feed),
          provider: feed == DashboardFeed.requests
              ? requestCountProvider
              : dnsQueryCountProvider,
          builder: builder,
        ),
      };

  CoreController get _core => ref.read(coreHandlerProvider);

  @override
  Duration get pollInterval => Duration(seconds: pollsConnections ? 1 : 2);

  @override
  void dispose() {
    connectionCount.dispose();
    super.dispose();
  }

  @override
  Future<void> poll(PollGuard isCurrent) async {
    if (ref.read(coreStatusProvider) != CoreStatus.connected) {
      connectionCount.value = 0;
      if (connections.isNotEmpty && isCurrent()) {
        updateWhenRouteSettled(
          () => setState(() {
            connections = const [];
            tcpCount = 0;
            udpCount = 0;
          }),
        );
      }
      return;
    }
    try {
      if (pollsConnections) {
        final next = [...await _core.getConnections()];
        if (!isCurrent()) return;
        next.sort((a, b) => b.start.compareTo(a.start));
        final tcp = next
            .where((item) => item.metadata.network.toLowerCase() == 'tcp')
            .length;
        connectionCount.value = next.length;
        updateWhenRouteSettled(
          () => setState(() {
            connections = next;
            tcpCount = tcp;
            udpCount = next.length - tcp;
          }),
        );
      } else {
        final count = await _core.getConnectionCount();
        if (!isCurrent()) return;
        connectionCount.value = count;
      }
    } catch (error) {
      commonPrint.log(
        'dashboard connections error: $error',
        logLevel: coreFailureLogLevel(error),
      );
    }
  }
}

/// Follows a counter the Core moves per event, at the cadence the feed's own
/// list repaints at.
class _ThrottledCount extends ConsumerStatefulWidget {
  const _ThrottledCount({
    super.key,
    required this.provider,
    required this.builder,
  });

  final ProviderListenable<int> provider;
  final Widget Function(int count) builder;

  @override
  ConsumerState<_ThrottledCount> createState() => _ThrottledCountState();
}

class _ThrottledCountState extends ConsumerState<_ThrottledCount> {
  late var _count = ref.read(widget.provider);
  late var _latest = _count;
  Timer? _repaint;
  var _active = true;

  @override
  void initState() {
    super.initState();
    ref.listenManual(widget.provider, (_, next) {
      _latest = next;
      if (!_active) {
        return;
      }
      _repaint ??= Timer(renderThrottleDuration, _showLatest);
    });
  }

  void _showLatest() {
    _repaint = null;
    setState(() => _count = _latest);
  }

  // A card can stay deactivated across timer ticks; a repaint there throws.
  @override
  void deactivate() {
    _active = false;
    _repaint?.cancel();
    _repaint = null;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _active = true;
    _count = _latest;
  }

  @override
  void dispose() {
    _repaint?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_count);
}

class ConnectionsTableCard extends ConsumerStatefulWidget {
  const ConnectionsTableCard({super.key});

  @override
  ConsumerState<ConnectionsTableCard> createState() =>
      _ConnectionsTableCardState();
}

class _ConnectionsTableCardState extends ConsumerState<ConnectionsTableCard>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<ConnectionsTableCard>,
        RouteMotionHoldMixin<ConnectionsTableCard>,
        ConnectionsPolling<ConnectionsTableCard> {
  var _feed = DashboardFeed.connections;
  var _expanded = false;
  List<TrackerInfo> _requests = const [];
  List<DnsQuery> _queries = const [];
  Timer? _snapshot;

  @override
  bool get pollsConnections => _feed == DashboardFeed.connections;

  @override
  void initState() {
    super.initState();
    _takeSnapshot();
    ref.listenManual(
      requestsProvider.select((state) => state.revision),
      (_, _) => _scheduleSnapshot(DashboardFeed.requests),
    );
    ref.listenManual(
      dnsQueriesProvider.select((state) => state.revision),
      (_, _) => _scheduleSnapshot(DashboardFeed.dns),
    );
  }

  @override
  void dispose() {
    _snapshot?.cancel();
    super.dispose();
  }

  void _scheduleSnapshot(DashboardFeed feed) {
    if (feed != _feed) return;
    _snapshot ??= Timer(renderThrottleDuration, () {
      _snapshot = null;
      if (mounted) updateWhenRouteSettled(() => setState(_takeSnapshot));
    });
  }

  void _takeSnapshot() {
    switch (_feed) {
      case DashboardFeed.requests:
        _requests = ref.read(requestsProvider).list.reversed.toList();
      case DashboardFeed.dns:
        _queries = ref.read(dnsQueriesProvider).list.reversed.toList();
      case DashboardFeed.connections:
        break;
    }
  }

  void _select(DashboardFeed feed) {
    if (feed == _feed) return;
    setState(() {
      _feed = feed;
      if (feed != DashboardFeed.connections) {
        connections = const [];
      }
      _takeSnapshot();
    });
    if (feed == DashboardFeed.connections) {
      stopPolling();
      startPolling();
    }
  }

  Widget _feedLink(DashboardFeed feed) {
    final style = DashboardText.label(context);
    return PressSurface(
      fill: Colors.transparent,
      shape: AppShape.sm,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      onPressed: () => _select(feed),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Flexible(
            child: TooltipText(
              text: Text(
                feed.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ),
          feedCount(feed, (count) => Text(dashboardCount(count), style: style)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scale = DashboardDensityScope.scaleOf(context);
    final appLocalizations = context.appLocalizations;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth / scale;
        final wide = width >= _wideTableWidth;
        final live = _feed == DashboardFeed.connections;
        final preview = live && !wide && !_expanded;
        final headers =
            DashboardDetailHeader.height + (preview ? 0 : _headerHeight);
        final rowHeight = DashboardDetailHeader.rowHeight(
          constraints.maxHeight - headers * scale,
          scale,
        );
        final actions = ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.56),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (live && wide && connections.isNotEmpty)
                for (final label in ['TCP $tcpCount', 'UDP $udpCount'])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12),
                    child: Text(label, style: DashboardText.label(context)),
                  ),
              for (final feed in DashboardFeed.values)
                if (feed != _feed)
                  Flexible(key: ValueKey(feed), child: _feedLink(feed)),
              if (live && !wide)
                DashboardIconButton(
                  glyph: preview ? AppGlyphs.sort : AppGlyphs.chevronUp,
                  tooltip: preview
                      ? appLocalizations.sort
                      : appLocalizations.showLess,
                  onPressed: () => setState(() => _expanded = !_expanded),
                ),
            ],
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            feedCount(
              _feed,
              (count) => DashboardDetailHeader(
                title: _feed.label,
                count: count,
                countLabel: live && !wide && connections.isNotEmpty
                    ? '$count · TCP $tcpCount · UDP $udpCount'
                    : null,
                actions: actions,
                onPressed: () => openDashboardFeed(context, _feed),
              ),
            ),
            Expanded(
              child: switch (_feed) {
                DashboardFeed.connections ||
                DashboardFeed.requests => _Table<TrackerInfo>(
                  key: ValueKey(_feed),
                  tableId: live
                      ? 'dashboard.connections'
                      : 'dashboard.requests',
                  items: live ? connections : _requests,
                  rowHeight: rowHeight,
                  preview: preview,
                  columns: live
                      ? _connectionColumns(context, width, preview: preview)
                      : _requestColumns(context),
                  showDetail: (context, item) => showTrackerInfoDetail(
                    context,
                    item,
                    appLocalizations.details(
                      live
                          ? appLocalizations.connection
                          : appLocalizations.request,
                    ),
                  ),
                ),
                DashboardFeed.dns => _Table<DnsQuery>(
                  key: const ValueKey(DashboardFeed.dns),
                  tableId: 'dashboard.dns',
                  items: _queries,
                  rowHeight: rowHeight,
                  columns: _dnsColumns(context),
                  showDetail: showDnsQueryDetail,
                ),
              },
            ),
          ],
        );
      },
    );
  }
}

class _Table<T> extends ConsumerStatefulWidget {
  const _Table({
    super.key,
    required this.tableId,
    required this.items,
    required this.rowHeight,
    required this.columns,
    required this.showDetail,
    this.preview = false,
  });

  final String tableId;
  final List<T> items;
  final double rowHeight;
  final List<RecordColumn<T>> columns;
  final void Function(BuildContext, T) showDetail;
  final bool preview;

  @override
  ConsumerState<_Table<T>> createState() => _TableState<T>();
}

class _TableState<T> extends ConsumerState<_Table<T>>
    with TableColumnWidthsMixin<_Table<T>> {
  final _sorter = RecordSorter<T>();
  RecordSort? _sort;

  @override
  String get tableId => widget.tableId;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final rowHeight = widget.rowHeight;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = widget.columns;
        final layouts = [for (final column in columns) column.layout];
        final widths = tableColumnWidths(
          layouts,
          constraints.maxWidth,
          widget.preview ? const {} : columnWidths,
        );
        final sorted = _sorter.sort(
          widget.items,
          columns,
          widget.preview ? null : _sort,
        );
        final items = sorted.length > _maxFeedRows
            ? sorted.sublist(0, _maxFeedRows)
            : sorted;
        final headerStyle = AppTextStyle.caption1
            .of(context, emphasized: true)
            .copyWith(color: colorScheme.onSurfaceVariant);
        final headerHeight =
            _headerHeight * DashboardDensityScope.scaleOf(context);
        final rule = BoxDecoration(
          border: Border(bottom: Divider.createBorderSide(context)),
        );
        final body = PrismListView(
          primary: false,
          padding: EdgeInsets.zero,
          itemExtent: rowHeight,
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            final cells = DefaultTextStyle.merge(
              style: AppTextStyle.footnote.of(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: TableCells(
                columns: layouts,
                widths: widths,
                height: rowHeight,
                inset: widget.preview ? 0 : _cellInset,
                cells: [
                  for (final column in columns)
                    if (widget.preview && !column.layout.end)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: column.cell(context, item),
                      )
                    else
                      column.cell(context, item),
                ],
              ),
            );
            return DecoratedBox(
              decoration: rule,
              child: PressSurface(
                fill: Colors.transparent,
                shape: AppShape.sm,
                onPressed: () => widget.showDetail(context, item),
                child: cells,
              ),
            );
          },
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.preview)
              DecoratedBox(
                decoration: rule,
                child: TableColumnResizer(
                  columns: layouts,
                  widths: widths,
                  onResize: (boundary, delta) =>
                      resizeColumn(layouts, widths, boundary, delta),
                  onResizeEnd: saveColumnWidths,
                  onReset: resetColumnWidths,
                  child: TableCells(
                    columns: layouts,
                    widths: widths,
                    height: headerHeight,
                    inset: 0,
                    cells: [
                      for (final column in columns)
                        RecordHeaderCell(
                          label: column.layout.label,
                          end: column.layout.end,
                          style: headerStyle,
                          inset: _cellInset,
                          descending: _sort?.columnId == column.id
                              ? _sort?.descending
                              : null,
                          onTap: column.sortKey == null
                              ? null
                              : () => setState(
                                  () => _sort = nextRecordSort(_sort, column),
                                ),
                        ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        context.appLocalizations.noData,
                        style: DashboardText.label(context),
                      ),
                    )
                  : body,
            ),
          ],
        );
      },
    );
  }
}

TextStyle _muted(BuildContext context) =>
    TextStyle(color: context.colorScheme.onSurfaceVariant);

class _Muted extends StatelessWidget {
  const _Muted(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: _muted(context));
  }
}

class _Number extends StatelessWidget {
  const _Number(this.text, {this.muted = false});

  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontFeatures: const [FontFeature.tabularFigures()],
        color: muted ? context.colorScheme.onSurfaceVariant : null,
      ),
    );
  }
}

class _Source extends StatelessWidget {
  const _Source(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final letter = name.characters.firstOrNull ?? '?';
    return Row(
      spacing: 8,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: ShapeDecoration(
            color: DashboardColors.of(context).tone2,
            shape: AppShape.all(7),
          ),
          child: Center(
            child: Text(
              letter,
              style: AppTextStyle.caption2
                  .of(context, emphasized: true)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
          ),
        ),
        Flexible(
          child: Text(
            name.isEmpty ? '—' : name,
            style: AppTextStyle.footnote.of(context, emphasized: true),
          ),
        ),
      ],
    );
  }
}

class _Exit extends ConsumerWidget {
  const _Exit(this.info);

  final TrackerInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exit = info.chains.firstOrNull ?? '';
    return EmojiText(
      exit.isEmpty ? '—' : dashboardNodeLabel(ref, exit),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: isBuiltinOutbound(exit) ? _muted(context) : null,
    );
  }
}

String _timeOf(DateTime time) => time.showTime.trim();

String _ruleKey(TrackerInfo info) =>
    '${info.rule} ${info.rulePayload}'.toLowerCase();

String _exitKey(TrackerInfo info) =>
    (info.chains.firstOrNull ?? '').toLowerCase();

List<RecordColumn<TrackerInfo>> _connectionColumns(
  BuildContext context,
  double width, {
  required bool preview,
}) {
  final appLocalizations = context.appLocalizations;
  final mid = width >= _midTableWidth;
  final wide = width >= _wideTableWidth;
  return [
    if (!preview)
      RecordColumn(
        TableColumn('source', appLocalizations.source, width: wide ? 160 : 140),
        cell: (_, info) => _Source(info.metadata.process),
        sortKey: (info) => info.metadata.process.toLowerCase(),
      ),
    RecordColumn(
      TableColumn(
        'target',
        appLocalizations.target,
        flex: preview
            ? 2.1
            : wide
            ? 1.3
            : 1,
      ),
      cell: (_, info) => TrackerTargetText(info),
      sortKey: (info) => info.title.toLowerCase(),
    ),
    if (preview || mid)
      RecordColumn(
        preview
            ? TableColumn('protocol', appLocalizations.protocol, flex: 0.8)
            : TableColumn(
                'protocol',
                appLocalizations.protocol,
                width: wide ? 52 : 46,
              ),
        cell: (_, info) => _Muted(info.metadata.network.toUpperCase()),
        sortKey: (info) => info.metadata.network.toLowerCase(),
      ),
    if (wide)
      RecordColumn(
        TableColumn('rule', appLocalizations.rule, flex: 1),
        cell: (_, info) => TrackerRuleText(info),
        sortKey: _ruleKey,
      ),
    RecordColumn(
      preview
          ? TableColumn('exit', appLocalizations.outboundExit, flex: 1.2)
          : TableColumn(
              'exit',
              appLocalizations.outboundExit,
              width: wide ? 120 : 100,
            ),
      cell: (_, info) => _Exit(info),
      sortKey: _exitKey,
    ),
    if (preview)
      RecordColumn(
        TableColumn('traffic', appLocalizations.traffic, flex: 0.8, end: true),
        cell: (_, info) =>
            _Number(dashboardTraffic(info.upload + info.download)),
      )
    else ...[
      RecordColumn(
        TableColumn(
          'download',
          appLocalizations.download,
          width: wide ? 80 : 70,
          end: true,
        ),
        cell: (_, info) => _Number(dashboardTraffic(info.download)),
        sortKey: (info) => info.download,
        descendingFirst: true,
      ),
      RecordColumn(
        TableColumn(
          'upload',
          appLocalizations.upload,
          width: wide ? 80 : 70,
          end: true,
        ),
        cell: (_, info) => _Number(dashboardTraffic(info.upload)),
        sortKey: (info) => info.upload,
        descendingFirst: true,
      ),
      if (mid)
        RecordColumn(
          TableColumn(
            'duration',
            appLocalizations.duration,
            width: wide ? 72 : 64,
            end: true,
          ),
          cell: (_, info) => _Number(
            trackerDurationText(DateTime.now().difference(info.start)),
            muted: true,
          ),
          sortKey: (info) => -info.start.microsecondsSinceEpoch,
          descendingFirst: true,
        ),
    ],
  ];
}

List<RecordColumn<TrackerInfo>> _requestColumns(BuildContext context) {
  final appLocalizations = context.appLocalizations;
  return [
    RecordColumn(
      TableColumn('time', appLocalizations.time, width: 76),
      cell: (_, info) => _Number(_timeOf(info.start), muted: true),
      sortKey: (info) => info.start,
      descendingFirst: true,
    ),
    RecordColumn(
      TableColumn('source', appLocalizations.source, width: 140),
      cell: (_, info) => _Source(info.metadata.process),
      sortKey: (info) => info.metadata.process.toLowerCase(),
    ),
    RecordColumn(
      TableColumn('target', appLocalizations.target, flex: 1.2),
      cell: (_, info) => TrackerTargetText(info),
      sortKey: (info) => info.title.toLowerCase(),
    ),
    RecordColumn(
      TableColumn('rule', appLocalizations.rule, flex: 1),
      cell: (_, info) => TrackerRuleText(info),
      sortKey: _ruleKey,
    ),
    RecordColumn(
      TableColumn('exit', appLocalizations.outboundExit, width: 100),
      cell: (_, info) => _Exit(info),
      sortKey: _exitKey,
    ),
    RecordColumn(
      TableColumn('traffic', appLocalizations.traffic, width: 64, end: true),
      cell: (_, info) => _Number(dashboardTraffic(info.upload + info.download)),
      sortKey: (info) => info.upload + info.download,
      descendingFirst: true,
    ),
  ];
}

List<RecordColumn<DnsQuery>> _dnsColumns(BuildContext context) {
  final appLocalizations = context.appLocalizations;
  return [
    RecordColumn(
      TableColumn('time', appLocalizations.time, width: 76),
      cell: (_, query) => _Number(_timeOf(query.time), muted: true),
      sortKey: (query) => query.time,
      descendingFirst: true,
    ),
    RecordColumn(
      TableColumn('domain', appLocalizations.domain, flex: 1.3),
      cell: (context, query) => Text(
        query.domain,
        style: AppTextStyle.footnote.of(context, emphasized: true),
      ),
      sortKey: (query) => query.domain.toLowerCase(),
    ),
    RecordColumn(
      TableColumn('type', appLocalizations.ipType, width: 60),
      cell: (_, query) => _Muted(query.type),
      sortKey: (query) => query.type,
    ),
    RecordColumn(
      TableColumn('initiator', appLocalizations.initiatorShort, width: 52),
      cell: (_, query) => _Muted(query.initiator?.label ?? '—'),
      sortKey: (query) => query.initiator?.label ?? '',
    ),
    RecordColumn(
      TableColumn('result', appLocalizations.result, flex: 1),
      cell: (_, query) => _DnsResult(query),
      sortKey: (query) => query.summary.toLowerCase(),
    ),
    RecordColumn(
      TableColumn('elapsed', appLocalizations.elapsed, width: 72, end: true),
      cell: (_, query) => _Number('${query.delay} ms', muted: true),
      sortKey: (query) => query.delay,
      descendingFirst: true,
    ),
  ];
}

class _DnsResult extends StatelessWidget {
  const _DnsResult(this.query);

  final DnsQuery query;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    if (query.error.isNotEmpty) {
      return Text(query.error, style: TextStyle(color: colorScheme.error));
    }
    if (query.hasFailureRcode) {
      return Text(
        query.rcode,
        style: AppTextStyle.footnote
            .of(context, emphasized: true)
            .copyWith(color: DashboardColors.of(context).warn),
      );
    }
    final answer = query.answers.firstOrNull ?? '—';
    return Row(
      children: [
        if (query.cached)
          Container(
            height: 18,
            margin: const EdgeInsetsDirectional.only(end: 6),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: ShapeDecoration(
              color: DashboardColors.of(context).tone,
              shape: AppShape.full,
            ),
            child: Center(
              child: Text(
                context.appLocalizations.cache,
                style: AppTextStyle.caption2
                    .of(context, emphasized: true)
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ),
          ),
        Flexible(
          child: Text(
            answer,
            style: const TextStyle(
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
