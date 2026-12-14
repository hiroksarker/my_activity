import 'package:flutter/material.dart';
import '../providers/trip_provider.dart';
import 'trip_overview_tab.dart';
import 'expenses_tab.dart';
import 'itinerary_tab.dart';
import 'documents_tab.dart';
import 'package:provider/provider.dart';

class AppGradientBackground extends StatelessWidget {
  final Widget child;
  const AppGradientBackground({required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFF4F8CFF), // Blue
            Color(0xFFB721FF), // Purple
            Color(0xFFFF3A44), // Red
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: child,
    );
  }
}

class TripDetailsPage extends StatelessWidget {
  final int tripId;
  const TripDetailsPage({required this.tripId, super.key});

  @override
  Widget build(BuildContext context) {
    // Watch, so edits made on the Overview tab show up right away.
    final trip = context.watch<TripProvider>().getTripById(tripId);
    if (trip == null) {
      return Scaffold(body: Center(child: Text('Trip not found')));
    }
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Trip Details'),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Expenses'),
              Tab(text: 'Itinerary'),
              Tab(text: 'Documents'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            TripOverviewTab(trip: trip),
            // Use the app-wide providers. The tabs used to get their own
            // providers while the Add dialogs (separate routes) wrote through
            // the app-wide ones, so new expenses, documents and time slots
            // did not appear until the trip was reopened.
            ExpensesTab(tripId: tripId),
            ItineraryTab(tripId: tripId),
            DocumentsTab(tripId: tripId),
          ],
        ),
      ),
    );
  }
}
