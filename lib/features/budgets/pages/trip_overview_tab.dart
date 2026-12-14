import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/trip.dart';
import '../models/trip_budget_summary.dart';
import '../providers/expense_provider.dart';
import '../providers/trip_provider.dart';
import '../../../widgets/confirmation_dialog.dart';

class TripOverviewTab extends StatelessWidget {
  final Trip trip;
  const TripOverviewTab({required this.trip, super.key});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Soft background
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFE0ECFF), Color(0xFFF8E8FF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        SingleChildScrollView(
          child: Column(
            children: [
              // Floating header card
              Padding(
                padding: const EdgeInsets.only(top: 32, left: 20, right: 20),
                child: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(28),
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF4F8CFF), Color(0xFFB721FF), Color(0xFFFF3A44)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: Colors.white24,
                              child: Icon(Icons.flight_takeoff_rounded, color: Colors.white, size: 32),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    trip.name,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${trip.startDate.toLocal().toString().split(' ').first} - ${trip.endDate.toLocal().toString().split(' ').first}',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          children: trip.destinations.isEmpty
                              ? [
                                  Chip(
                                    label: Text('No destinations', style: TextStyle(color: Colors.blueGrey)),
                                    backgroundColor: Colors.white,
                                  )
                                ]
                              : trip.destinations.map((d) => Chip(
                                  avatar: const Icon(Icons.place, color: Color(0xFF4F8CFF), size: 18),
                                  label: Text(
                                    d,
                                    style: const TextStyle(
                                      color: Color(0xFF4F8CFF),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  backgroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: const BorderSide(color: Color(0xFF4F8CFF), width: 1),
                                  ),
                                )).toList(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              // Info card
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.attach_money, color: Colors.green[700]),
                            const SizedBox(width: 10),
                            const Text('Budget:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            const SizedBox(width: 6),
                            Text(
                              trip.effectiveBudget > 0
                                  ? '${trip.effectiveBudget.toStringAsFixed(2)} ${trip.baseCurrency}'
                                  : 'Not set',
                              style: const TextStyle(fontSize: 16),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _BudgetProgress(trip: trip),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Icon(Icons.people, color: Colors.blue[700]),
                            const SizedBox(width: 10),
                            const Text('Travelers:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                (trip.travelers != null && trip.travelers!.isNotEmpty)
                                    ? trip.travelers!.join(', ')
                                    : 'Just you!',
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              // Action buttons
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blueAccent,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.edit, color: Colors.white),
                        label: const Text('Edit', style: TextStyle(color: Colors.white)),
                        onPressed: () => _showEditTripDialog(context, trip),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.delete, color: Colors.white),
                        label: const Text('Delete', style: TextStyle(color: Colors.white)),
                        onPressed: () => _showDeleteTripDialog(context, trip),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ],
    );
  }

  void _showEditTripDialog(BuildContext context, Trip trip) {
    final nameController = TextEditingController(text: trip.name);
    final notesController = TextEditingController(text: trip.notes);
    final budgetController = TextEditingController(
        text: trip.effectiveBudget > 0 ? trip.effectiveBudget.toString() : '');
    // Grab these before the dialog opens; the dialog's context is unusable
    // after it is popped.
    final tripProvider = context.read<TripProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final travelersController = TextEditingController(text: trip.travelers?.join(', ') ?? '');
    final destinationsController = TextEditingController(text: trip.destinations.join(', '));

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit Trip'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Trip Name'),
              ),
              TextFormField(
                controller: destinationsController,
                decoration: const InputDecoration(labelText: 'Destinations (comma separated)'),
              ),
              TextFormField(
                controller: budgetController,
                decoration: const InputDecoration(labelText: 'Budget'),
                keyboardType: TextInputType.number,
              ),
              TextFormField(
                controller: travelersController,
                decoration: const InputDecoration(labelText: 'Travelers (comma separated)'),
              ),
              TextFormField(
                controller: notesController,
                decoration: const InputDecoration(labelText: 'Notes'),
                maxLines: 2,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = nameController.text.trim();
              final budgetText = budgetController.text.trim();
              final newBudget =
                  budgetText.isEmpty ? 0.0 : double.tryParse(budgetText);
              if (name.isEmpty || newBudget == null || newBudget < 0) {
                messenger.showSnackBar(const SnackBar(
                    content: Text('Enter a name and a valid budget')));
                return;
              }
              final updatedTrip = trip.copyWith(
                name: name,
                destinations: destinationsController.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
                totalBudget: newBudget,
                budget: newBudget,
                travelers: travelersController.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
                notes: notesController.text,
              );
              await tripProvider.updateTrip(updatedTrip);
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              messenger.showSnackBar(const SnackBar(content: Text('Trip updated!')));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showDeleteTripDialog(BuildContext context, Trip trip) {
    // The confirmation dialog closes itself before onConfirm runs, so using
    // its context afterwards threw and the trip was never deleted.
    final tripProvider = context.read<TripProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      builder: (_) => ConfirmationDialog(
        title: 'Delete Trip',
        content: 'Are you sure you want to delete this trip? This action cannot be undone.',
        icon: Icons.delete_rounded,
        iconColor: Colors.red,
        onConfirm: () async {
          await tripProvider.deleteTrip(trip.id!);
          navigator.pop(); // leave the deleted trip's page
          messenger.showSnackBar(const SnackBar(content: Text('Trip deleted.')));
        },
      ),
    );
  }
}

/// Spent vs budget for a trip. Only expenses in the trip's currency are
/// counted, because there are no exchange rates yet.
class _BudgetProgress extends StatefulWidget {
  final Trip trip;
  const _BudgetProgress({required this.trip});

  @override
  State<_BudgetProgress> createState() => _BudgetProgressState();
}

class _BudgetProgressState extends State<_BudgetProgress> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.trip.id != null) {
        context.read<ExpenseProvider>().loadExpenses(widget.trip.id!);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final summary = TripBudgetSummary.from(
      trip,
      context.watch<ExpenseProvider>().expenses.where((e) => e.tripId == trip.id),
    );
    final color = summary.isOverBudget ? Colors.red : Colors.green[700]!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Spent: ${summary.spent.toStringAsFixed(2)} ${trip.baseCurrency}'
          '${summary.hasBudget ? (summary.isOverBudget ? '  (${(-summary.remaining).toStringAsFixed(2)} over budget)' : '  (${summary.remaining.toStringAsFixed(2)} left)') : ''}',
          style: TextStyle(fontSize: 15, color: color, fontWeight: FontWeight.w600),
        ),
        if (summary.hasBudget) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: summary.usedFraction.clamp(0.0, 1.0),
            minHeight: 8,
            backgroundColor: Colors.grey[200],
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ],
        if (summary.otherCurrencyCount > 0) ...[
          const SizedBox(height: 6),
          Text(
            '${summary.otherCurrencyCount} expense(s) in other currencies not counted',
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
        ],
      ],
    );
  }
}

class OverviewTab extends StatelessWidget {
  final int tripId;
  const OverviewTab({required this.tripId, super.key});

  @override
  Widget build(BuildContext context) {
    return Center(child: Text('Overview for trip $tripId'));
  }
}