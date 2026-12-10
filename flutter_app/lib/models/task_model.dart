import 'json_num.dart';

enum TaskCategory {
  dataEntry,
  survey,
  video,
  appInstall,
  imageTagging,
  facebook,
  youtube,
  instagram,
  whatsapp,
  gmail,
  other,
}

extension TaskCategoryX on TaskCategory {
  /// The API name the server stores in tasks.category.
  String get apiName => switch (this) {
        TaskCategory.dataEntry => 'data_entry',
        TaskCategory.survey => 'survey',
        TaskCategory.video => 'video',
        TaskCategory.appInstall => 'app_install',
        TaskCategory.imageTagging => 'image_tagging',
        TaskCategory.facebook => 'facebook',
        TaskCategory.youtube => 'youtube',
        TaskCategory.instagram => 'instagram',
        TaskCategory.whatsapp => 'whatsapp',
        TaskCategory.gmail => 'gmail',
        TaskCategory.other => 'other',
      };

  /// The five social categories added in v1.1.6 at the owner's request.
  /// They show as "Coming Soon" (English) with brand badges until the
  /// admin publishes a task under the category — then the tasks are live
  /// like any other category, with no app update needed.
  bool get isSocial =>
      this == TaskCategory.facebook ||
      this == TaskCategory.youtube ||
      this == TaskCategory.instagram ||
      this == TaskCategory.whatsapp ||
      this == TaskCategory.gmail;

  String get labelBn => switch (this) {
        TaskCategory.dataEntry => 'ডাটা এন্ট্রি',
        TaskCategory.survey => 'সার্ভে',
        TaskCategory.video => 'ভিডিও',
        TaskCategory.appInstall => 'অ্যাপ ইনস্টল',
        TaskCategory.imageTagging => 'ইমেজ ট্যাগিং',
        TaskCategory.facebook => 'Facebook',
        TaskCategory.youtube => 'YouTube',
        TaskCategory.instagram => 'Instagram',
        TaskCategory.whatsapp => 'WhatsApp',
        TaskCategory.gmail => 'Gmail',
        TaskCategory.other => 'অন্যান্য',
      };

  static TaskCategory fromApi(String? value) => switch (value) {
        'data_entry' || 'dataEntry' => TaskCategory.dataEntry,
        'survey' => TaskCategory.survey,
        'video' => TaskCategory.video,
        'app_install' || 'appInstall' => TaskCategory.appInstall,
        'image_tagging' || 'imageTagging' => TaskCategory.imageTagging,
        'facebook' => TaskCategory.facebook,
        'youtube' => TaskCategory.youtube,
        'instagram' => TaskCategory.instagram,
        'whatsapp' => TaskCategory.whatsapp,
        'gmail' => TaskCategory.gmail,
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

  /// Optional task image (base64 JPEG) attached by the admin.
  final String? imageData;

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
    this.imageData,
  });

  bool get hasImage => imageData != null && imageData!.isNotEmpty;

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
        imageData: (json['imageData'] ?? json['image_data'])?.toString(),
      );
}
