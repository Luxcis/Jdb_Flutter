/// 在线播放服务基地址：播放链接按 `{BaseUrl}/player/{番号}` 构造。
///
/// 去除两侧空白与末尾斜杠，保证拼接时只有一层 `/player/`。
String normalizeOnlinePlayBaseUrl(String value) =>
    value.trim().replaceFirst(RegExp(r'/+$'), '');

/// 服务基地址是否可用：不含 `{`/`}` 且为带 host 的 http(s) 绝对地址。
bool isValidOnlinePlayBaseUrl(String value) {
  final normalized = normalizeOnlinePlayBaseUrl(value);
  if (normalized.isEmpty) return false;
  if (normalized.contains('{') || normalized.contains('}')) return false;
  final uri = Uri.tryParse(normalized);
  if (uri == null || uri.host.isEmpty) return false;
  return uri.scheme == 'http' || uri.scheme == 'https';
}

/// 由服务基地址与影片番号构造最终播放链接：番号经 trim 与小写化后拼入路径。
Uri resolveOnlinePlayUrl(String baseUrl, String number) {
  final normalizedNumber = number.trim().toLowerCase();
  return Uri.parse(
    '${normalizeOnlinePlayBaseUrl(baseUrl)}/player/$normalizedNumber',
  );
}
