import 'package:flutter/material.dart';

class RelationshipCard extends StatelessWidget {
  const RelationshipCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '❤️ Wife',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 16),
            Text('🟢 Online'),
            SizedBox(height: 8),
            Text('📍 Home'),
            SizedBox(height: 8),
            Text('🔋 82%'),
            SizedBox(height: 8),
            Text('🕒 Updated just now'),
          ],
        ),
      ),
    );
  }
}