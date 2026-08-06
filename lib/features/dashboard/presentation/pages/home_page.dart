import 'package:flutter/material.dart';

import '../widgets/emergency_card.dart';
import '../widgets/guardian_header.dart';
import '../widgets/recent_activity_card.dart';
import '../widgets/relationship_card.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GuardianHeader(),
              SizedBox(height: 24),
              RelationshipCard(),
              SizedBox(height: 24),
              EmergencyCard(),
              SizedBox(height: 24),
              RecentActivityCard(),
            ],
          ),
        ),
      ),
    );
  }
}