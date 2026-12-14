/// 在线播放地址模板：`{number}` 占位符在打开链接时替换为影片番号。
const String onlinePlayNumberPlaceholder = '{number}';

/// 去除地址模板两侧空白。
String normalizeOnlinePlayTemplate(String value) => value.trim();

/// 地址模板是否可用：必须包含 `{number}` 占位符，且替换后是 http(s) 绝对地址。
bool isValidOnlinePlayTemplate(String value) {
  final template = normalizeOnlinePlayTemplate(value);
  if (!template.contains(onlinePlayNumberPlaceholder)) return false;
  final probe = Uri.tryParse(
    template.replaceAll(onlinePlayNumberPlaceholder, 'ipx-538'),
  );
  if (probe == null || probe.host.isEmpty) return false;
  return probe.scheme == 'http' || probe.scheme == 'https';
}

/// 由地址模板与影片番号构造最终链接：番号经 trim 与小写化后代入占位符。
Uri resolveOnlinePlayUrl(String template, String number) {
  final normalizedNumber = number.trim().toLowerCase();
  return Uri.parse(
    normalizeOnlinePlayTemplate(
      template,
    ).replaceAll(onlinePlayNumberPlaceholder, normalizedNumber),
  );
}
