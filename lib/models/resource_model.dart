import 'package:cloud_firestore/cloud_firestore.dart';

/// Category/link-type for a mission resource link. `folder` is a UI-level
/// pick only: it is never written to Firestore as `category` (it maps to
/// category: 'other', linkType: 'folder' — see [ResourceLinkFields]),
/// matching the React app's `resourceLinks.ts`.
enum ResourceCategory {
  folder,
  document,
  presentation,
  spreadsheet,
  image,
  video,
  audio,
  other,
}

extension ResourceCategoryExtension on ResourceCategory {
  String get displayName {
    switch (this) {
      case ResourceCategory.folder:
        return 'Cloud Folder';
      case ResourceCategory.document:
        return 'Document';
      case ResourceCategory.presentation:
        return 'Presentation';
      case ResourceCategory.spreadsheet:
        return 'Spreadsheet';
      case ResourceCategory.image:
        return 'Image';
      case ResourceCategory.video:
        return 'Video';
      case ResourceCategory.audio:
        return 'Audio';
      case ResourceCategory.other:
        return 'Other Link';
    }
  }

  static ResourceCategory fromString(String value) {
    switch (value.toLowerCase()) {
      case 'folder':
        return ResourceCategory.folder;
      case 'document':
        return ResourceCategory.document;
      case 'presentation':
        return ResourceCategory.presentation;
      case 'spreadsheet':
        return ResourceCategory.spreadsheet;
      case 'image':
        return ResourceCategory.image;
      case 'video':
        return ResourceCategory.video;
      case 'audio':
        return ResourceCategory.audio;
      default:
        return ResourceCategory.other;
    }
  }
}

/// Derives the stored `category`/`linkType` pair for a UI-picked
/// [ResourceCategory], mirroring `resourceLinkFields()` in the React app's
/// `resourceLinks.ts` so both apps write the same shape to `resources/`.
class ResourceLinkFields {
  final String category;
  final String linkType;
  const ResourceLinkFields(this.category, this.linkType);

  factory ResourceLinkFields.forPick(ResourceCategory picked) {
    if (picked == ResourceCategory.folder) {
      return const ResourceLinkFields('other', 'folder');
    }
    final linkType = picked == ResourceCategory.video
        ? 'video'
        : (picked == ResourceCategory.document ||
                picked == ResourceCategory.presentation ||
                picked == ResourceCategory.spreadsheet)
            ? 'document'
            : 'link';
    return ResourceLinkFields(picked.name, linkType);
  }
}

/// A link-based mission resource (cloud document, folder, video, or other
/// online link) — no file uploads, matching PastorPro-React's
/// "Mission Resource Library" (`ResourcesSettingsPage.tsx`).
class Resource {
  final String id;
  final String missionId;
  final String title;
  final String category; // stored value: document/presentation/spreadsheet/image/video/audio/other
  final String? linkType; // folder/document/video/link — additive display hint
  final String description;
  final String url;
  final String? fileType;
  final bool isActive;
  final String uploadedBy; // User ID
  final String? uploaderName;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final List<String> tags;
  final String? fileName;
  final int? fileSize;

  Resource({
    required this.id,
    required this.missionId,
    required this.title,
    required this.category,
    this.linkType,
    this.description = '',
    required this.url,
    this.fileType,
    this.isActive = true,
    required this.uploadedBy,
    this.uploaderName,
    required this.createdAt,
    this.updatedAt,
    this.tags = const [],
    this.fileName,
    this.fileSize,
  });

