enum UserExperience {
  guardian,
  protectedPerson,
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
