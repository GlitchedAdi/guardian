import 'package:flutter/material.dart';

class RecentActivityCard extends StatelessWidget {
  const RecentActivityCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recent Activity',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 16),
            ListTile(
              leading: Icon(Icons.home_rounded),
              title: Text('Reached Home'),
              subtitle: Text('2 minutes ago'),
            ),
            ListTile(
              leading: Icon(Icons.battery_charging_full),
              title: Text('Charging'),
              subtitle: Text('10 minutes ago'),
            ),
            ListTile(
              leading: Icon(Icons.location_on),
              title: Text('Location Updated'),
              subtitle: Text('Just now'),
            ),
          ],
        ),
      ),
    );
  }
}