  /// The effective category to display/filter by: a folder link always
  /// shows as "Cloud Folder" regardless of its stored `category` value.
  ResourceCategory get displayCategory => linkType == 'folder'
      ? ResourceCategory.folder
      : ResourceCategoryExtension.fromString(category);

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'missionId': missionId,
      'title': title,
      'category': category,
      if (linkType != null) 'linkType': linkType,
      'description': description,
      'url': url,
      if (fileType != null) 'fileType': fileType,
      'isActive': isActive,
      'uploadedBy': uploadedBy,
      if (uploaderName != null) 'uploaderName': uploaderName,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt':
          Timestamp.fromDate(updatedAt ?? createdAt),
      'tags': tags,
      if (fileName != null) 'fileName': fileName,
      if (fileSize != null) 'fileSize': fileSize,
    };
  }

  factory Resource.fromMap(Map<String, dynamic> map) {
    return Resource(
      id: map['id'] ?? '',
      missionId: map['missionId'] ?? '',
      title: map['title'] ?? map['name'] ?? '',
      category: map['category'] ?? 'other',
      linkType: map['linkType'],
      description: map['description'] ?? '',
      url: map['url'] ?? map['fileUrl'] ?? '',
      fileType: map['fileType'],
      isActive: map['isActive'] ?? true,
      uploadedBy: map['uploadedBy'] ?? '',
      uploaderName: map['uploaderName'],
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ??
          (map['uploadedAt'] as Timestamp?)?.toDate() ??
          DateTime.now(),
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
      tags: List<String>.from(map['tags'] ?? []),
      fileName: map['fileName'],
      fileSize: map['fileSize'],
    );
  }

  factory Resource.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Resource.fromMap(data);
  }

  Resource copyWith({
    String? id,
    String? missionId,
    String? title,
    String? category,
    String? linkType,
    String? description,
    String? url,
    String? fileType,
    bool? isActive,
    String? uploadedBy,
    String? uploaderName,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<String>? tags,
    String? fileName,
    int? fileSize,
  }) {
    return Resource(
      id: id ?? this.id,
      missionId: missionId ?? this.missionId,
      title: title ?? this.title,
      category: category ?? this.category,
      linkType: linkType ?? this.linkType,
      description: description ?? this.description,
      url: url ?? this.url,
      fileType: fileType ?? this.fileType,
      isActive: isActive ?? this.isActive,
      uploadedBy: uploadedBy ?? this.uploadedBy,
      uploaderName: uploaderName ?? this.uploaderName,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      tags: tags ?? this.tags,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
    );
  }

  @override
  String toString() => 'Resource(id: $id, title: $title, category: $category)';
}

/// Identifies the hosting provider from a resource URL's hostname, for
/// display only — mirrors `resourceProvider()` in the React app.
String resourceProvider(String link) {
  try {
    final host = Uri.parse(link).host.toLowerCase();
    if (host == 'drive.google.com' || host == 'docs.google.com') {
      return 'Google Drive';
    }
    if (host == '1drv.ms' || host == 'onedrive.live.com') return 'OneDrive';
    if (host == 'sharepoint.com' || host.endsWith('.sharepoint.com')) {
      return 'OneDrive / SharePoint';
    }
    if (host == 'youtu.be' ||
        host == 'youtube.com' ||
        host.endsWith('.youtube.com')) {
      return 'YouTube';
    }
    if (host == 'vimeo.com' || host.endsWith('.vimeo.com')) return 'Vimeo';
    return host.isEmpty ? 'Online Link' : host;
  } catch (_) {
    return 'Online Link';
  }
}

/// Recognized YouTube video id from a URL, or null — mirrors
/// `youtubeVideoId()` in the React app's `resourceLinks.ts`.
String? youtubeVideoId(String link) {
  try {
    final uri = Uri.parse(link);
    if (!['https', 'http'].contains(uri.scheme) || uri.userInfo.isNotEmpty) {
      return null;
    }
    final host = uri.host.toLowerCase();
    final parts = uri.pathSegments.where((p) => p.isNotEmpty).toList();
    String? id;
    if (host == 'youtu.be') {
      id = parts.length == 1 ? parts[0] : null;
    } else if ([
      'youtube.com',
      'www.youtube.com',
      'm.youtube.com',
      'music.youtube.com',
      'youtube-nocookie.com',
      'www.youtube-nocookie.com',
    ].contains(host)) {
      if (uri.path == '/watch') {
        id = uri.queryParameters['v'];
      } else if (parts.length == 2 &&
          ['shorts', 'embed', 'live', 'v'].contains(parts[0])) {
        id = parts[1];
      }
    }
    return (id != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id))
        ? id
        : null;
  } catch (_) {
    return null;
  }
}

/// A thumbnail image URL for a resource link, or null — mirrors
/// `resourceThumbnail()` in the React app.
String? resourceThumbnail(Resource resource) {
  final videoId = youtubeVideoId(resource.url);
  if (videoId != null) return 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';
  try {
    final uri = Uri.parse(resource.url);
    if (!['https', 'http'].contains(uri.scheme) || uri.userInfo.isNotEmpty) {
      return null;
    }
    if (resource.displayCategory == ResourceCategory.image ||
        RegExp(r'\.(?:png|jpe?g|webp|gif|avif)$', caseSensitive: false)
            .hasMatch(uri.path)) {
      return resource.url;
    }
  } catch (_) {}
  return null;
}
