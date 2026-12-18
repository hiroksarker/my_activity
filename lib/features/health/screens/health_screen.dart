import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../budgets/models/trip.dart';
import '../../budgets/providers/trip_provider.dart';
import '../../daily_explorer/providers/daily_explorer_provider.dart';
import '../models/workout.dart';
import '../providers/health_provider.dart';
import '../services/jet_lag_planner.dart';
import '../services/readiness.dart';
import '../services/training_load.dart';
import '../services/travel_training.dart';
import '../widgets/health_forms.dart';

/// Health & Training: readiness, hydration, training load and travel
/// (jet lag and hotel workouts) for active people who travel.
class HealthScreen extends StatefulWidget {
  const HealthScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends State<HealthScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
      length: 3, vsync: this, initialIndex: widget.initialTab)
    ..addListener(() => setState(() {}));

  @override
  void initState() {
    super.initState();
    // Trips feed the jet-lag planner; load them if Budgets wasn't opened yet.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final trips = context.read<TripProvider?>();
      if (trips != null && trips.trips.isEmpty) trips.loadTrips();
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Health & Training'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(icon: Icon(Icons.favorite_outline), text: 'Today'),
            Tab(icon: Icon(Icons.show_chart), text: 'Training'),
            Tab(icon: Icon(Icons.flight_takeoff), text: 'Travel'),
          ],
        ),
      ),
      floatingActionButton: switch (_tabs.index) {
        0 => FloatingActionButton.extended(
            heroTag: 'health_checkin',
            onPressed: () => showCheckInSheet(context),
            icon: const Icon(Icons.wb_sunny_outlined),
            label: const Text('Check-in'),
          ),
        1 => FloatingActionButton.extended(
            heroTag: 'health_workout',
            onPressed: () => showWorkoutSheet(context),
            icon: const Icon(Icons.add),
            label: const Text('Log session'),
          ),
        _ => null,
      },
      body: TabBarView(
        controller: _tabs,
        children: const [_TodayTab(), _TrainingTab(), _TravelTab()],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared bits

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.trailing});

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
              ),
              if (trailing != null) trailing!,
            ]),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

Color _bandColor(ReadinessBand band) => switch (band) {
      ReadinessBand.high => const Color(0xFF16A34A),
      ReadinessBand.moderate => const Color(0xFFF59E0B),
      ReadinessBand.low => const Color(0xFFDC2626),
    };

Color _zoneColor(LoadZone zone) => switch (zone) {
      LoadZone.building => Colors.blueGrey,
      LoadZone.undertraining => const Color(0xFF0EA5E9),
      LoadZone.sweetSpot => const Color(0xFF16A34A),
      LoadZone.caution => const Color(0xFFF59E0B),
      LoadZone.highRisk => const Color(0xFFDC2626),
    };

// ---------------------------------------------------------------------------
// Today

class _TodayTab extends StatelessWidget {
  const _TodayTab();

