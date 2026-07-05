class RegistrationOptions {
  static const gender = [
    'Male',
    'Female',
    'Trans Male',
    'Trans Female',
    'Non-Binary',
    'Couple',
    'Other',
  ];

  static const sexualOrientation = [
    'Straight',
    'Gay',
    'Lesbian',
    'Bisexual',
    'Pansexual',
    'Asexual',
    'Queer',
    'Other',
  ];

  static const relationshipStatus = [
    'Single',
    'Dating',
    'Married',
    'Open Relationship',
    'Polyamorous',
    'Complicated',
  ];

  static const lookingFor = [
    'Friends',
    'Dating',
    'Kinky Dates',
    'Long-term Relationship',
    'Casual',
    'NSA',
    'BDSM Lovers',
  ];

  static const desires = [
    'Dominant',
    'Submissive',
    'Switch',
    'Brat',
    'Rigger',
    'Rope Bunny',
    'Exhibitionist',
    'Voyeur',
    'Roleplay',
    'All-Rounder',
  ];

  static const interests = [
    'Women',
    'Men',
    'Couples',
    'Trans',
    'Friends',
    'Dating',
    'Travel',
    'Gaming',
    'Fitness',
    'Music',
    'Food',
    'Nightlife',
    'Kink community',
    'Events',
  ];

  static const languages = [
    'English',
    'Sinhala',
    'Tamil',
    'Hindi',
    'Arabic',
    'French',
    'Spanish',
    'Other',
  ];

  static const religion = [
    'Buddhist',
    'Christian',
    'Hindu',
    'Muslim',
    'Catholic',
    'Atheist',
    'Other',
    'Prefer not to say',
  ];

  static const education = [
    'High School',
    'Diploma',
    'Bachelor Degree',
    'Master Degree',
    'PhD',
    'Other',
  ];

  static const country = [
    'Sri Lanka',
    'Australia',
    'United States',
    'United Kingdom',
    'Canada',
    'India',
    'Other',
  ];

  static final height = List.generate(51, (index) => '${150 + index} cm');

  static final weight = [
    ...List.generate(61, (index) => '${50 + index} kg'),
    '110 kg+',
  ];

  static const beard = [
    'No beard',
    'Light beard',
    'Full beard',
    'Moustache',
    'Clean shaved',
  ];

  static const zodiac = [
    'Aries',
    'Taurus',
    'Gemini',
    'Cancer',
    'Leo',
    'Virgo',
    'Libra',
    'Scorpio',
    'Sagittarius',
    'Capricorn',
    'Aquarius',
    'Pisces',
  ];

  static const documentTypes = [
    'National ID',
    'Passport',
    'Driver Licence',
  ];
}