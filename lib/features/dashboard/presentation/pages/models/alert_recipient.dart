// ─────────────────────────────────────────────────────────────────────────────
// AlertRecipient — Placeholder model for alert recipients.
// Will be replaced with Firestore contacts in a future iteration.
// ─────────────────────────────────────────────────────────────────────────────
class AlertRecipient {
  const AlertRecipient({
    required this.id,
    required this.name,
    required this.relationship,
  });

  final String id;
  final String name;
  final String relationship;

  static List<AlertRecipient> placeholders() => const [
        AlertRecipient(id: '1', name: 'Contact 1', relationship: 'Family'),
        AlertRecipient(id: '2', name: 'Contact 2', relationship: 'Family'),
        AlertRecipient(id: '3', name: 'Contact 3', relationship: 'Family'),
        AlertRecipient(id: '4', name: 'Contact 4', relationship: 'Friend'),
      ];
}
