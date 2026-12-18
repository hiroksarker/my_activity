import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/wellness_checkin.dart';
import '../models/workout.dart';
import '../providers/health_provider.dart';

/// Bottom sheet to log a training session.
Future<void> showWorkoutSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => ChangeNotifierProvider.value(
      value: context.read<HealthProvider>(),
      child: const _WorkoutForm(),
    ),
  );
}

/// Bottom sheet for the morning wellness check-in.
Future<void> showCheckInSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => ChangeNotifierProvider.value(
      value: context.read<HealthProvider>(),
      child: const _CheckInForm(),
    ),
  );
}

const _rpeLabels = {
  1: 'Very easy',
  2: 'Easy',
  3: 'Moderate',
  4: 'Somewhat hard',
  5: 'Hard',
  6: 'Hard',
  7: 'Very hard',
  8: 'Very hard',
  9: 'Near max',
  10: 'Maximal',
};

class _WorkoutForm extends StatefulWidget {
  const _WorkoutForm();

  @override
  State<_WorkoutForm> createState() => _WorkoutFormState();
}

class _WorkoutFormState extends State<_WorkoutForm> {
  final _form = GlobalKey<FormState>();
  SportType _sport = SportType.running;
  DateTime _date = DateTime.now();
  double _rpe = 5;
  final _duration = TextEditingController(text: '45');
  final _distance = TextEditingController();
  final _hr = TextEditingController();
  final _notes = TextEditingController();

  @override
  void dispose() {
    _duration.dispose();
    _distance.dispose();
    _hr.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await context.read<HealthProvider>().addWorkout(
          date: _date,
          sport: _sport,
          durationMinutes: int.parse(_duration.text.trim()),
          rpe: _rpe.round(),
          distanceKm: double.tryParse(_distance.text.trim()),
          avgHeartRate: int.tryParse(_hr.text.trim()),
          notes: _notes.text.trim(),
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final duration = int.tryParse(_duration.text) ?? 0;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Log a session',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              DropdownButtonFormField<SportType>(
                value: _sport,
                decoration: const InputDecoration(labelText: 'Sport'),
                items: [
                  for (final s in SportType.values)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
                onChanged: (s) => setState(() => _sport = s ?? _sport),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event),
                title: Text(MaterialLocalizations.of(context)
                    .formatMediumDate(_date)),
                trailing: const Text('Change'),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime.now().subtract(const Duration(days: 90)),
                    lastDate: DateTime.now(),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
              ),
              TextFormField(
                key: const Key('workout_duration'),
                controller: _duration,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Duration (minutes)'),
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  if (n == null || n <= 0 || n > 1440) {
                    return 'Enter minutes between 1 and 1440';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Text('How hard was it? ${_rpe.round()}/10, '
                  '${_rpeLabels[_rpe.round()]}'),
              Slider(
                value: _rpe,
                min: 1,
                max: 10,
                divisions: 9,
                label: _rpe.round().toString(),
                onChanged: (v) => setState(() => _rpe = v),
              ),
              Text(
                'Session load: ${duration * _rpe.round()} '
                '(minutes x effort)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _distance,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Distance km (optional)'),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      final d = double.tryParse(v.trim());
                      return d == null || d < 0 ? 'Not a distance' : null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _hr,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Avg HR (optional)'),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      final n = int.tryParse(v.trim());
                      return n == null || n < 30 || n > 230
                          ? '30 to 230'
                          : null;
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                decoration: const InputDecoration(labelText: 'Notes'),
                maxLines: 2,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('workout_save'),
                onPressed: _save,
                icon: const Icon(Icons.check),
                label: const Text('Save session'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckInForm extends StatefulWidget {
  const _CheckInForm();

  @override
  State<_CheckInForm> createState() => _CheckInFormState();
}

class _CheckInFormState extends State<_CheckInForm> {
  double _sleepHours = 7.5;
  int _sleepQuality = 3;
  int _energy = 3;
  int _freshness = 3;
  int _calm = 3;
  final _rhr = TextEditingController();
  String? _rhrError;

  @override
  void initState() {
    super.initState();
    final c = context.read<HealthProvider>().todayCheckIn;
    if (c != null) {
      _sleepHours = c.sleepHours.clamp(0, 14);
      _sleepQuality = c.sleepQuality;
      _energy = c.energy;
      _freshness = c.freshness;
      _calm = c.calm;
      _rhr.text = c.restingHeartRate?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _rhr.dispose();
    super.dispose();
  }

  Widget _scale(String label, String low, String high, int value,
      ValueChanged<int> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (var i = 1; i <= 5; i++)
              ButtonSegment(value: i, label: Text('$i')),
          ],
          selected: {value},
          onSelectionChanged: (s) => setState(() => onChanged(s.first)),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(low, style: Theme.of(context).textTheme.bodySmall),
              Text(high, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final text = _rhr.text.trim();
    int? rhr;
    if (text.isNotEmpty) {
      rhr = int.tryParse(text);
      if (rhr == null || rhr < 25 || rhr > 150) {
        setState(() => _rhrError = 'Enter 25 to 150 bpm');
        return;
      }
    }
    await context.read<HealthProvider>().saveCheckIn(WellnessCheckIn(
          date: DateTime.now(),
          sleepHours: _sleepHours,
          sleepQuality: _sleepQuality,
          energy: _energy,
          freshness: _freshness,
          calm: _calm,
          restingHeartRate: rhr,
        ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Morning check-in',
                style: Theme.of(context).textTheme.titleLarge),
            Text('30 seconds. Do it before training for the best readiness '
                'score.', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 16),
            Text('Sleep: ${_sleepHours.toStringAsFixed(1)} h',
                style: Theme.of(context).textTheme.titleSmall),
            Slider(
              value: _sleepHours,
              min: 0,
              max: 14,
              divisions: 28,
              label: _sleepHours.toStringAsFixed(1),
              onChanged: (v) => setState(() => _sleepHours = v),
            ),
            _scale('Sleep quality', 'Terrible', 'Great', _sleepQuality,
                (v) => _sleepQuality = v),
            _scale('Energy', 'Exhausted', 'Full of energy', _energy,
                (v) => _energy = v),
            _scale('Muscles', 'Very sore', 'Fresh', _freshness,
                (v) => _freshness = v),
            _scale('Stress', 'Very stressed', 'Relaxed', _calm,
                (v) => _calm = v),
            TextField(
              key: const Key('checkin_rhr'),
              controller: _rhr,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Resting heart rate (optional)',
                helperText: 'Measure lying down, right after waking',
                errorText: _rhrError,
                suffixText: 'bpm',
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('checkin_save'),
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: const Text('Save check-in'),
            ),
          ],
        ),
      ),
    );
  }
}
