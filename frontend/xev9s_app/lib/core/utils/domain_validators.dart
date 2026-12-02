import '../constants/app_constants.dart';

/// User-friendly email validator:
/// - trimmed input
/// - contains no whitespace
/// - contains exactly one '@'
/// - contains username before '@' and valid domain with '.' after '@'
String? validateEmailAddress(String? value) {
  if (value == null) {
    return 'Email is required.';
  }
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return 'Email is required.';
  }

  if (trimmed.contains(' ')) {
    return 'Email address cannot contain spaces.';
  }

  if (!trimmed.contains('@')) {
    return "Please include an '@' in the email address (e.g., name@example.com).";
  }

  final atParts = trimmed.split('@');
  if (atParts.length > 2) {
    return "Email address can only contain one '@'.";
  }

  final local = atParts[0];
  final domain = atParts[1];

  if (local.isEmpty) {
    return "Please enter a username before the '@' (e.g., name@example.com).";
  }

  if (domain.isEmpty) {
    return "Please enter a domain after the '@' (e.g., example.com).";
  }

  if (!domain.contains('.')) {
    return "Please include a domain extension like '.com' (e.g., name@example.com).";
  }

  if (domain.startsWith('.') || domain.endsWith('.')) {
    return 'Please enter a valid domain (e.g., example.com).';
  }

  final domainParts = domain.split('.');
  if (domainParts.any((part) => part.isEmpty)) {
    return 'Please enter a valid domain (e.g., example.com).';
  }

  return null;
}

/// Validates charging target percentage against allowed range.
String? validateChargingTargetRange(int? value) {
  if (value == null) {
    return 'Charging target is required.';
  }
  if (value < AppConstants.chargingTargetMin ||
      value > AppConstants.chargingTargetMax) {
    return 'Target must be between ${AppConstants.chargingTargetMin}% and ${AppConstants.chargingTargetMax}%.';
  }
  return null;
}

/// Validates a custom date range `[from, to]` for analytics and reports (UC-07).
///
/// Both [from] and [to] are required; `from` must be on or before `to`; `to`
/// cannot be in the future relative to [now]; and the span must not exceed
/// [AppConstants.analyticsMaxCustomRangeDays].
String? validateDateRangeWindow(DateTime? from, DateTime? to, {DateTime? now}) {
  if (from == null || to == null) {
    return 'Start and end dates are required.';
  }
  final localFrom = from.isUtc ? from.toLocal() : from;
  final localTo = to.isUtc ? to.toLocal() : to;
  final fromDay = DateTime(localFrom.year, localFrom.month, localFrom.day);
  final toDay = DateTime(localTo.year, localTo.month, localTo.day);

  final ref = now ?? DateTime.now();
  final localNow = ref.isUtc ? ref.toLocal() : ref;
  final today = DateTime(localNow.year, localNow.month, localNow.day);

  if (fromDay.isAfter(toDay)) {
    return 'Start date must be on or before end date.';
  }
  if (toDay.isAfter(today)) {
    return 'End date cannot be in the future.';
  }
  if (toDay.difference(fromDay).inDays >
      AppConstants.analyticsMaxCustomRangeDays) {
    return 'Date range cannot exceed ${AppConstants.analyticsMaxCustomRangeDays} days.';
  }
  return null;
}

/// Validates low-battery alert threshold percentage against allowed range.
String? validateLowBatteryThresholdRange(int? value) {
  if (value == null) {
    return 'Low-battery threshold is required.';
  }
  if (value < AppConstants.lowBatteryThresholdMin ||
      value > AppConstants.lowBatteryThresholdMax) {
    return 'Threshold must be between ${AppConstants.lowBatteryThresholdMin}% and ${AppConstants.lowBatteryThresholdMax}%.';
  }
  return null;
}
