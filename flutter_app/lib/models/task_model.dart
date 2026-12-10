import 'json_num.dart';

enum TaskCategory {
  dataEntry,
  survey,
  video,
  appInstall,
  imageTagging,
  other,
}

extension TaskCategoryX on TaskCategory {
  /// Only Data Entry is live at launch; everything else is "Coming Soon".
  bool get isLive => this == TaskCategory.dataEntry;

  String get labelBn => switch (this) {
        TaskCategory.dataEntry => 'ডাটা এন্ট্রি',
        TaskCategory.survey => 'সার্ভে',
        TaskCategory.video => 'ভিডিও',
        TaskCategory.appInstall => 'অ্যাপ ইনস্টল',
        TaskCategory.imageTagging => 'ইমেজ ট্যাগিং',
        TaskCategory.other => 'অন্যান্য',
      };

  static TaskCategory fromApi(String? value) => switch (value) {
        'data_entry' || 'dataEntry' => TaskCategory.dataEntry,
        'survey' => TaskCategory.survey,
        'video' => TaskCategory.video,
        'app_install' || 'appInstall' => TaskCategory.appInstall,
        'image_tagging' || 'imageTagging' => TaskCategory.imageTagging,
        _ => TaskCategory.other,
      };
}

class AppTask {
  final String id;
  final String title;
  final String description;
  final String instructions;

  /// Work link set by the admin: a Google Sheets or Google Forms URL.
  final String workUrl;
  final String submissionInstructions;
  final double reward; // per-task, set by admin on the server (never hardcoded)
  final int estimatedMinutes;
  final DateTime? deadline;
  final TaskCategory category;

  /// null = not started; started | submitted | approved | rejected | completed
  final String? myStatus;

  const AppTask({
    required this.id,
    required this.title,
    required this.description,
    this.instructions = '',
    this.workUrl = '',
    this.submissionInstructions = '',
    required this.reward,
    this.estimatedMinutes = 0,
    this.deadline,
    this.category = TaskCategory.dataEntry,
    this.myStatus,
  });

  factory AppTask.fromJson(Map<String, dynamic> json) => AppTask(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? json['name']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        instructions: json['instructions']?.toString() ?? '',
        workUrl: json['workUrl']?.toString() ??
            json['sheetUrl']?.toString() ??
            json['formUrl']?.toString() ??
            '',
        submissionInstructions:
            json['submissionInstructions']?.toString() ?? '',
        reward: toDoubleOrNull(json['reward']) ?? 0,
        estimatedMinutes: toIntOrNull(json['estimatedMinutes']) ??
            toIntOrNull(json['estimatedTimeMinutes']) ??
            0,
        deadline: json['deadline'] != null
            ? DateTime.tryParse(json['deadline'].toString())
            : null,
        category: TaskCategoryX.fromApi(json['category']?.toString()),
        myStatus: json['myStatus']?.toString(),
      );
}
