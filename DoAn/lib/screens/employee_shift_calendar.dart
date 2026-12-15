import 'package:flutter/material.dart';

import '../booking/demo_booking.dart';
import '../demo/demo_shifts.dart';
import '../widgets/design.dart';

DateTime _addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);

DateTime _monday(DateTime d) => _addDays(d, DateTime.monday - d.weekday);

String _dateKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

const _weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
const _fullWeekdays = [
  'Thứ Hai',
  'Thứ Ba',
  'Thứ Tư',
  'Thứ Năm',
  'Thứ Sáu',
  'Thứ Bảy',
  'Chủ nhật',
];

class EmployeeShiftCalendar extends StatefulWidget {
  const EmployeeShiftCalendar({
    super.key,
    required this.today,
    required this.shifts,
  });

  final DateTime today;
  final List<DemoShift> shifts;

  @override
  State<EmployeeShiftCalendar> createState() => _EmployeeShiftCalendarState();
}

class _EmployeeShiftCalendarState extends State<EmployeeShiftCalendar> {
  DateTime? _week, _selected;
  final _dayDetails = <DateTime, GlobalKey>{};
  double _drag = 0;

  void _showWeek(DateTime? week) {
    setState(() {
      _week = week;
      _selected = null;
      _dayDetails.clear();
    });
  }

  void _select(DateTime day) {
    setState(() => _selected = day);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _selected != day) return;
      final target = _dayDetails[day]?.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = bookingDay(widget.today);
    final week = _week ?? _monday(today);
    final nextWeek = _addDays(week, 7);
    final days = List.generate(7, (i) => _addDays(week, i));
    final byDay = <DateTime, List<DemoShift>>{};
    DateTime? nearest;
    for (final shift in widget.shifts) {
      final day = bookingDay(shift.start);
      if (!day.isBefore(week) && day.isBefore(nextWeek)) {
        (byDay[day] ??= []).add(shift);
      }
      if (nearest == null ||
          day.difference(today).abs() < nearest.difference(today).abs()) {
        nearest = day;
      }
    }
    for (final shifts in byDay.values) {
      shifts.sort((a, b) => a.start.compareTo(b.start));
    }
    final selected = _selected ?? (days.contains(today) ? today : null);
    final details = days.where(
      (day) => byDay.containsKey(day) || day == _selected,
    );
    final nearestWeek = nearest == null ? null : _monday(nearest);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Ca của tôi',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              key: const Key('employee-current-week'),
              tooltip: 'Về tuần hiện tại',
              onPressed: () => _showWeek(null),
              icon: const Icon(
                Icons.today_outlined,
                color: AppColors.darkGreen,
              ),
            ),
          ],
        ),
        Material(
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: AppColors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      key: const Key('employee-previous-week'),
                      tooltip: 'Tuần trước',
                      onPressed: () => _showWeek(_addDays(week, -7)),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        '${bookingDate(week)} – ${bookingDate(days.last)}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('employee-next-week'),
                      tooltip: 'Tuần sau',
                      onPressed: () => _showWeek(nextWeek),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                GestureDetector(
                  key: const Key('employee-week-days'),
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) => _drag = 0,
                  onHorizontalDragUpdate: (details) =>
                      _drag += details.delta.dx,
                  onHorizontalDragEnd: (_) {
                    if (_drag.abs() >= 32) {
                      _showWeek(_addDays(week, _drag < 0 ? 7 : -7));
                    }
                  },
                  child: Row(
                    children: [
                      for (final day in days)
                        Expanded(
                          child: _WeekDay(
                            day: day,
                            selected: day == selected,
                            today: day == today,
                            shifts: byDay[day] ?? const [],
                            onTap: () => _select(day),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (byDay.isEmpty && _selected == null) ...[
          const Text('Tuần này chưa có ca làm.'),
          if (nearestWeek != null && nearestWeek != week)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _showWeek(nearestWeek),
                child: const Text('Mở tuần có ca gần nhất'),
              ),
            ),
        ],
        for (final day in details)
          Padding(
            key: _dayDetails.putIfAbsent(day, GlobalKey.new),
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              key: Key('employee-day-detail-${_dateKey(day)}'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${_fullWeekdays[day.weekday - 1]} · ${bookingDate(day)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                if (!byDay.containsKey(day)) const Text('Không có ca làm.'),
                for (final shift in byDay[day] ?? const <DemoShift>[])
                  _ShiftCard(shift: shift),
              ],
            ),
          ),
      ],
    );
  }
}

class _WeekDay extends StatelessWidget {
  const _WeekDay({
    required this.day,
    required this.selected,
    required this.today,
    required this.shifts,
    required this.onTap,
  });

  final DateTime day;
  final bool selected, today;
  final List<DemoShift> shifts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasShift = shifts.any((s) => s.state != DemoShiftState.cancelled);
    final markerColor = hasShift ? AppColors.darkGreen : AppColors.muted;
    final foreground = selected ? Colors.white : AppColors.ink;
    return Semantics(
      button: true,
      selected: selected,
      onTap: onTap,
      label: [
        _fullWeekdays[day.weekday - 1],
        bookingDate(day),
        if (today) 'Hôm nay',
        if (shifts.isEmpty) 'Không có ca' else '${shifts.length} ca',
        if (shifts.isNotEmpty && !hasShift) 'Đã hủy',
      ].join(', '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: Material(
          color: selected
              ? AppColors.darkGreen
              : today
              ? const Color(0xFFE4F5EB)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            key: Key('employee-day-${_dateKey(day)}'),
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(
                children: [
                  Text(
                    _weekdays[day.weekday - 1],
                    style: TextStyle(fontSize: 10, color: foreground),
                  ),
                  Text(
                    '${day.day}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: 6,
                    child: shifts.isEmpty
                        ? null
                        : Icon(
                            Icons.circle,
                            key: Key('employee-shift-marker-${_dateKey(day)}'),
                            size: 6,
                            color: selected ? Colors.white : markerColor,
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShiftCard extends StatelessWidget {
  const _ShiftCard({required this.shift});
  final DemoShift shift;

  @override
  Widget build(BuildContext context) {
    final color = switch (shift.state) {
      DemoShiftState.checkedIn ||
      DemoShiftState.completed => AppColors.darkGreen,
      DemoShiftState.cancelled ||
      DemoShiftState.absent => Theme.of(context).colorScheme.error,
      DemoShiftState.scheduled => AppColors.muted,
    };
    return Card(
      key: Key('employee-shift-${shift.id}'),
      margin: const EdgeInsets.only(bottom: 6),
      color: Theme.of(context).colorScheme.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.schedule, size: 18, color: AppColors.darkGreen),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${bookingTime(shift.start)} – ${bookingTime(shift.end)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${shift.id} · ${shift.label}',
                    style: TextStyle(fontSize: 12, color: color),
                  ),
                  if (shift.reason.isNotEmpty)
                    Text(shift.reason, style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
