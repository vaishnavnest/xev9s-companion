/// Supported report categories.
enum ReportType {
  trip,
  energy,
  unknown;

  String toApi() => name;

  String get label => switch (this) {
    ReportType.trip => 'Trip',
    ReportType.energy => 'Energy',
    ReportType.unknown => 'Unknown',
  };

  static ReportType fromApi(Object? value) {
    if (value is! String) return ReportType.unknown;
    switch (value.trim().toLowerCase()) {
      case 'trip':
        return ReportType.trip;
      case 'energy':
        return ReportType.energy;
      default:
        return ReportType.unknown;
    }
  }
}

/// Supported export formats.
enum ReportFormat {
  pdf,
  csv,
  unknown;

  String toApi() => name;

  String get label => switch (this) {
    ReportFormat.pdf => 'PDF',
    ReportFormat.csv => 'CSV',
    ReportFormat.unknown => 'Unknown',
  };

  String get extension => switch (this) {
    ReportFormat.pdf => 'pdf',
    ReportFormat.csv => 'csv',
    ReportFormat.unknown => 'bin',
  };

  String get expectedMimeType => switch (this) {
    ReportFormat.pdf => 'application/pdf',
    ReportFormat.csv => 'text/csv',
    ReportFormat.unknown => 'application/octet-stream',
  };

  static ReportFormat fromApi(Object? value) {
    if (value is! String) return ReportFormat.unknown;
    switch (value.trim().toLowerCase()) {
      case 'pdf':
        return ReportFormat.pdf;
      case 'csv':
        return ReportFormat.csv;
      default:
        return ReportFormat.unknown;
    }
  }
}

/// Asynchronous report lifecycle status.
enum ReportStatus {
  requested,
  processing,
  completed,
  failed,
  unknown;

  String toApi() => name;

  bool get isFinal =>
      this == ReportStatus.completed || this == ReportStatus.failed;

  String get label => switch (this) {
    ReportStatus.requested => 'Requested',
    ReportStatus.processing => 'Processing',
    ReportStatus.completed => 'Completed',
    ReportStatus.failed => 'Failed',
    ReportStatus.unknown => 'Unknown',
  };

  static ReportStatus fromApi(Object? value) {
    if (value is! String) return ReportStatus.unknown;
    switch (value.trim().toLowerCase()) {
      case 'requested':
        return ReportStatus.requested;
      case 'processing':
        return ReportStatus.processing;
      case 'completed':
        return ReportStatus.completed;
      case 'failed':
        return ReportStatus.failed;
      default:
        return ReportStatus.unknown;
    }
  }
}
