/// Current time for anything date-dependent on screen. Tests replace it so
/// golden images do not change from day to day.
DateTime Function() appNow = DateTime.now;
