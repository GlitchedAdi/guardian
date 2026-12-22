enum UserExperience {
  guardian,
  protectedPerson,
}

/// The experience couldn't be established (no profile, a failed or
/// cache-only read). Never a reason to assume Guardian.
class ExperienceUnresolved implements Exception {
  const ExperienceUnresolved(this.reason);

  final String reason;

  @override
  String toString() => 'ExperienceUnresolved($reason)';
}

extension UserExperienceX on UserExperience {
  String get value => switch (this) {
        UserExperience.guardian => 'guardian',
        UserExperience.protectedPerson => 'protectedPerson',
      };

  static UserExperience fromValue(String? value) {
    return switch (value?.toLowerCase()) {
      'protectedperson' => UserExperience.protectedPerson,
      _ => UserExperience.guardian,
    };
  }
}