  @override
  Widget build(BuildContext context) {
    final health = context.watch<HealthProvider>();
    final weather = context.watch<DailyExplorerProvider?>()?.currentWeather;
    final readiness = health.readiness;
    final jetLag = health.jetLagDaysLeft;
    final hydration =
        health.hydrationTarget(temperatureC: weather?.temperature);
    final water = health.waterTodayMl;
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 96),
      children: [
        if (health.error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(health.error!,
                style: TextStyle(color: theme.colorScheme.error)),
          ),
        _Section(
          title: 'Readiness',
          child: readiness == null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Do your 30-second morning check-in to see '
                        'how ready your body is to train today.'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => showCheckInSheet(context),
                      icon: const Icon(Icons.wb_sunny_outlined),
                      label: const Text('Start check-in'),
                    ),
                  ],
                )
              : _ReadinessView(result: readiness),
        ),
        _Section(
          title: 'Hydration',
          trailing: Text('${(water / 1000).toStringAsFixed(2)} / '
              '${(hydration.totalMl / 1000).toStringAsFixed(1)} L'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(
                value: hydration.totalMl == 0
                    ? 0
                    : (water / hydration.totalMl).clamp(0.0, 1.0),
                minHeight: 10,
                borderRadius: BorderRadius.circular(5),
              ),
              const SizedBox(height: 8),
              for (final line in hydration.breakdown)
                Text(line, style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final ml in const [250, 500, 750])
                  ActionChip(
                    avatar: const Icon(Icons.water_drop_outlined, size: 18),
                    label: Text('+$ml ml'),
                    onPressed: () => health.addWater(ml),
                  ),
                if (water > 0)
                  ActionChip(
                    avatar: const Icon(Icons.undo, size: 18),
                    label: const Text('-250'),
                    onPressed: () => health.addWater(-250),
                  ),
              ]),
              TextButton.icon(
                onPressed: () => _editWeight(context, health),
                icon: const Icon(Icons.monitor_weight_outlined, size: 18),
                label: Text('Body weight: ${health.weightKg.round()} kg'),
              ),
            ],
          ),
        ),
        _Section(
          title: jetLag > 0 ? 'Session for today (travelling)' : 'Session for today',
          child: _SessionSuggestion(
            band: readiness?.band,
            jetLagged: jetLag > 0,
            travelling: health.activeTravel != null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text(
            'Guidance for training, not medical advice. See a doctor for '
            'pain, illness or a resting heart rate that stays high.',
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Future<void> _editWeight(BuildContext context, HealthProvider health) async {
    final controller =
        TextEditingController(text: health.weightKg.round().toString());
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Body weight'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(suffixText: 'kg'),
          autofocus: true,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, double.tryParse(controller.text.trim())),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null) await health.setWeight(value);
  }
}

class _ReadinessView extends StatelessWidget {
  const _ReadinessView({required this.result});

  final ReadinessResult result;

  @override
  Widget build(BuildContext context) {
    final color = _bandColor(result.band);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          SizedBox(
            width: 84,
            height: 84,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: result.score / 100,
                  strokeWidth: 8,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.15),
                ),
              ),
              Text('${result.score}',
                  key: const Key('readiness_score'),
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold)),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(result.band.label,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(color: color, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(result.band.advice),
              ],
            ),
          ),
        ]),
        if (result.limiters.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final l in result.limiters)
              Chip(
                label: Text(l),
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.trending_down, size: 16),
              ),
          ]),
        ],
        if (result.restingHrBaseline != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Resting HR baseline: ${result.restingHrBaseline!.round()} bpm',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _SessionSuggestion extends StatelessWidget {
  const _SessionSuggestion({
    required this.band,
    required this.jetLagged,
    required this.travelling,
  });

  final ReadinessBand? band;
  final bool jetLagged;
  final bool travelling;

  @override
  Widget build(BuildContext context) {
    if (!travelling && band != null) {
      return Text(band!.advice);
    }
    if (!travelling) {
      return const Text('Check in first, then you get a session suggestion '
          'that fits how you feel.');
    }
    final w = TravelTraining.pick(band, jetLagged: jetLagged);
    return _WorkoutTile(workout: w, initiallyExpanded: true);
  }
}

class _WorkoutTile extends StatelessWidget {
  const _WorkoutTile({required this.workout, this.initiallyExpanded = false});

  final TravelWorkout workout;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: initiallyExpanded,
      leading: const Icon(Icons.fitness_center),
      title: Text('${workout.name} · ${workout.minutes} min'),
      subtitle: Text(workout.when),
      childrenPadding: const EdgeInsets.only(left: 40, bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in workout.exercises)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text('• $e'),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Training

class _TrainingTab extends StatelessWidget {
  const _TrainingTab();

