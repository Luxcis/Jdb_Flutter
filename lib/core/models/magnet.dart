import 'package:json_annotation/json_annotation.dart';
part 'magnet.g.dart';

@JsonSerializable(fieldRename: FieldRename.snake, createToJson: false)
class Magnet {
  const Magnet({
    required this.hash,
    this.title,
    this.size,
    this.publishDate,
    this.isHighDefinition = false,
    this.hasSubtitle = false,
    this.filesCount = 1,
    this.type,
    this.url,
  });
  final String hash;
  final String? title;
  final String? size;
  final String? publishDate;
  final bool isHighDefinition;
  final bool hasSubtitle;
  final int filesCount;

  /// 链接类型：`ed2k` 表示电驴链接，其余（如 `magnet`）按磁力链接处理。
  final String? type;

  /// 接口返回的完整下载链接（磁力或 ed2k）；为空时按 [hash] 构造磁力链接。
  final String? url;

  bool get isEd2k => type == 'ed2k';

  factory Magnet.fromJson(Map<String, dynamic> json) => _$MagnetFromJson(json);
}
