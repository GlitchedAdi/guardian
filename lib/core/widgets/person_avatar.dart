import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// Circular avatar showing a name's initial, or a person glyph when no name
/// is known. Decorative: the name next to it carries the meaning.
///
/// Each person keeps one calm colour, chosen from their name (or from [seed],
/// such as a user id, which survives a rename). Use the same seed everywhere a
/// person appears. An unknown person stays neutral.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, this.name, this.size = medium, this.seed});

  /// Dense rows.
  static const double small = 40;

  /// Cards and lists.
  static const double medium = 48;

  /// The header of a card about one person.
  static const double large = 72;

  /// The one person a screen is about.
  static const double hero = 112;

  final String? name;
  final double size;
  final String? seed;

  /// The colours this avatar uses, for anything else that stands for the same
  /// person, such as their map pin.
  static PersonTone toneFor(String? name, {String? seed}) {
    final String key = _key(seed ?? name);
    return key.isEmpty ? AppColors.personUnknown : AppColors.people[_index(key)];
  }

  static String _key(String? text) => (text ?? '').trim().toLowerCase();

  static int _index(String key) {
    // Written out because String.hashCode may differ between runs.
    int hash = 0;
    for (final int unit in key.codeUnits) {
      hash = (hash * 131 + unit) & 0xFFFFFF;
    }
    return (hash ^ (hash >> 8)) % AppColors.people.length;
  }

  @override
  Widget build(BuildContext context) {
    final String? initial = (name != null && name!.trim().isNotEmpty)
        ? name!.trim().characters.first.toUpperCase()
        : null;
    final PersonTone tone = initial == null
        ? AppColors.personUnknown
        : PersonTones._of(context, _key(seed ?? name)) ?? toneFor(name, seed: seed);

    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: tone.fill),
        child: initial != null
            ? Text(
                initial,
                // Sized by the circle, not by text scale, so it always fits.
                textScaler: TextScaler.noScaling,
                style: context.textTheme.titleMedium?.copyWith(
                  color: tone.ink,
                  fontSize: size * 0.44,
                  height: 1,
                  letterSpacing: 0,
                  fontWeight: FontWeight.w700,
                ),
              )
            : Icon(Icons.person_rounded, size: size * 0.5, color: tone.ink),
      ),
    );
  }
}

/// Keeps the people of one family apart: below it, a [PersonAvatar] whose
/// colour is already taken by someone earlier in [people] gets the next free
/// one. Put it above every screen, so a person looks the same on all of them.
///
/// [people] are names (or seeds) as given to the avatars, oldest connection
/// first: whoever was there keeps their colour when someone joins.
class PersonTones extends InheritedWidget {
  PersonTones({super.key, required Iterable<String?> people, required super.child})
      : _tones = _apart(people);

  final Map<String, PersonTone> _tones;

  static Map<String, PersonTone> _apart(Iterable<String?> people) {
    const List<PersonTone> all = AppColors.people;
    final Map<String, PersonTone> tones = <String, PersonTone>{};
    for (final String key in people.map(PersonAvatar._key)) {
      if (key.isEmpty || tones.containsKey(key)) continue;
      final int own = PersonAvatar._index(key);
      tones[key] = <PersonTone>[
        for (int i = 0; i < all.length; i++) all[(own + i) % all.length],
      ].firstWhere((PersonTone t) => !tones.containsValue(t), orElse: () => all[own]);
    }
    return tones;
  }

  static PersonTone? _of(BuildContext context, String key) =>
      context.dependOnInheritedWidgetOfExactType<PersonTones>()?._tones[key];

  @override
  bool updateShouldNotify(PersonTones oldWidget) => !mapEquals(oldWidget._tones, _tones);
}