  @override
  Widget build(BuildContext context) {
    final health = context.watch<HealthProvider>();
    final s = health.loadSummary;
    final theme = Theme.of(context);
    final color = _zoneColor(s.zone);

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 96),
      children: [
        _Section(
          title: 'Training load',
          trailing: Chip(
            label: Text(s.zone.label,
                style: const TextStyle(color: Colors.white)),
            backgroundColor: color,
            side: BorderSide.none,
            visualDensity: VisualDensity.compact,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                _Stat(label: 'This week', value: '${s.acuteLoad}'),
                _Stat(
                    label: '4-week avg',
                    value: s.chronicLoad.round().toString()),
                _Stat(
                    label: 'Ratio',
                    value: s.acwr?.toStringAsFixed(2) ?? '–'),
              ]),
              const SizedBox(height: 12),
              Text(s.zone.advice),
              if ((s.monotony ?? 0) > 2)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Your days are very similar (monotony '
                    '${s.monotony!.toStringAsFixed(1)}). Mix hard and easy '
                    'days to lower illness and overtraining risk.',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              const SizedBox(height: 16),
              SizedBox(height: 140, child: _LoadChart(loads: s.dailyLoads)),
              Text('Daily load, last 28 days (minutes x effort)',
                  style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        _Section(
          title: 'Sessions',
          child: health.workouts.isEmpty
              ? const Text('No sessions yet. Tap "Log session" after you '
                  'train. Rate how hard it felt from 1 to 10.')
              : Column(children: [
                  for (final w in health.workouts.take(30))
                    _WorkoutRow(workout: w),
                ]),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold)),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _LoadChart extends StatelessWidget {
  const _LoadChart({required this.loads});

  final List<int> loads;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final maxLoad = loads.fold<int>(0, (a, b) => b > a ? b : a);
    return BarChart(
      BarChartData(
        maxY: maxLoad == 0 ? 100 : maxLoad * 1.15,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: const FlTitlesData(show: false),
        barTouchData: BarTouchData(enabled: false),
        barGroups: [
          for (var i = 0; i < loads.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: loads[i].toDouble(),
                width: 6,
                color: i >= loads.length - 7
                    ? primary
                    : primary.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ]),
        ],
      ),
    );
  }
}

class _WorkoutRow extends StatelessWidget {
  const _WorkoutRow({required this.workout});

  final Workout workout;

