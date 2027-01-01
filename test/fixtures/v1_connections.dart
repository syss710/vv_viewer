/// v1 迁移测试样本（对应 `03-backend-data` §3 的 8 条）。
///
/// 第 6 条是故意截断的 JSON，用字符串常量而非 valid JSON 表达。
library;

/// 样本 1：PVE 正常（带 proxy、无密码）。
const String v1Sample1PveNormal = '''
{"type":"spice","host":"pvespiceproxy:687ea156:42:node1:61000::0123456789abcdef0123456789abcdef01234567","port":null,"tlsPort":61000,"password":null,"proxy":"http://192.168.1.10:3128","title":"gitlab runner","fullscreen":true,"enableUsbredir":false,"enableSmartcard":false,"enableAudio":false,"rawContent":null,"lastUsed":"2025-06-08T09:31:12.000Z"}
''';

/// 样本 2：PVE 票据已过期（8 位 hex = 0x60000000 ≈ 2021 年）。
const String v1Sample2PveExpired = '''
{"type":"spice","host":"pvespiceproxy:60000000:7:node2:61001::abcdefabcdefabcdefabcdefabcdefabcdefabcd","port":null,"tlsPort":61001,"password":null,"proxy":"http://192.168.1.11:3128","title":"old vm","lastUsed":"2021-01-01T00:00:00.000Z"}
''';

/// 样本 3a/3b：跨主机同 node+vmid（v1 会并成 1 条，v2 应保留 2 条）。
const String v1Sample3aPveHostA = '''
{"type":"spice","host":"pvespiceproxy:687ea156:42:node1:61000::0123456789abcdef0123456789abcdef01234567","tlsPort":61000,"proxy":"http://192.168.1.10:3128","title":"vm on A","lastUsed":"2025-06-01T00:00:00.000Z"}
''';

const String v1Sample3bPveHostB = '''
{"type":"spice","host":"pvespiceproxy:687ea157:42:node1:61000::0123456789abcdef0123456789abcdef01234567","tlsPort":61000,"proxy":"http://192.168.2.10:3128","title":"vm on B","lastUsed":"2025-06-02T00:00:00.000Z"}
''';

/// 样本 4：手动连接缺端口（不偷偷补 5900）。
const String v1Sample4ManualNoPort = '''
{"type":"spice","host":"192.168.1.30","port":null,"tlsPort":null,"title":"跳板机","lastUsed":"2025-05-20T12:00:00.000Z"}
''';

/// 样本 5：两条同 key（同 host+vmid），一条带更新票据。
const String v1Sample5DupOlder = '''
{"type":"spice","host":"pvespiceproxy:687ea156:42:node1:61000::0123456789abcdef0123456789abcdef01234567","tlsPort":61000,"proxy":"http://192.168.1.10:3128","title":"dup old","lastUsed":"2025-05-01T00:00:00.000Z","rawContent":"[virt-viewer]\\ntype=spice\\n"}
''';

const String v1Sample5DupNewer = '''
{"type":"spice","host":"pvespiceproxy:687ea158:42:node1:61000::0123456789abcdef0123456789abcdef01234567","tlsPort":61000,"proxy":"http://192.168.1.10:3128","title":"dup new","lastUsed":"2025-07-01T00:00:00.000Z","rawContent":"[virt-viewer]\\ntype=spice\\nport=61000\\n"}
''';

/// 样本 6：损坏 JSON（截断）。
const String v1Sample6Corrupt = '{"type":"spice","host":';

/// 样本 7：密码为空串（不写 Keystore，rawContent 剔行）。
const String v1Sample7EmptyPassword = '''
{"type":"spice","host":"192.168.1.40","port":5900,"password":"","title":"空密码","rawContent":"[virt-viewer]\\ntype=spice\\nhost=192.168.1.40\\npassword=\\n","lastUsed":"2025-05-10T00:00:00.000Z"}
''';

/// 样本 8：超长 title + 未知字段。
const String v1Sample8LongTitle = '''
{"type":"spice","host":"192.168.1.50","port":5900,"title":"__LONG_TITLE__","extraField1":"a","extraField2":"b","foo":"bar","lastUsed":"2025-05-11T00:00:00.000Z"}
''';

/// 样本 9：带真实明文密码（验证转存 Keystore）。
const String v1Sample9WithPassword = '''
{"type":"spice","host":"192.168.1.60","port":5900,"tlsPort":5901,"password":"secret123","title":"带密码","rawContent":"[virt-viewer]\\ntype=spice\\nhost=192.168.1.60\\npassword=secret123\\ntls-port=5901\\n","lastUsed":"2025-05-12T00:00:00.000Z"}
''';

/// 生成样本 8 的完整串（title 长度可控）。
String buildSample8({int titleLength = 1000}) =>
    v1Sample8LongTitle.replaceFirst('__LONG_TITLE__', 'x' * titleLength);

/// 全部样本（含损坏条目），用于「跳过计数 + 其余正常」用例。
List<String> allSamples() => [
  v1Sample1PveNormal,
  v1Sample2PveExpired,
  v1Sample3aPveHostA,
  v1Sample3bPveHostB,
  v1Sample4ManualNoPort,
  v1Sample6Corrupt,
  v1Sample7EmptyPassword,
  buildSample8(),
];