  @override
  Widget build(BuildContext context) {
    final w = workout;
    final pace = w.paceMinPerKm;
    final parts = [
      '${w.durationMinutes} min',
      'effort ${w.rpe}/10',
      if (w.distanceKm != null) '${w.distanceKm!.toStringAsFixed(1)} km',
      if (pace != null && pace < 30)
        '${pace.floor()}:${((pace % 1) * 60).round().toString().padLeft(2, '0')} /km',
      if (w.avgHeartRate != null) '${w.avgHeartRate} bpm',
    ];
    return Dismissible(
      key: ValueKey(w.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        color: Theme.of(context).colorScheme.error,
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (_) => context.read<HealthProvider>().deleteWorkout(w.id),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(child: Text('${w.load}',
            style: const TextStyle(fontSize: 11))),
        title: Text('${w.sport.label} · '
            '${DateFormat.MMMd().format(w.date)}'),
        subtitle: Text(parts.join(' · ')),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Travel

class _TravelTab extends StatefulWidget {
  const _TravelTab();

  @override
  State<_TravelTab> createState() => _TravelTabState();
}

class _TravelTabState extends State<_TravelTab> {
  int _diff = -6;
  DateTime _arrival = DateTime.now();
  Trip? _trip;

  List<Trip> _upcoming(BuildContext context) {
    final trips = context.watch<TripProvider?>()?.trips ?? const <Trip>[];
    final today = DateTime.now().subtract(const Duration(days: 1));
    return trips.where((t) => t.endDate.isAfter(today)).toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
  }

  @override
  Widget build(BuildContext context) {
    final health = context.watch<HealthProvider>();
    final active = health.activeTravel;
    final upcoming = _upcoming(context);
    final plan = JetLagPlanner.plan(timeDifferenceHours: _diff);
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 32),
      children: [
        if (active != null)
          _Section(
            title: 'Adapting to ${active.name}',
            trailing: TextButton(
              onPressed: () => health.setActiveTravel(null),
              child: const Text('Done'),
            ),
            child: Text(health.jetLagDaysLeft > 0
                ? 'About ${health.jetLagDaysLeft} more '
                    'day${health.jetLagDaysLeft == 1 ? '' : 's'} until your body '
                    'clock catches up. Readiness and session ideas take this '
                    'into account.'
                : 'Your body clock should have adapted. Train normally.'),
          ),
        _Section(
          title: 'Jet lag planner',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (upcoming.isNotEmpty)
                DropdownButtonFormField<Trip?>(
                  value: _trip,
                  decoration: const InputDecoration(labelText: 'Trip'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('None')),
                    for (final t in upcoming)
                      DropdownMenuItem(
                        value: t,
                        child: Text('${t.name} · '
                            '${DateFormat.MMMd().format(t.startDate)}'),
                      ),
                  ],
                  onChanged: (t) => setState(() {
                    _trip = t;
                    if (t != null) _arrival = t.startDate;
                  }),
                ),
              const SizedBox(height: 12),
              Text(
                'Time difference: ${_diff > 0 ? '+' : ''}$_diff h '
                '(destination vs home)',
                style: theme.textTheme.titleSmall,
              ),
              Slider(
                value: _diff.toDouble(),
                min: -12,
                max: 14,
                divisions: 26,
                label: '${_diff > 0 ? '+' : ''}$_diff h',
                onChanged: (v) => setState(() => _diff = v.round()),
              ),
              Text(
                'Example from Dhaka (UTC+6): London -6, Dubai -2, '
                'Tokyo +3, New York -11.',
                style: theme.textTheme.bodySmall,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.flight_land),
                title: Text('Arrival: '
                    '${DateFormat.yMMMd().format(_arrival)}'),
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _arrival,
                    firstDate:
                        DateTime.now().subtract(const Duration(days: 30)),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (d != null) setState(() => _arrival = d);
                },
              ),
              const Divider(),
              Text(
                plan.direction == TravelDirection.none
                    ? 'Minimal jet lag'
                    : '${plan.shiftHours} zones '
                        '${plan.direction == TravelDirection.east ? 'east' : 'west'}: '
                        'about ${plan.adaptationDays} days to adapt, '
                        '${plan.easyTrainingDays} easy training '
                        'day${plan.easyTrainingDays == 1 ? '' : 's'}',
                key: const Key('jetlag_summary'),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              for (final step in plan.steps)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: CircleAvatar(
                    radius: 14,
                    child: step.day == 0
                        ? const Icon(Icons.flight, size: 16)
                        : Text(step.day > 0 ? '+${step.day}' : '${step.day}',
                            style: const TextStyle(fontSize: 11)),
                  ),
                  title: Text(step.title),
                  subtitle: Text('${step.dayLabel}. ${step.detail}'),
                ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () async {
                  await health.setActiveTravel(ActiveTravel(
                    name: _trip?.name ??
                        '${_diff > 0 ? '+' : ''}$_diff h trip',
                    arrival: _arrival,
                    timeDifferenceHours: _diff,
                  ));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text(
                            'Readiness now accounts for this trip.')));
                  }
                },
                icon: const Icon(Icons.track_changes),
                label: const Text('Use for my readiness'),
              ),
            ],
          ),
        ),
        _Section(
          title: 'Workouts on the road',
          child: Column(children: [
            for (final w in TravelTraining.all) _WorkoutTile(workout: w),
          ]),
        ),
        const _Section(
          title: 'Travel health checklist',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('• Pack a resistance band, skipping rope and running shoes.'),
              Text('• Carry an empty water bottle through security and refill it.'),
              Text('• Book a hotel near a park, track or gym if you have key sessions.'),
              Text('• Keep a few known snacks (nuts, oats, bananas) for odd meal times.'),
              Text('• Check local heat and air quality before outdoor sessions.'),
              Text('• Keep a copy of medications, insurance and doctor notes in Documents.'),
            ],
          ),
        ),
      ],
    );
  }
}
